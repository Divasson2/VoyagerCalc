// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
//
// ProgramText.swift - program steps as text (0.7.8, program copy / paste; port of ProgramText.cpp). Pure logic, no UI.
//  * StepCatalog: every step the HP-15C / HP-16C can store, from the C core's own decoding tables (vc_decode_step):
//    keycodes as the calculator's listing shows them, the readable key names, and the bytes it takes in memory.
//  * parseProgramText(): read a listing in any of the accepted formats, line by line, with a message per line:
//    our clipboard text and "Export Listing as Text", HP-15C Simulator files ({ keycodes }), step + keycodes
//    ("001-42,21,11", "001 42 21 11", "012 { 43 22 A }") and key names only ("f LBL A", "STO 1", "x<>y").
//  * programFragmentText(): what Copy puts on the clipboard.
//  * Label clashes and renumbering, and the memory-fit check before keying a program in.
// Written from the calculators' keycode rules and our own tables; no code or table from any other program is used.

import Foundation
import VoyagerCore

/// One program step: the calculator's keycodes ("42,21,11", "44 .3", "43,22, A") and, on the 15C, the USER flag of a
/// USER-mode STO / RCL A–E / (i).
public struct ProgStep: Hashable, Sendable {
    public var keys: String
    public var user: Bool
    public var comment: String          // travels with the step (program notes); not part of the identity
    public init(keys: String, user: Bool = false, comment: String = "") { self.keys = keys; self.user = user; self.comment = comment }
    public static func == (a: Self, b: Self) -> Bool { a.keys == b.keys && a.user == b.user }
    public func hash(into h: inout Hasher) { h.combine(keys); h.combine(user) }
}

// MARK: - small regex helpers (NSRegularExpression: the same on macOS and Linux)

private final class RXCache: @unchecked Sendable {
    var map: [String: NSRegularExpression] = [:]
    let lock = NSLock()
}

enum RX {
    private static let cache = RXCache()
    static func re(_ p: String, _ options: NSRegularExpression.Options = []) -> NSRegularExpression {
        cache.lock.lock(); defer { cache.lock.unlock() }
        let key = p + "\u{1}\(options.rawValue)"
        if let r = cache.map[key] { return r }
        let r = try! NSRegularExpression(pattern: p, options: options)
        cache.map[key] = r
        return r
    }
    /// The groups of the first match (0 = whole match; nil for a group that did not take part), or nil.
    static func match(_ p: String, _ s: String, _ options: NSRegularExpression.Options = []) -> [String?]? {
        let ns = s as NSString
        guard let m = re(p, options).firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? nil : ns.substring(with: m.range(at: $0)) }
    }
    static func test(_ p: String, _ s: String, _ options: NSRegularExpression.Options = []) -> Bool { match(p, s, options) != nil }
    /// Split at every match, dropping empty parts.
    static func split(_ s: String, _ p: String) -> [String] {
        let ns = s as NSString
        var out: [String] = [], last = 0
        for m in re(p).matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            if m.range.location > last { out.append(ns.substring(with: NSRange(location: last, length: m.range.location - last))) }
            last = m.range.location + m.range.length
        }
        if last < ns.length { out.append(ns.substring(from: last)) }
        return out.filter { !$0.isEmpty }
    }
}

private func pad3(_ n: Int) -> String { String(format: "%03d", n) }
private func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
private func leftJustified(_ s: String, _ w: Int) -> String { s.count >= w ? s : s + String(repeating: " ", count: w - s.count) }

// MARK: - catalogue

public final class StepCatalog: @unchecked Sendable {
    public struct Entry: Equatable, Sendable {
        public var keys: String         // as the listing shows them
        public var mnemonic: String     // as the inspector shows them, with the shift: "f LBL A", "g x≤y?", "STO (i)"
        public var bytes = 1            // memory taken (15C: 1 or 2)
        public var userCapable = false
    }
    public let model: Int
    public private(set) var entries: [Entry] = []
    private var byTokens: [String: Int] = [:]
    private var byMnemonicMap: [String: Int] = [:]
    private var byFullName: [String: [Int]] = [:], byBareName: [String: [Int]] = [:]

    public var modelName: String { model == 15 ? "HP-15C" : "HP-16C" }

    private static let c15 = StepCatalog(15), c16 = StepCatalog(16)
    /// 15 or 16; nil for other models.
    public static func forModel(_ model: Int) -> StepCatalog? { model == 15 ? c15 : model == 16 ? c16 : nil }

    private static let invalid16: Set<Int> = [0x1E, 0x1F, 0x3B, 0x3C, 0x3D, 0x3E, 0x3F]   // WINDOW 8/9, FLOAT B–F: Error 1

    static func stripShift(_ n: String) -> (name: String, shift: String) {
        let c = Array(n)
        if c.count > 2, "fgFG".contains(c[0]), c[1] == " " { return (trimmed(String(c[2...])), String(c[0]).lowercased()) }
        return (n, "")
    }

    private init(_ model: Int) {
        self.model = model
        func cstr<T>(_ t: T) -> String {
            withUnsafeBytes(of: t) { raw in String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self) }
        }
        func consider(_ p: vc_prog_line) {
            let keys = cstr(p.keys), mn = cstr(p.mnemonic)
            var e = Entry(keys: keys, mnemonic: p.prefix == 0 ? mn : String(UnicodeScalar(UInt8(bitPattern: p.prefix))) + " " + mn, bytes: Int(p.len))
            var names = [e.mnemonic]
            if model == 15 {
                guard let toks = HP15CKeycodes.parseDisplay(keys), let manz = HP15CKeycodes.mnemonic(toks) else { return }   // decoding filler
                names.append(manz)
                if manz.hasPrefix("g TEST ") { names.append(String(manz.dropFirst(7))) }
                let t = tokenKey(keys).split(separator: " ").map(String.init)
                e.userCapable = t.count == 2 && (t[0] == "44" || t[0] == "45") && Int(t[1]).map { (11...15).contains($0) || $0 == 24 } == true
            }
            add(e, names)
        }
        for b in 0..<256 {
            if model == 16 && Self.invalid16.contains(b) { continue }
            var p = vc_prog_line()
            var c: [UInt8] = [UInt8(b), 0]
            let r = vc_decode_step(Int32(model), &c, 1, &p)
            if r == 1 { consider(p) }
            else if r == 0 {
                for b2 in 0..<256 { c[1] = UInt8(b2); if vc_decode_step(Int32(model), &c, 2, &p) == 2 { consider(p) } }
            }
        }
    }

    private func add(_ e: Entry, _ names: [String]) {
        let tk = tokenKey(e.keys)
        if tk.isEmpty { return }
        if let i = byTokens[tk] {                                 // the same keycodes from another byte value: keep the shorter
            if e.bytes < entries[i].bytes { entries[i].bytes = e.bytes; entries[i].mnemonic = e.mnemonic }
            return
        }
        let i = entries.count
        entries.append(e)
        byTokens[tk] = i
        if byMnemonicMap[e.mnemonic] == nil { byMnemonicMap[e.mnemonic] = i }
        var full = Set<String>(), bare = Set<String>()
        for n in names where !n.isEmpty {
            full.insert(Self.normalizeName(n))
            bare.insert(Self.normalizeName(Self.stripShift(n).name))
        }
        for n in full { byFullName[n, default: []].append(i) }
        for n in bare { byBareName[n, default: []].append(i) }
    }

    /// Canonical token form of keycodes ("43 22 B", "44 .3"), empty when not keycodes of this model; `user` from a "u".
    public func tokenKey(_ keycodes: String) -> String { tokenKeyUser(keycodes).key }
    public func tokenKeyUser(_ keycodes: String) -> (key: String, user: Bool) {
        var raw: [String] = []
        for w in RX.split(keycodes.replacingOccurrences(of: "\t", with: " "), "\\s+") {
            let c = Array(w)
            if model == 15 && c.count == 2 && c[0] == "," && c[1].isASCII && c[1].isNumber { raw.append("." + String(c[1])); continue }   // HP-15C Simulator ",5"
            raw += w.split(separator: ",").map(String.init)
        }
        if raw.isEmpty { return ("", false) }
        var t: [String] = []
        var isUser = false
        for w in raw {
            let c = Array(w)
            if model == 15 && (w == "u" || w == "U") { isUser = true; continue }
            if c.count == 2 && c[0] == "." {
                let d = Character(c[1].uppercased())
                if (d.isASCII && d.isNumber) || (model == 16 && "ABCDEF".contains(d)) { t.append("." + String(d)); continue }
                return ("", false)
            }
            if (c.count == 1 || c.count == 2) && c.allSatisfy({ $0 >= "0" && $0 <= "9" }) { t.append(String(Int(w)!)); continue }
            if model == 16 && c.count == 1 && "ABCDEF".contains(Character(w.uppercased())) { t.append(w.uppercased()); continue }
            return ("", false)
        }
        if model == 15 && t.count >= 3 {                          // old HP-15C Simulator files: "45 48 3" = RCL .3
            var o: [String] = []
            var i = 0
            while i < t.count {
                if i > 0 && t[i] == "48" && i + 1 < t.count && t[i + 1].count == 1 && t[i + 1].first!.isNumber { o.append("." + t[i + 1]); i += 2 }
                else { o.append(t[i]); i += 1 }
            }
            t = o
        }
        if t.isEmpty { return ("", false) }
        return (t.joined(separator: " "), isUser)
    }

    private static let glyphs: [(String, String)] = [
        ("x̄", "XBAR"), ("√x̅", "SQRT"), ("√x", "SQRT"), ("√", "SQRT"),
        ("∫ʸₓ", "INTEG"), ("∫xy", "INTEG"), ("∫", "INTEG"),
        ("≷", "<>"), ("↔", "<>"), ("⇄", "<>"), ("≤", "<="), ("≥", ">="), ("≠", "!="),
        ("⁻¹", "^-1"), ("eˣ", "E^X"), ("10ˣ", "10^X"), ("yˣ", "Y^X"), ("ˣ", "^X"), ("²", "^2"),
        ("π", "PI"), ("Σ", "SIGMA"), ("Δ", "DELTA"), ("ŷ", "YHAT"), ("→", "->"),
        ("⬇", "DN"), ("↓", "DN"), ("⬆", "UP"), ("↑", "UP"),
        ("÷", "/"), ("×", "*"), ("−", "-"), ("–", "-"), ("·", "."),
    ]
    private static let aliases: [String: String] = [
        "LASTX": "LSTX", "RV": "RDN", "RDOWN": "RDN", "ROLLDOWN": "RDN", "R^": "RUP",
        "SQRTX": "SQRT", "+/-": "CHS", "RAND": "RAN#", "RANDOM": "RAN#", "N!": "X!",
        "%CH": "DELTA%", "D%": "DELTA%", "ENTER^": "ENTER", "ENTERUP": "ENTER", "RETURN": "RTN",
        "SWAP": "X<>Y", "EXP": "E^X", "ASIN": "SIN^-1", "ACOS": "COS^-1", "ATAN": "TAN^-1",
        "SIN-1": "SIN^-1", "COS-1": "COS^-1", "TAN-1": "TAN^-1", "->HMS": "->H.MS",
        "S+": "SIGMA+", "S-": "SIGMA-", "CLRX": "CLX", "1/X": "1/X", "INV": "1/X",
        "X^Y": "Y^X", "Y**X": "Y^X", "LOG10": "LOG",
    ]

    /// Key-name form for matching: unicode glyphs to ASCII, aliases, no spaces, upper case.
    public static func normalizeName(_ name: String) -> String {
        var s = name
        for (g, a) in glyphs { s = s.replacingOccurrences(of: g, with: a, options: .literal) }
        var o = ""
        for u in s.unicodeScalars {
            if u.properties.isWhitespace { continue }
            switch u.properties.generalCategory {
            case .nonspacingMark, .enclosingMark, .spacingMark: continue
            default: o += String(u).uppercased()
            }
        }
        if o.count > 1 && o.hasPrefix("X") && o.hasSuffix("?") { o.removeLast() }     // tests: "x=y?" = "x=y" (not B?, F?)
        if let a = aliases[o] { o = a }
        if o.hasPrefix("XEQ") { o = "GSB" + o.dropFirst(3) }
        if o.hasPrefix("HYP-1") { o = "HYP^-1" + o.dropFirst(5) }
        if o.hasPrefix("LABEL") { o = "LBL" + o.dropFirst(5) }
        return o
    }

    /// The step for keycodes written in any of the usual ways; `user` from a "u" token.
    public func find(_ keycodes: String) -> Entry? { findUser(keycodes).entry }
    public func findUser(_ keycodes: String) -> (entry: Entry?, user: Bool) {
        let (tk, us) = tokenKeyUser(keycodes)
        guard !tk.isEmpty, let i = byTokens[tk] else { return (nil, us) }
        let e = entries[i]
        if us && !e.userCapable { return (nil, us) }
        return (e, us)
    }

    /// Steps whose key name matches (see normalizeName), sorted by keycodes.
    public func named(_ name: String) -> (entries: [Entry], user: Bool) {
        var n = trimmed(name)
        var us = false
        if model == 15 && (n.hasSuffix(" u") || n.hasSuffix(" U")) { us = true; n = trimmed(String(n.dropLast(2))) }
        var out: [Entry] = []
        func collect(_ ids: [Int], _ shift: String) {
            var seen = Set<String>()
            for i in ids {
                let e = entries[i]
                if us && !e.userCapable { continue }
                if !shift.isEmpty && !e.mnemonic.hasPrefix(shift + " ") { continue }
                if seen.contains(e.keys) { continue }
                seen.insert(e.keys); out.append(e)
            }
        }
        collect(byFullName[Self.normalizeName(n)] ?? [], "")
        if out.isEmpty {
            let (bare, shift) = Self.stripShift(n)
            let ids = byBareName[Self.normalizeName(bare)] ?? []
            collect(ids, shift)
            if out.isEmpty && !shift.isEmpty { collect(ids, "") }        // shift written wrongly: the name decides
        }
        out.sort { Array($0.keys.utf16).lexicographicallyPrecedes(Array($1.keys.utf16)) }
        return (out, us)
    }

    public func byMnemonic(_ m: String) -> Entry? { byMnemonicMap[m].map { entries[$0] } }
    public func bytes(_ s: ProgStep) -> Int {
        let b = find(s.keys)?.bytes ?? 1
        return s.user && b == 1 ? 2 : b                       // USER-mode STO / RCL: two bytes (BF xx)
    }
    public func displayKeys(_ s: ProgStep) -> String { s.user ? s.keys + " u" : s.keys }
    public func mnemonic(_ s: ProgStep) -> String {
        guard let e = find(s.keys) else { return "" }
        return s.user ? e.mnemonic + " u" : e.mnemonic
    }
}

// MARK: - reading text

public struct ParsedLine: Equatable, Sendable {
    public enum Kind: Sendable { case blank, note, step, error, ambiguous }
    public var line = 0                 // 1-based line number in the text
    public var text = ""
    public var kind: Kind = .blank
    public var step = ProgStep(keys: "")
    public var block = 0                // program file / header block the line belongs to (for label clashes)
    public var message = ""
    public var choices: [ProgStep] = [] // ambiguous: the possible steps
}

public struct ProgramParse: Equatable, Sendable {
    public var model = 0
    public var detectedModel = 0        // from a header; 0 = none
    public var title = ""
    public var lines: [ParsedLine] = []
    public var steps: [ProgStep] = []
    public var stepBlocks: [Int] = []
    public var errors = 0, ambiguous = 0
    public var modelError = ""
    public var ok: Bool { errors == 0 && ambiguous == 0 && modelError.isEmpty && !steps.isEmpty }
    public var summary: String {
        var p = [steps.count == 1 ? "1 step" : "\(steps.count) steps"]
        if errors > 0 { p.append(errors == 1 ? "1 error" : "\(errors) errors") }
        if ambiguous > 0 { p.append(ambiguous == 1 ? "1 line to choose" : "\(ambiguous) lines to choose") }
        return p.joined(separator: ", ")
    }
}

/// Text of a file: UTF-16 with BOM (HP-15C Simulator files), else UTF-8 (Windows-1252 when it is not valid UTF-8).
public func decodeProgramFile(_ data: Data) -> String {
    Manz15CProgram.decodeText(data) ?? String(decoding: data, as: UTF8.self)
}

private func modelFromText(_ s: String) -> Int {
    guard let m = RX.match("HP-?\\s?(1[256])\\s?C", s, .caseInsensitive), let g = m[1] else { return 0 }
    return Int(g) ?? 0
}
private func looksLikeKeycodes(_ s: String) -> Bool { RX.test("^[0-9A-Fa-f.,\\s]+$", s) && RX.test("[0-9]", s) }

/// Read program text for `model` (15 or 16). `choices`: line number -> keycodes chosen for an ambiguous key name.
public func parseProgramText(_ text: String, model: Int, choices: [Int: String] = [:]) -> ProgramParse {
    var r = ProgramParse()
    r.model = model
    guard let cat = StepCatalog.forModel(model) else { r.modelError = "Programs can be pasted into the HP-15C and HP-16C."; return r }
    let other = StepCatalog.forModel(model == 15 ? 16 : 15)
    let lines = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")

    var listingStart = -1, listingEnd = lines.count
    for (i, l) in lines.enumerated() where trimmed(l) == "LISTING" { listingStart = i; break }
    if listingStart >= 0 {
        for i in (listingStart + 1)..<max(listingStart + 1, lines.count) where trimmed(lines[i]).hasPrefix("COMMENTS NO LONGER MATCHING") { listingEnd = i; break }
    }
    let numbered = "^\\s*(\\d{1,3})(?:\\s+|\\s*-\\s*)(\\S.*)$"
    var isNumbered = false
    do {
        var content = 0, withNo = 0, rising = 0, last = -1
        var i = max(0, listingStart + 1)
        while i < listingEnd {
            let s = trimmed(lines[i]); i += 1
            if s.isEmpty || s.hasPrefix("#") || s.hasPrefix("//") { continue }
            content += 1
            if let m = RX.match(numbered, s), let g = m[1], let n = Int(g) { withNo += 1; if n == last + 1 { rising += 1 }; last = n }
        }
        isNumbered = content > 0 && withNo * 10 >= content * 6 && rising * 10 >= withNo * 6
    }
    let exportRow = "^(\\d{1,3})\\s+(\\d{1,3})-\\s*(.*)$", displayRow = "^(\\d{1,3})-\\s*(.*)$"
    let columns = "\\s{2,}|\\t"
    var block = 0, stepsInBlock = false
    func newBlock() { if stepsInBlock { block += 1; stepsInBlock = false } }

    struct Try { var e: StepCatalog.Entry?; var user = false; var rest = "" }
    func tryKeycodes(_ s: String) -> Try {
        let words = RX.split(s, "\\s+")
        var k = min(4, words.count)
        while k >= 1 {
            let (e, us) = cat.findUser(words[0..<k].joined(separator: " "))
            if let e {
                let ns = s as NSString
                var pos = 0
                for w in 0..<k {
                    let r = ns.range(of: words[w], range: NSRange(location: pos, length: ns.length - pos))
                    pos = (r.location == NSNotFound ? pos : r.location) + (words[w] as NSString).length
                }
                return Try(e: e, user: us, rest: trimmed(ns.substring(from: min(pos, ns.length))))
            }
            k -= 1
        }
        return Try()
    }

    for (i, raw) in lines.enumerated() {
        var pl = ParsedLine()
        pl.line = i + 1; pl.text = raw
        var s = trimmed(raw)
        func finish() { pl.block = block; r.lines.append(pl) }
        if listingStart >= 0 && (i <= listingStart || i >= listingEnd) {
            if s.hasPrefix("Model:") { let m = modelFromText(s); if m != 0 { r.detectedModel = m } }
            if i == 0 && !s.isEmpty { r.title = s }
            pl.kind = s.isEmpty ? .blank : .note
            finish(); continue
        }
        if s.isEmpty { finish(); continue }
        if s.hasPrefix("#") || s.hasPrefix("//") {
            pl.kind = .note
            if RX.test("VoyagerCalc program", s, .caseInsensitive) {
                newBlock()
                let m = modelFromText(s); if m != 0 { r.detectedModel = m }
            } else if s.contains("15C Simulator") || s.contains("PACKARD 15C") {
                newBlock(); r.detectedModel = 15
            } else if s.hasPrefix("#T:") {
                if r.title.isEmpty { r.title = trimmed(String(s.dropFirst(3))) }
            } else if RX.test("^#\\s*(file|program)\\s*:", s, .caseInsensitive) {
                newBlock()
            } else if s.hasPrefix("# Title:") {
                if r.title.isEmpty { r.title = trimmed(String(s.dropFirst(8))) }
            }
            finish(); continue
        }
        if listingStart >= 0 && (s.hasPrefix("Step") || RX.test("^[-\\s]+$", s)) { pl.kind = .note; finish(); continue }
        var comment = ""
        if let semi = s.firstIndex(of: ";") { comment = trimmed(String(s[s.index(after: semi)...])); s = trimmed(String(s[..<semi])) }
        if s.isEmpty { pl.kind = .note; finish(); continue }

        func setStep(_ e: StepCatalog.Entry, _ user: Bool, _ rest: String) {
            pl.kind = .step
            var c = comment
            if c.isEmpty && !rest.isEmpty {
                let cols = RX.split(rest, columns)
                if cols.count > 1 { c = cols[1...].joined(separator: " ") }
            }
            pl.step = ProgStep(keys: e.keys, user: user, comment: c)
        }
        func error(_ m: String) { pl.kind = .error; pl.message = m }
        func tryNames(_ rest: String) -> Bool {
            let cols = RX.split(rest, columns)
            guard let first = cols.first else { return false }
            var (found, us) = cat.named(first)
            if found.isEmpty && cols.count > 1 { (found, us) = cat.named(rest); if let f = found.first { setStep(f, us, "") } }
            if found.isEmpty { return false }
            if found.count == 1 { setStep(found[0], us, cols.count > 1 ? rest : ""); return true }
            if let chosen = choices[i + 1], let e = found.first(where: { $0.keys == chosen }) { setStep(e, us, cols.count > 1 ? rest : ""); return true }
            pl.kind = .ambiguous
            pl.choices = found.map { ProgStep(keys: $0.keys, user: us) }
            pl.message = "“\(first)” can be \(found.map { "\($0.mnemonic) {\($0.keys)}" }.joined(separator: " or ")): choose one."
            pl.step.comment = comment
            return true
        }
        func explain(_ what: String) {
            let w = trimmed(what)
            if looksLikeKeycodes(w) {
                if let o = other, o.find(w) != nil { return error("{\(w)} is an \(o.modelName) step, not an \(cat.modelName) step.") }
                return error("{\(w)} are not \(cat.modelName) keycodes.")
            }
            let name = RX.split(w, columns).first ?? ""
            if let o = other, !o.named(name).entries.isEmpty { return error("“\(name)” is an \(o.modelName) function, not an \(cat.modelName) one.") }
            error("Unknown key name “\(name)”.")
        }

        if let open = s.firstIndex(of: "{") {
            guard let close = s[open...].firstIndex(of: "}") else { error("“{” without “}”."); finish(); continue }
            let inner = trimmed(String(s[s.index(after: open)..<close]))
            if inner.isEmpty { pl.kind = .blank; finish(); continue }       // step 000
            let (e, us) = cat.findUser(inner)
            if let e { setStep(e, us, "") } else { explain(inner) }
            if pl.kind == .step { stepsInBlock = true }
            finish(); continue
        }

        var done = false
        let m = RX.match(exportRow, s) ?? RX.match(displayRow, s)
        if let m {
            let rest = (m.last ?? "") ?? ""
            let t = tryKeycodes(rest)
            if let e = t.e { setStep(e, t.user, t.rest) }
            else if !tryNames(rest) { explain(rest) }
            done = true
        }
        if !done && !isNumbered {
            let t = tryKeycodes(s)
            if let e = t.e, t.rest.isEmpty { setStep(e, t.user, ""); done = true }
        }
        if !done, let nm = RX.match(numbered, s) {
            let rest = nm[2] ?? ""
            let t = tryKeycodes(rest)
            if let e = t.e { setStep(e, t.user, t.rest); done = true }
            else if tryNames(rest) { done = true }
            else if isNumbered { explain(rest); done = true }
        }
        if !done {
            if !tryNames(s) {
                let t = tryKeycodes(s)
                if let e = t.e { setStep(e, t.user, t.rest) } else { explain(s) }
            }
        }
        if pl.kind == .step || pl.kind == .ambiguous { stepsInBlock = true }
        finish()
    }
    for pl in r.lines {
        switch pl.kind {
        case .step: r.steps.append(pl.step); r.stepBlocks.append(pl.block)
        case .error: r.errors += 1
        case .ambiguous: r.ambiguous += 1
        default: break
        }
    }
    if r.detectedModel != 0 && r.detectedModel != model {
        let name = r.detectedModel == 12 ? "HP-12C" : (StepCatalog.forModel(r.detectedModel)?.modelName ?? "HP-\(r.detectedModel)C")
        r.modelError = "This text is an \(name) program, but the calculator is in \(cat.modelName) mode. Switch the model first."
    }
    return r
}

// MARK: - writing text

/// What Copy puts on the clipboard: a header naming the model, then "nnn-keycodes  key names  ; comment" per step.
public func programFragmentText(model: Int, steps: [ProgStep], firstStep: Int, title: String = "") -> String {
    guard let cat = StepCatalog.forModel(model) else { return "" }
    var o: [String] = []
    let last = firstStep + steps.count - 1
    o.append("# VoyagerCalc program · \(cat.modelName) · \(steps.count == 1 ? "1 step" : "\(steps.count) steps") (\(pad3(firstStep))–\(pad3(last)))")
    if !title.isEmpty { o.append("# Title: " + title) }
    for (i, s) in steps.enumerated() {
        var line = leftJustified("\(pad3(firstStep + i))-\(cat.displayKeys(s))", 16)
        let mn = cat.mnemonic(s)
        line += s.comment.isEmpty ? mn : leftJustified(mn, 14) + "  ; " + s.comment
        while line.hasSuffix(" ") { line.removeLast() }
        o.append(line)
    }
    return o.joined(separator: "\n") + "\n"
}

/// The same steps as an HP-15C Simulator text (15C only; empty when a step cannot be written).
public func programManzText(_ steps: [ProgStep], title: String = "") -> String {
    var p = Manz15CProgram()
    p.title = title
    for s in steps {
        guard var t = HP15CKeycodes.parseDisplay(s.keys) else { return "" }
        if s.user { t.append(.user) }
        p.steps.append(HP15CStep(t))
    }
    return p.text()
}

/// Steps of a listing (InspectorSnapshot.program); the 15C USER flag is read from the step's bytes.
public func stepsFromListing(model: Int, lines: [ProgramLine], comments: [Int: String] = [:]) -> [ProgStep] {
    let cat = StepCatalog.forModel(model)
    return lines.map { l in
        var s = ProgStep(keys: l.keys)
        if let e = cat?.find(l.keys) {
            s.keys = e.keys
            s.user = model == 15 && e.userCapable && e.bytes == 1 && l.bytes.count == 2
        }
        s.comment = comments[l.line] ?? ""
        return s
    }
}

// MARK: - labels

public struct LabelUse: Equatable, Sendable { public var defined = Set<String>(), referenced = Set<String>() }
private let labelPattern = "^((?:[fg] )?(?:LBL|GTO|GSB|SOLVE|∫ʸₓ)) (\\.?[0-9A-F])$"
private func digitLabels(_ model: Int) -> [String] { (0..<10).map(String.init) + (model == 15 ? (0..<10).map { ".\($0)" } : []) }
private func letterLabels(_ model: Int) -> [String] { model == 15 ? ["A", "B", "C", "D", "E"] : ["A", "B", "C", "D", "E", "F"] }
public func isLetterLabel(_ l: String) -> Bool { l.count == 1 && "ABCDEF".contains(l) }

/// Labels a program defines (LBL) and uses (GTO, GSB, SOLVE, ∫); indirect GTO I / GSB I are not labels.
public func labelUse(model: Int, steps: [ProgStep]) -> LabelUse {
    var u = LabelUse()
    guard let cat = StepCatalog.forModel(model) else { return u }
    for s in steps {
        guard let e = cat.find(s.keys), let m = RX.match(labelPattern, e.mnemonic), let op = m[1], let l = m[2] else { continue }
        if op.hasSuffix("LBL") { u.defined.insert(l) } else { u.referenced.insert(l) }
    }
    return u
}

public struct RenumberPlan: Equatable, Sendable {
    public struct Block: Equatable, Sendable { public var map: [String: String] = [:]; public var clashes: [String] = [], letterClashes: [String] = [], unresolved: [String] = [] }
    public var blocks: [Block] = []
    public var letterRenumbering = false
    public var anyClash: Bool { blocks.contains { !$0.clashes.isEmpty } }
    public var anyLetterClash: Bool { blocks.contains { !$0.letterClashes.isEmpty } }
    public func describe() -> [String] {
        var o: [String] = []
        for (b, k) in blocks.enumerated() {
            let where_ = blocks.count > 1 ? "Program \(b + 1): " : ""
            for key in k.map.keys.sorted() { o.append(where_ + "LBL \(key) is already used: renumbered to LBL \(k.map[key]!) (its GTO / GSB too).") }
            for l in k.letterClashes where k.map[l] == nil {
                o.append(where_ + "LBL \(l) is already used and was not renumbered: GSB \(l) / GTO \(l) will find the first LBL \(l) after the current line.")
            }
            for l in k.unresolved { o.append(where_ + "LBL \(l) is already used and no free label is left to renumber it.") }
        }
        return o
    }
}

private func blockOrder(_ blocks: [Int]) -> [Int] {
    var order: [Int] = []
    for b in blocks where !order.contains(b) { order.append(b) }
    return order.isEmpty ? [0] : order
}

/// Clashing digit labels always get a free digit label; letter labels only when `renumberLetters`.
public func planRenumber(model: Int, existing: [ProgStep], incoming: [ProgStep], blocks: [Int], renumberLetters: Bool) -> RenumberPlan {
    var plan = RenumberPlan()
    plan.letterRenumbering = renumberLetters
    let ex = labelUse(model: model, steps: existing)
    var defined = ex.defined
    var taken = ex.defined.union(ex.referenced)
    let inc = labelUse(model: model, steps: incoming)
    taken.formUnion(inc.defined.union(inc.referenced))
    for b in blockOrder(blocks) {
        let sub = incoming.indices.filter { ($0 < blocks.count ? blocks[$0] : 0) == b }.map { incoming[$0] }
        let u = labelUse(model: model, steps: sub)
        var k = RenumberPlan.Block()
        var nowDefined = Set<String>()
        for l in u.defined.sorted(by: { Array($0.utf16).lexicographicallyPrecedes(Array($1.utf16)) }) {
            if !defined.contains(l) { nowDefined.insert(l); continue }
            k.clashes.append(l)
            let letter = isLetterLabel(l)
            if letter { k.letterClashes.append(l) }
            if letter && !renumberLetters { nowDefined.insert(l); continue }
            let pool = letter ? letterLabels(model) : digitLabels(model)
            guard let pick = pool.first(where: { !taken.contains($0) }) else { k.unresolved.append(l); nowDefined.insert(l); continue }
            k.map[l] = pick
            taken.insert(pick)
            nowDefined.insert(pick)
        }
        defined.formUnion(nowDefined)
        plan.blocks.append(k)
    }
    return plan
}

public func applyRenumber(model: Int, incoming: [ProgStep], blocks: [Int], plan: RenumberPlan) -> [ProgStep] {
    guard let cat = StepCatalog.forModel(model) else { return incoming }
    let order = blockOrder(blocks)
    var out = incoming
    for i in out.indices {
        let b = i < blocks.count ? blocks[i] : 0
        guard let bi = order.firstIndex(of: b), bi < plan.blocks.count else { continue }
        let map = plan.blocks[bi].map
        if map.isEmpty { continue }
        guard let e = cat.find(out[i].keys), let m = RX.match(labelPattern, e.mnemonic), let op = m[1], let l = m[2], let to = map[l] else { continue }
        if let n = cat.byMnemonic(op + " " + to) { out[i].keys = n.keys }
    }
    return out
}

// MARK: - memory

public struct FitReport: Equatable, Sendable {
    public var fits = true
    public var need = 0, available = 0          // 15C: bytes; 16C: lines
    public var registersAfter = -1              // 16C: storage registers left at this word size
    public var lostRegisters: [String] = []     // 16C: registers holding a value that the longer program takes over
    public var message = ""
    public init() {}
}

/// 16C: storage registers left when the program has `lines` lines (slots of 7 bytes, registers of ceil(ws/4) nibbles).
public func registers16(slotCount: Int, lines: Int, wordSize: Int) -> Int {
    let nibbles = max(1, (wordSize + 3) / 4)
    let freeSlots = max(0, slotCount - (lines + 6) / 7)
    return freeSlots * 14 / nibbles
}

/// Will `program` (the whole new program) fit the calculator in the state `s` (a snapshot with registers)?
public func checkFit(_ s: InspectorSnapshot, _ program: [ProgStep]) -> FitReport {
    var f = FitReport()
    guard let cat = StepCatalog.forModel(s.model) else { f.fits = false; f.message = "Programs can only be edited on the HP-15C and HP-16C."; return f }
    if s.model == 15 {
        f.need = program.reduce(0) { $0 + cat.bytes($1) }
        guard let pool = s.pool else { return f }
        f.available = (pool.free + pool.programRegisters) * 7
        if f.need > f.available {
            f.fits = false
            f.message = "The program would need \(f.need) bytes, but the calculator has \(f.available) for programs (free registers × 7 + the program's own). "
                + "Free registers or matrices (DIM (i), MATRIX 0)\(s.variant == 150 ? " or use the 15C (15.2) mode" : ""), then try again."
        }
        return f
    }
    f.need = program.count
    guard let p16 = s.pool16 else { return f }
    let slotCount = p16.slots
    f.available = slotCount * 7
    if f.need > f.available {
        f.fits = false
        f.message = "The program would have \(f.need) lines, but this \(p16.layout.title) holds at most \(f.available) (\(slotCount) slots of 7 bytes, with no registers left)."
        return f
    }
    f.registersAfter = registers16(slotCount: slotCount, lines: f.need, wordSize: s.wordSize != 0 ? s.wordSize : 16)
    if f.registersAfter < s.registers.count {
        for r in s.registers[max(0, f.registersAfter)...] where r.stored != 0 { f.lostRegisters.append(r.name) }
    }
    if !f.lostRegisters.isEmpty {
        f.message = "The longer program takes memory from the registers: only \(f.registersAfter) are left at word size \(s.wordSize), and "
            + "\(f.lostRegisters.joined(separator: ", ")) \(f.lostRegisters.count == 1 ? "holds" : "hold") a value that will be lost."
    }
    return f
}

// MARK: - edits (pure)

/// The program without steps first...last (1-based, inclusive).
public func deleteSteps(_ program: [ProgStep], first: Int, last: Int) -> [ProgStep] {
    program.enumerated().filter { $0.offset + 1 < first || $0.offset + 1 > last }.map(\.element)
}
/// The program with `incoming` after step `after` (0 = at the top).
public func insertSteps(_ program: [ProgStep], after: Int, _ incoming: [ProgStep]) -> [ProgStep] {
    let at = min(max(after, 0), program.count)
    return Array(program[..<at]) + incoming + Array(program[at...])
}

// MARK: - the paste preview (Paste Program Text sheet, and the quick paste from the clipboard)

/// Everything the Paste Program Text sheet shows for a text: the lines read, the label plan, the steps after
/// renumbering, the whole new program and the memory check. Pure, so the sheet stays thin and this is tested anywhere.
public struct ProgramPastePreview: Sendable {
    public let model: Int
    public let after: Int
    public let parse: ProgramParse
    public let plan: RenumberPlan
    public let steps: [ProgStep]            // the pasted steps, labels renumbered
    public let newProgram: [ProgStep]       // the whole program after the insert
    public let fit: FitReport

    public init(text: String, model: Int, existing: [ProgStep], after: Int, renumberLetters: Bool = false,
                choices: [Int: String] = [:], snapshot: InspectorSnapshot? = nil) {
        self.model = model
        self.after = min(max(after, 0), existing.count)
        parse = parseProgramText(text, model: model, choices: choices)
        plan = planRenumber(model: model, existing: existing, incoming: parse.steps, blocks: parse.stepBlocks, renumberLetters: renumberLetters)
        steps = applyRenumber(model: model, incoming: parse.steps, blocks: parse.stepBlocks, plan: plan)
        newProgram = insertSteps(existing, after: self.after, steps)
        fit = (snapshot != nil && !parse.steps.isEmpty) ? checkFit(snapshot!, newProgram) : FitReport()
    }
    public var canInsert: Bool { parse.ok && fit.fits }
    /// Straight in from the clipboard: it reads cleanly, fits, asks nothing (no letter label clash, no register lost).
    public var canPasteWithoutAsking: Bool { canInsert && !plan.anyLetterClash && fit.lostRegisters.isEmpty }
    public var summary: String {
        if !parse.modelError.isEmpty { return parse.modelError }
        if parse.steps.isEmpty && parse.errors == 0 && parse.ambiguous == 0 { return "No program steps yet." }
        var s = parse.summary
        if parse.errors > 0 { s += " — correct the lines marked in red." }
        else if parse.ambiguous > 0 { s += " — choose the step for the lines marked in orange." }
        else { s += ", inserted after step \(String(format: "%03d", after))." }
        return s
    }
    public var memoryText: String {
        if !fit.fits || !fit.lostRegisters.isEmpty { return fit.message }
        if parse.steps.isEmpty { return "" }
        return model == 15 ? "Memory: the program will take \(fit.need) of \(fit.available) bytes."
                           : "Memory: \(fit.need) lines; \(fit.registersAfter) registers left at this word size."
    }
    /// One row of the preview table per step, error or line to choose.
    public struct Row: Identifiable, Sendable {
        public var id: Int { line }
        public var line: Int
        public var stepNumber: Int?        // where the step will be
        public var keys: String
        public var names: String
        public var status: String
        public var kind: ParsedLine.Kind
        public var renumbered = false
        public var choices: [Choice] = []
    }
    public struct Choice: Identifiable, Hashable, Sendable {
        public var id: String { keys }
        public var keys: String
        public var title: String
    }
    public var rows: [Row] {
        guard let cat = StepCatalog.forModel(model) else { return [] }
        var out: [Row] = []
        var n = 0
        for l in parse.lines {
            switch l.kind {
            case .step:
                let shown = n < steps.count ? steps[n] : l.step
                n += 1
                var status = shown.keys != l.step.keys ? "label renumbered" : "ok"
                if !shown.comment.isEmpty { status += " · ; " + shown.comment }
                out.append(Row(line: l.line, stepNumber: after + n, keys: cat.displayKeys(shown), names: cat.mnemonic(shown), status: status,
                               kind: .step, renumbered: shown.keys != l.step.keys))
            case .error:
                out.append(Row(line: l.line, keys: trimmed(l.text), names: "", status: l.message, kind: .error))
            case .ambiguous:
                out.append(Row(line: l.line, keys: trimmed(l.text), names: "", status: l.message, kind: .ambiguous,
                               choices: l.choices.map { Choice(keys: $0.keys, title: "\(cat.mnemonic($0))   {\($0.keys)}") }))
            default: break
            }
        }
        return out
    }
}
