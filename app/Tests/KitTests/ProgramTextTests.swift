// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
//
// 0.7.8: program copy / paste (port of tst_programtext + tst_programedit): the step catalogues, reading program text in
// every accepted format, the messages for bad lines, ambiguous key names, label clashes and renumbering, the memory
// check and the edit helpers (no firmware); then, with the user's firmware, every catalogue step keyed in and
// paste-then-export giving the pasted text back on the HP-15C, the stock HP-16C and the 206-slot HP-16C.

import Foundation
import XCTest
#if canImport(VoyagerKit)
@testable import VoyagerKit
#endif

private func st(_ k: String, _ user: Bool = false) -> ProgStep { ProgStep(keys: k, user: user) }
private func keysOf(_ s: [ProgStep]) -> [String] { s.map { $0.user ? $0.keys + " u" : $0.keys } }

private let manz = """
# ------------------------------------------------------------------------------
# HEWLETT·PACKARD 15C Simulator program
#T:Mother's Kitchen
# ------------------------------------------------------------------------------

   000 {             } 
   001 {    42 21 11 } f LBL A
   002 {       44  0 } STO 0
   003 {       44 .3 } STO .3
   004 {    44 24  u } STO (i)
   005 {    43 30  5 } g TEST x=y
   006 {          48 } .
   007 {           7 } 7
   008 {       22 ,1 } GTO ,1
   009 {    45 16 11 } RCL MATRIX A
   010 {       43 32 } g RTN

"""

final class ProgramTextTests: XCTestCase {
    let c15 = StepCatalog.forModel(15)!, c16 = StepCatalog.forModel(16)!

    func testCatalogues() {
        XCTAssertNil(StepCatalog.forModel(12))
        XCTAssertGreaterThan(c15.entries.count, 600)
        XCTAssertGreaterThan(c16.entries.count, 230)
        XCTAssertEqual(c15.find("42,21,11")?.mnemonic, "f LBL A")
        XCTAssertEqual(c15.find("42 21 11"), c15.find("42,21,11"))
        XCTAssertEqual(c15.find("44 .3"), c15.find("44 ,3"))
        XCTAssertEqual(c15.find("45 48 3")?.mnemonic, "RCL .3")
        XCTAssertEqual(c15.find("43 30 0")?.keys, "43,30, 0")
        let u = c15.findUser("44 24 u"); XCTAssertNotNil(u.entry); XCTAssertTrue(u.user)
        XCTAssertNil(c15.find("44 1 u"))
        XCTAssertNil(c15.find("42,21,19"))
        XCTAssertEqual(c16.find("43,22, b")?.mnemonic, "g LBL B")
        XCTAssertEqual(c16.find("43 22 B"), c16.find("43,22, b"))
        XCTAssertEqual(c16.find("45 .d")?.mnemonic, "RCL .d")
        XCTAssertNil(c16.find("42,36, 8"))
        XCTAssertNil(c16.find("42 21 11"))
        XCTAssertEqual(c15.bytes(st("42,21,11")), 1)
        XCTAssertEqual(c15.bytes(st("22 .1")), 2)
        XCTAssertEqual(c15.bytes(st("44 11", true)), 2)
        XCTAssertEqual(c16.bytes(st("43,22, A")), 1)
    }

    func testKeyNames() {
        func one(_ c: StepCatalog, _ n: String) -> String { let v = c.named(n).entries; return v.count == 1 ? v[0].keys : "<\(v.count)>" }
        let cases15: [(String, String)] = [
            ("f LBL A", "42,21,11"), ("LBL A", "42,21,11"), ("lbl a", "42,21,11"), ("x<>y", "34"), ("x≷y", "34"), ("STO 1", "44 1"),
            ("STO1", "44 1"), ("RCL (i)", "45 24"), ("sqrt", "11"), ("√x", "11"), ("g x≤y", "43 10"), ("x<=y?", "43 10"),
            ("x=y", "43,30, 5"), ("g TEST 5", "43,30, 5"), ("TEST x≠0", "43,30, 0"), ("+/-", "16"), ("RDN", "33"), ("R↓", "33"),
            ("y^x", "14"), ("GSB .2", "32 .2"), ("XEQ .2", "32 .2"), ("f SOLVE A", "42,10,11"), ("RCL MATRIX A", "45,16,11"),
        ]
        for (n, k) in cases15 { XCTAssertEqual(one(c15, n), k, n) }
        let u = c15.named("STO A u")
        XCTAssertTrue(u.user); XCTAssertEqual(u.entries.map(\.keys), ["44 11"])
        let cases16: [(String, String)] = [
            ("LBL A", "43,22, A"), ("SL", "42 A"), ("x≷I", "42 22"), ("x<>(i)", "42 21"), ("WSIZE", "42 44"), ("HEX", "23"),
            ("DBL*", "43 20"), ("B", "b"), ("B?", "42 6"), ("x=y", "43 49"), ("x=y?", "43 49"),
        ]
        for (n, k) in cases16 { XCTAssertEqual(one(c16, n), k, n) }
        XCTAssertEqual(c16.named("g HEX").entries.count, 2)
        XCTAssertTrue(c15.named("WSIZE").entries.isEmpty)
    }

    func testOurClipboardTextRoundTrip() {
        for model in [15, 16] {
            var steps = model == 15
                ? [st("42,21,11"), st("44 .3"), st("44 11", true), st("43,30, 5"), st("22 .1"), st("7"), st("43 32")]
                : [st("43,22, A"), st("42 44"), st("45 .d"), st("A"), st("43 49"), st("21 b"), st("43 21")]
            steps[1].comment = "radius; in cm"
            steps[3].comment = "check"
            let text = programFragmentText(model: model, steps: steps, firstStep: 12, title: "Demo")
            XCTAssertTrue(text.hasPrefix("# VoyagerCalc program · HP-1\(model == 15 ? 5 : 6)C · 7 steps (012–018)"), text)
            let p = parseProgramText(text, model: model)
            XCTAssertTrue(p.ok, p.summary)
            XCTAssertEqual(p.detectedModel, model)
            XCTAssertEqual(keysOf(p.steps), keysOf(steps))
            XCTAssertEqual(p.steps[1].comment, "radius; in cm")
            XCTAssertEqual(p.steps[3].comment, "check")
            XCTAssertEqual(p.title, "Demo")
            let q = parseProgramText(text, model: model == 15 ? 16 : 15)
            XCTAssertFalse(q.ok)
            XCTAssertTrue(q.modelError.contains("HP-1\(model == 15 ? 5 : 6)C program"))
        }
    }

    func testManzFile() throws {
        let p = parseProgramText(manz, model: 15)
        XCTAssertTrue(p.ok, p.summary)
        XCTAssertEqual(p.detectedModel, 15)
        XCTAssertEqual(p.title, "Mother's Kitchen")
        XCTAssertEqual(keysOf(p.steps), ["42,21,11", "44 0", "44 .3", "44 24 u", "43,30, 5", "48", "7", "22 .1", "45,16,11", "43 32"])
        let m = try Manz15CProgram.parse(manz)
        let q = parseProgramText(decodeProgramFile(m.fileData()), model: 15)
        XCTAssertTrue(q.ok)
        XCTAssertEqual(keysOf(q.steps), keysOf(p.steps))
        let m2 = try Manz15CProgram.parse(programManzText(p.steps, title: p.title))
        XCTAssertEqual(m2.steps, m.steps)
        XCTAssertFalse(parseProgramText(manz, model: 16).modelError.isEmpty)
    }

    func testStepAndKeycodeListings() {
        let a = parseProgramText("001- 42,21,11\n002-    44  1\n003- 43 32\n", model: 15)
        XCTAssertTrue(a.ok); XCTAssertEqual(keysOf(a.steps), ["42,21,11", "44 1", "43 32"])
        let b = parseProgramText("01 42 21 12 LBL B\n02 45 2   RCL 2\n03 20  ×\n04 43 32  RTN\n", model: 15)
        XCTAssertTrue(b.ok, b.summary); XCTAssertEqual(keysOf(b.steps), ["42,21,12", "45 2", "20", "43 32"])
        let c = parseProgramText("42 21 11\n44 1\n43 32\n", model: 15)
        XCTAssertTrue(c.ok); XCTAssertEqual(keysOf(c.steps), ["42,21,11", "44 1", "43 32"])
        let d = parseProgramText("000 {          }\n001 { 43 22 A } g LBL A\n002 { 42 44 } f WSIZE\n003 { 43 21 } g RTN\n", model: 16)
        XCTAssertTrue(d.ok); XCTAssertEqual(keysOf(d.steps), ["43,22, A", "42 44", "43 21"])
    }

    func testKeyNameListings() {
        let a = parseProgramText("LBL A\nSTO 1   ; radius\nx<>y\n2\n*\ng RTN\n", model: 15)
        XCTAssertTrue(a.ok, a.summary)
        XCTAssertEqual(keysOf(a.steps), ["42,21,11", "44 1", "34", "2", "20", "43 32"])
        XCTAssertEqual(a.steps[1].comment, "radius")
        let b = parseProgramText("001 LBL A\n002 RCL 1\n003 2\n004 ×\n005 RTN\n", model: 16)
        XCTAssertTrue(b.ok, b.summary)
        XCTAssertEqual(keysOf(b.steps), ["43,22, A", "45 1", "2", "20", "43 21"])
        let c = parseProgramText("1 LBL B\n2 44 1\n3 RTN\n", model: 16)
        XCTAssertTrue(c.ok); XCTAssertEqual(keysOf(c.steps), ["43,22, b", "44 1", "43 21"])
        let d = parseProgramText("LBL A    start\nSL       shift\n", model: 16)
        XCTAssertTrue(d.ok); XCTAssertEqual(d.steps.map(\.comment), ["start", "shift"])
    }

    func testAmbiguityAndChoices() {
        let p = parseProgramText("LBL A\ng HEX\nRTN\n", model: 16)
        XCTAssertFalse(p.ok)
        XCTAssertEqual(p.ambiguous, 1)
        let l = p.lines[1]
        XCTAssertEqual(l.kind, .ambiguous)
        XCTAssertEqual(l.choices.count, 2)
        XCTAssertTrue(l.message.contains("choose"))
        let q = parseProgramText("LBL A\ng HEX\nRTN\n", model: 16, choices: [2: l.choices[1].keys])
        XCTAssertTrue(q.ok)
        XCTAssertEqual(q.steps[1].keys, l.choices[1].keys)
    }

    func testErrorsNameTheLine() {
        let p = parseProgramText("001-42,21,11\n002-42,21,19\n003-FOO\nSL\nWSIZE\n43 32\n", model: 15)
        XCTAssertEqual(p.errors, 4)
        XCTAssertEqual(p.lines[1].kind, .error)
        XCTAssertTrue(p.lines[1].message.contains("not HP-15C keycodes"), p.lines[1].message)
        XCTAssertTrue(p.lines[2].message.contains("Unknown key name “FOO”"), p.lines[2].message)
        XCTAssertTrue(p.lines[3].message.contains("HP-16C function"), p.lines[3].message)
        XCTAssertTrue(p.lines[4].message.contains("HP-16C function"), p.lines[4].message)
        XCTAssertEqual(p.steps.count, 2)
        XCTAssertTrue(parseProgramText("43,22, A\n", model: 15).lines[0].message.contains("HP-16C step"))
        XCTAssertFalse(parseProgramText("", model: 15).ok)
    }

    func testStepsFromTheListing() {
        let a = ProgramLine(line: 1, keys: "44 11", mnemonic: "STO A", prefix: "", bytes: [0xBF, 0x4A])
        let b = ProgramLine(line: 2, keys: "44 11", mnemonic: "STO A", prefix: "", bytes: [0x4A])
        let s = stepsFromListing(model: 15, lines: [a, b], comments: [2: "x"])
        XCTAssertTrue(s[0].user); XCTAssertFalse(s[1].user)
        XCTAssertEqual(s[1].comment, "x")
    }

    func testLabels() {
        let existing = [st("42,21, 1"), st("42,21,11"), st("32 1"), st("43 32")]
        let incoming = [st("42,21, 1"), st("42,21,11"), st("32 1"), st("22 11"), st("42,10, 1"), st("43 32")]
        let blocks = [Int](repeating: 0, count: incoming.count)
        let p = planRenumber(model: 15, existing: existing, incoming: incoming, blocks: blocks, renumberLetters: false)
        XCTAssertTrue(p.anyClash && p.anyLetterClash)
        XCTAssertEqual(p.blocks[0].map["1"], "0")
        XCTAssertNil(p.blocks[0].map["A"])
        XCTAssertEqual(keysOf(applyRenumber(model: 15, incoming: incoming, blocks: blocks, plan: p)), ["42,21, 0", "42,21,11", "32 0", "22 11", "42,10, 0", "43 32"])
        XCTAssertTrue(p.describe().joined(separator: "\n").contains("LBL 1 is already used: renumbered to LBL 0"))
        XCTAssertTrue(p.describe().joined(separator: "\n").contains("LBL A is already used and was not renumbered"))
        let q = planRenumber(model: 15, existing: existing, incoming: incoming, blocks: blocks, renumberLetters: true)
        XCTAssertEqual(q.blocks[0].map["A"], "B")
        XCTAssertEqual(keysOf(applyRenumber(model: 15, incoming: incoming, blocks: blocks, plan: q)), ["42,21, 0", "42,21,12", "32 0", "22 12", "42,10, 0", "43 32"])
        let two = [st("43,22, 1"), st("21 1"), st("43 21"), st("43,22, 1"), st("22 1"), st("43 21")]
        let r = planRenumber(model: 16, existing: [], incoming: two, blocks: [0, 0, 0, 1, 1, 1], renumberLetters: false)
        XCTAssertTrue(r.blocks[0].map.isEmpty)
        XCTAssertEqual(r.blocks[1].map["1"], "0")
        XCTAssertEqual(keysOf(applyRenumber(model: 16, incoming: two, blocks: [0, 0, 0, 1, 1, 1], plan: r)), ["43,22, 1", "21 1", "43 21", "43,22, 0", "22 0", "43 21"])
        XCTAssertTrue(labelUse(model: 15, steps: [st("22 25")]).referenced.isEmpty)
        let pp = parseProgramText("# file: a.txt\nLBL 1\nRTN\n# file: b.txt\nLBL 1\nRTN\n", model: 16)
        XCTAssertTrue(pp.ok)
        XCTAssertEqual(pp.stepBlocks, [0, 0, 1, 1])
    }

    func testMemoryFit() {
        var s = InspectorSnapshot(); s.model = 15; s.variant = 150
        var p = Pool15(); p.free = 2; p.programRegisters = 1; s.pool = p
        var prog = [ProgStep](repeating: st("1"), count: 21)
        XCTAssertTrue(checkFit(s, prog).fits)
        prog.append(st("2"))
        let f = checkFit(s, prog)
        XCTAssertFalse(f.fits); XCTAssertEqual(f.need, 22); XCTAssertEqual(f.available, 21)
        XCTAssertTrue(f.message.contains("15C (15.2)"))
        XCTAssertEqual(checkFit(s, [ProgStep](repeating: st("44 11", true), count: 11)).need, 22)
        XCTAssertEqual(registers16(slotCount: 29, lines: 0, wordSize: 16), 101)
        XCTAssertEqual(registers16(slotCount: 29, lines: 16, wordSize: 16), 91)
        XCTAssertEqual(registers16(slotCount: 29, lines: 203, wordSize: 16), 0)
        var t = InspectorSnapshot(); t.model = 16; t.wordSize = 16
        t.pool16 = Pool16(layout: .standard, wordSize: 16, lines: 0, registers: 101)
        for i in 0..<101 {
            let w: UInt64 = (i == 95 || i == 3) ? 7 : 0
            t.registers.append(RegisterValue(name: "R\(i)", text: "\(w)", decimal: "\(w)", isInteger: true, isNegative: false, number: Double(w), word: w, raw: w))
        }
        let g = checkFit(t, [ProgStep](repeating: st("1"), count: 30))
        XCTAssertTrue(g.fits); XCTAssertEqual(g.registersAfter, 84); XCTAssertEqual(g.lostRegisters, ["R95"])
        XCTAssertFalse(checkFit(t, [ProgStep](repeating: st("1"), count: 204)).fits)
    }

    func testEditHelpers() {
        let p = [st("1"), st("2"), st("3"), st("4")]
        XCTAssertEqual(keysOf(deleteSteps(p, first: 2, last: 3)), ["1", "4"])
        XCTAssertEqual(keysOf(insertSteps(p, after: 0, [st("9")])), ["9", "1", "2", "3", "4"])
        XCTAssertEqual(keysOf(insertSteps(p, after: 4, [st("9")])), ["1", "2", "3", "4", "9"])
        XCTAssertEqual(keysOf(insertSteps(p, after: 2, [st("8"), st("9")])), ["1", "2", "8", "9", "3", "4"])
        XCTAssertEqual(stepKeys(model: 16, st("43,22, A")), [32, 11, 0])
        XCTAssertEqual(stepKeys(model: 16, st("45 .d")), [34, 37, 3])
        XCTAssertEqual(stepKeys(model: 15, st("44 11", true)), [33, 0])
        XCTAssertNil(stepKeys(model: 15, st("43,22, A")))
    }

    // MARK: with the user's firmware

    private func machine(_ data: Data?, _ name: String) throws -> CalculatorMachine {
        guard let data else { throw XCTSkip("no \(name) firmware (set VC_FIRMWARE_DIR)") }
        let m = CalculatorMachine()
        try m.loadFirmware(data)
        try m.boot(restoring: nil)
        return m
    }
    private func listing(_ m: CalculatorMachine) -> [ProgStep] {
        stepsFromListing(model: m.model, lines: m.calc.inspect()?.program ?? [])
    }
    private static var stock16: Data? { Fixtures.find(["_baseline_hp16c-firmware.bin"]) }
    private static var any15: Data? {
        Fixtures.hp15c3ROM ?? Fixtures.find(["hp15c-3rom-mute120-fsm5-rel80-opt5cycle-debounce-menu-stopwatch-48fix-C5C5.bin"])
    }

    func testEveryCatalogueStepKeysIn() throws {
        var ran = 0
        for (data, name) in [(Self.any15, "HP-15C"), (Self.stock16, "HP-16C")] {
            guard data != nil else { continue }
            let m = try machine(data, name)
            let cat = StepCatalog.forModel(m.model)!
            var all = cat.entries.map { ProgStep(keys: $0.keys) }
            if m.model == 15 { all += cat.entries.filter(\.userCapable).map { ProgStep(keys: $0.keys, user: true) } }
            let chunk = m.model == 15 ? 120 : 180          // in parts that fit the memory
            var i = 0
            while i < all.count {
                let part = Array(all[i..<min(all.count, i + chunk)])
                _ = try m.enterProgram(part)
                XCTAssertEqual(listing(m), part, "\(name) steps \(i)…")
                i += chunk
            }
            ran += 1
        }
        if ran == 0 { throw XCTSkip("no firmware") }
    }

    func testPasteThenExportMatches() throws {
        let k15 = """
        # VoyagerCalc program · HP-15C · 9 steps (001–009)
        001-42,21,11    f LBL A
        002-44 .3       STO .3          ; keep
        003-44 11 u     STO A u
        004-42,21, 1    f LBL 1
        005-45,16,11    RCL MATRIX A
        006-22 .1       GTO .1
        007-43,30, 5    g TEST 5
        008-32 1        GSB 1
        009-43 32       g RTN

        """
        let k16 = """
        # VoyagerCalc program · HP-16C · 9 steps (001–009)
        001-43,22, A    g LBL A
        002-42 44       f WSIZE
        003-45 .d       RCL .d          ; keep
        004-43,22, 1    g LBL 1
        005-A           A
        006-42 22       f x≷I
        007-21 1        GSB 1
        008-43 49       g x=y?
        009-43 21       g RTN

        """
        let cases: [(Data?, String, Int, String)] = [
            (Self.any15, "HP-15C", 15, k15), (Self.stock16, "HP-16C", 16, k16), (Fixtures.firmware16Ext, "HP-16C 206", 16, k16),
        ]
        var ran = 0
        for (data, name, model, text) in cases {
            guard data != nil else { continue }
            let m = try machine(data, name)
            if model == 16 && m.model != 16 { try m.switchModel(to: 160) }
            XCTAssertEqual(m.model, model)
            let p = parseProgramText(text, model: model)
            XCTAssertTrue(p.ok, "\(name): \(p.summary)")
            _ = try m.enterProgram(p.steps)
            var comments: [Int: String] = [:]
            for (i, s) in p.steps.enumerated() where !s.comment.isEmpty { comments[i + 1] = s.comment }
            let back = stepsFromListing(model: model, lines: m.calc.inspect()?.program ?? [], comments: comments)
            XCTAssertEqual(programFragmentText(model: model, steps: back, firstStep: 1), text, name)
            ran += 1
        }
        if ran == 0 { throw XCTSkip("no firmware") }
    }

    func testRegistersAreKeptAndTooBigIsRefused() throws {
        let m = try machine(Self.any15, "HP-15C")
        for k in ["7", "STO", "1"] { try m.tap(VoyagerCalculator.keyCode(model: 15, name: k)!) }
        _ = try m.enterProgram([st("42,21,11"), st("43 32")])
        XCTAssertEqual(m.calc.inspect()?.registers.first { $0.name == "R1" }?.number, 7)
        let before = try m.memory()
        XCTAssertThrowsError(try m.enterProgram([ProgStep](repeating: st("36"), count: 600)))
        XCTAssertEqual(try m.memory(), before)
        XCTAssertEqual(listing(m).count, 2)
    }
}
