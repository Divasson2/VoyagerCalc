// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
//
// InspectorView.swift - registers and program listing, read-only, updated live (at most 10
// times a second, CalculatorEngine). Mac: inspector sidebar (View > Show Registers & Program,
// ⌘I). iPad: inspector column. iPhone: a panel under (portrait) or beside (landscape) the
// calculator, so the keys stay usable while stepping through a program with SST.

import SwiftUI
#if os(macOS)
import AppKit
#endif

enum InspectorPane: String, CaseIterable, Identifiable {
    case both, registers, program
    var id: String { rawValue }
    var title: String {
        switch self { case .both: return "Both"; case .registers: return "Registers"; case .program: return "Program" }
    }
}

/// Snapshot tests render without scroll views and AppKit / UIKit controls (ImageRenderer
/// draws only pure SwiftUI): fixed rows around the program pointer, no picker.
private struct InspectorStaticKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var inspectorStatic: Bool {
        get { self[InspectorStaticKey.self] }
        set { self[InspectorStaticKey.self] = newValue }
    }
}

enum InspectorColors {
    // 0.6.5: the flyout panel stays light grey in the light appearance; the f / g legends use darker
    // colours there so they reach WCAG 4.5:1 on it (the bright gold / blue only gave 1.9:1 / 2.2:1).
    // The hex values are public so a test can compute the contrast ratios.
    static let panelLight: UInt32 = 0xECECEC, panelDark: UInt32 = 0x2C2C2E
    static let fLight: UInt32 = 0x7F4F00, fDark: UInt32 = 0xE3A33B
    static let gLight: UInt32 = 0x0A4F8C, gDark: UInt32 = 0x5AA9E6
    static let runningLight: UInt32 = 0x1B7A3C, runningDark: UInt32 = 0x4CBF6B
    static func panel(_ s: ColorScheme) -> Color { Color(rgb: s == .dark ? panelDark : panelLight) }
    /// 0.7.1: section headers (Stack, Memory, Matrices, Storage registers, Program) are opaque: the panel colour with a
    /// header tint composed on top, alpha 1, so pinned headers hide the rows scrolling under them (was the translucent .bar).
    static let headerLight: UInt32 = 0xE0E0E0, headerDark: UInt32 = 0x3A3A3C
    static func header(_ s: ColorScheme) -> Color { Color(rgb: s == .dark ? headerDark : headerLight) }
    static func f(_ s: ColorScheme) -> Color { Color(rgb: s == .dark ? fDark : fLight) }          // gold f legends
    static func g(_ s: ColorScheme) -> Color { Color(rgb: s == .dark ? gDark : gLight) }          // blue g legends
    static let changed = Color(rgb: 0xF2C14E)
    static let pointer = Color.accentColor
    static func running(_ s: ColorScheme) -> Color { Color(rgb: s == .dark ? runningDark : runningLight) }

    /// The program pointer: a soft green band behind the current line, a little stronger while
    /// a program runs. Light appearance: light green under dark text; dark appearance: a muted
    /// green under light text (a light band there would glare and wash out the text).
    static func pointerBand(_ scheme: ColorScheme, running: Bool) -> Color {
        scheme == .dark ? Color(rgb: running ? 0x3A7D4A : 0x2E5E3A) : Color(rgb: running ? 0xB4E5B4 : 0xD3F1D3)
    }
    /// f / g legend colours readable on the band.
    static func fOnBand(_ scheme: ColorScheme) -> Color { scheme == .dark ? Color(rgb: 0xF2C060) : Color(rgb: fLight) }
    static func gOnBand(_ scheme: ColorScheme) -> Color { scheme == .dark ? Color(rgb: 0x8CC8F5) : Color(rgb: gLight) }
}

struct InspectorView: View {
    @EnvironmentObject var app: AppModel
    @AppStorage("inspectorPane") private var pane: InspectorPane = .both
    var compact = false                          // iPhone panel: smaller header
    @Environment(\.inspectorStatic) private var isStatic
    @Environment(\.colorScheme) private var scheme
    @State private var draft = ""

    /// Step comments of the program notes, by step (0.5.6).
    private var comments: [Int: String] {
        Dictionary(app.programDoc.comments.filter { !$0.orphaned }.map { ($0.step, $0.text) }, uniquingKeysWith: { a, _ in a })
    }
    private func edit(_ step: Int) { draft = app.comment(at: step); app.editingCommentStep = step }
    private func program(_ s: InspectorSnapshot) -> ProgramPanel {
        var p = ProgramPanel(s: s, comments: comments, onEdit: edit, onKeys: { app.performKeys($0) })
        // 0.7.8: step selection and Copy / Cut / Delete / Paste (ProgramEditing.swift)
        p.selection = app.programSelection
        p.canCopy = app.canCopyProgram
        p.canEdit = app.canEditProgram
        p.onSelect = { step, extend in app.selectStep(step, extend: extend) }
        p.onCopy = { r, manz in app.copyProgramSteps(r, simulatorText: manz) }
        p.onCut = { app.cutProgramSteps($0) }
        p.onDelete = { app.deleteProgramSteps($0) }
        p.onPasteAfter = { app.pasteProgram(after: $0) }
        p.onPasteText = { app.pasteProgramText(after: $0) }
        return p
    }

    var body: some View {
        VStack(spacing: 0) {
            if let s = app.inspection {
                InspectorHeader(s: s, compact: compact)
                if !isStatic {
                    Picker("Show", selection: $pane) {
                        ForEach(InspectorPane.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .padding(.horizontal, 10).padding(.bottom, 6)
                }
                Divider()
                switch isStatic ? .both : pane {
                case .both:
                    RegistersPanel(s: s, onKeys: { app.performKeys($0) }).frame(minHeight: 0, maxHeight: .infinity)
                    Divider()
                    program(s).frame(minHeight: 0, maxHeight: .infinity)
                case .registers: RegistersPanel(s: s, onKeys: { app.performKeys($0) }).frame(minHeight: 0, maxHeight: .infinity)
                case .program: program(s).frame(minHeight: 0, maxHeight: .infinity)
                }
            } else {
                ContentUnavailableView("Nothing to inspect", systemImage: "memorychip",
                                       description: Text(app.isStock ? "HP's original 12C firmware keeps its registers and program in a layout this panel cannot read, so Registers & Program is not available with it."
                                                         : app.isRunning ? "The calculator is switching models." : "Choose a firmware file first."))
            }
        }
        .font(.system(size: 12))
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
        .clipped()
        .background(InspectorColors.panel(scheme))
        .alert(app.editingCommentStep.map { "Comment for step \(String(format: app.inspection?.model == 12 ? "%02d" : "%03d", $0))" } ?? "",
               isPresented: Binding(get: { app.editingCommentStep != nil }, set: { if !$0 { app.editingCommentStep = nil } })) {
            TextField("Comment", text: $draft)
            Button("Save") { if let st = app.editingCommentStep { app.setComment(draft, at: st) }; app.editingCommentStep = nil }
            Button("Remove", role: .destructive) { if let st = app.editingCommentStep { app.setComment("", at: st) }; app.editingCommentStep = nil }
            Button("Cancel", role: .cancel) { app.editingCommentStep = nil }
        } message: {
            Text("Shown in the listing and the exported documentation. It stays with this step when lines are inserted or deleted.")
        }
    }
}

/// Model, modes, flags, run state and program line.
struct InspectorHeader: View {
    let s: InspectorSnapshot
    @Environment(\.colorScheme) private var scheme
    var compact = false

    private var modelName: String {
        if s.model == 15 && (s.variant == 151 || s.variant == 153) { return "HP-15C (\(CalculatorMachine.imageName(s.variant, among: [151, 152, 153])))" }
        if s.model == 15 && s.variant == 152 { return "HP-15C (15.2)" }
        return "HP-\(s.model)C"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(modelName).font(.system(size: 13, weight: .semibold))
                if s.extendedMemory { Tag("ext. memory", color: .secondary) }
                if s.isComplex { Tag("Complex", color: Color(rgb: 0xE07A5F)) }
                Spacer()
                if s.running { Tag("RUNNING", color: InspectorColors.running(scheme)) }
                else if s.programMode { Tag("PRGM", color: InspectorColors.f(scheme)) }
            }
            if !s.firmwareName.isEmpty {
                Text(s.firmwareName).font(.caption2).foregroundStyle(.secondary)
                    .lineLimit(2).help(s.firmwareDetails)
            }
            HStack(spacing: 8) {
                if !s.modeSummary.isEmpty { Text(s.modeSummary).monospaced() }
                if s.model != 12 {
                    Text("flags " + (s.setFlags.isEmpty ? "–" : s.setFlags.map(flagName).joined(separator: " ")))
                        .help(flagHelp)
                }
                Spacer()
                if s.hasProgram { Text(String(format: "line %03d / %03d", s.line, s.lines)).monospaced() }
            }
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 10).padding(.top, compact ? 6 : 10).padding(.bottom, 6)
        .fixedSize(horizontal: false, vertical: true)
        .layoutPriority(1)
    }

    private func flagName(_ n: Int) -> String {
        if s.model == 16 && n == 4 { return "4(C)" }
        if s.model == 16 && n == 5 { return "5(G)" }
        if s.model == 15 && n == 8 { return "8(C)" }
        if s.model == 15 && n == 9 { return "9" }
        return "\(n)"
    }
    private var flagHelp: String {
        s.model == 16 ? "Flags set. 3: show leading zeros, 4: carry (C), 5: out of range (G)."
                      : "Flags set. 8: complex mode, 9: overflow (blinking display)."
    }
}

struct Tag: View {
    let text: String; let color: Color
    init(_ text: String, color: Color) { self.text = text; self.color = color }
    var body: some View {
        Text(text).font(.system(size: 10, weight: .bold)).padding(.horizontal, 5).padding(.vertical, 1)
            .foregroundStyle(color).overlay(RoundedRectangle(cornerRadius: 3).stroke(color.opacity(0.7)))
    }
}

// MARK: registers

struct RegistersPanel: View {
    let s: InspectorSnapshot
    var onKeys: ([Int]) -> Void = { _ in }
    @AppStorage("inspectorHideZeros") private var hideZeros = false
    @Environment(\.inspectorStatic) private var isStatic

    private var shown: [RegisterValue] { hideZeros ? s.registers.filter { $0.stored != 0 } : s.registers }

    var body: some View {
        if isStatic {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(title: s.model == 12 ? "Stack and financial registers" : "Stack")
                ForEach(stackShown) { row($0) }
                if let p = s.pool {
                    SectionHeader(title: "Memory")
                    PoolSection(pool: p)
                    SectionHeader(title: "Matrices")
                    ForEach(s.matrices) { MatrixRow(m: $0) }
                }
                if let p = s.pool16 { Pool16Section(pool: p) }
                SectionHeader(title: "Storage registers (\(s.registerCount))")
                ForEach(s.registers.prefix(8)) { RegisterRow(value: $0, base: s.base) }
                Spacer(minLength: 0)
            }
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
            .clipped()
        } else {
            scrolling
        }
    }

    /// Stack shown top-to-bottom the way users think of it: I, LAST X, T, Z, Y, X, then any others (12C financial registers).
    private var stackShown: [RegisterValue] {
        let top = ["I", "LAST X", "T", "Z", "Y", "X"]
        return top.compactMap { n in s.stack.first { $0.name == n } } + s.stack.filter { !top.contains($0.name) }
    }

    /// Stack rows: the imaginary part in complex mode, matrix descriptors by name.
    private func row(_ v: RegisterValue) -> RegisterRow {
        RegisterRow(value: v, base: s.base, imaginary: s.imaginary(of: v.name), descriptor: s.descriptorText(v),
                    actions: CalcActions.registerMenu(s, name: v.name), onKeys: onKeys)
    }

    private var scrolling: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                Section {
                    ForEach(stackShown) { row($0) }
                } header: { SectionHeader(title: s.model == 12 ? "Stack and financial registers" : "Stack") }
                if let p = s.pool {
                    Section { PoolSection(pool: p) } header: { SectionHeader(title: "Memory") }
                    Section { ForEach(s.matrices) { MatrixRow(m: $0) } } header: { SectionHeader(title: "Matrices") }
                }
                if let p = s.pool16 {
                    Section { Pool16Section(pool: p) } header: { SectionHeader(title: "Memory") }
                }
                Section {
                    ForEach(shown) { RegisterRow(value: $0, base: s.base, actions: CalcActions.registerMenu(s, name: $0.name), onKeys: onKeys) }
                    if shown.isEmpty { Text("All registers are zero.").foregroundStyle(.secondary).padding(10) }
                } header: {
                    SectionHeader(title: "Storage registers (\(s.registerCount))") {
                        Toggle("Non-zero only", isOn: $hideZeros).toggleStyle(.button).controlSize(.mini).font(.system(size: 10))
                    }
                }
            }
        }
    }
}

struct SectionHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack {
            Text(title.uppercased()).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            Spacer()
            trailing
        }
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(InspectorColors.header(scheme))         // opaque (0.7.1)
        .fixedSize(horizontal: false, vertical: true)
    }
}
extension SectionHeader where Trailing == EmptyView {
    init(title: String) { self.title = title; self.trailing = EmptyView() }
}

struct RegisterRow: View {
    let value: RegisterValue
    let base: Int
    var imaginary: RegisterValue? = nil      // 15C complex mode
    var descriptor: String? = nil           // "matrix A (2×3)"
    var actions: [CalcAction] = []          // 0.7.4: RCL / STO / STO+−×÷ / RCL+−×÷ / x≷, keyed as on the calculator
    var onKeys: ([Int]) -> Void = { _ in }
    @State private var flash = false

    /// Binary in groups of four for reading; the other bases as the calculator shows them.
    private var shownText: String {
        if let descriptor { return descriptor }
        if let im = imaginary {
            let neg = im.text.hasPrefix("-")
            return "\(value.text) \(neg ? "−" : "+") \(neg ? String(im.text.dropFirst()) : im.text)i"
        }
        guard value.isInteger, base == 2, value.text.count > 8 else { return value.text }
        var out = ""
        for (i, ch) in value.text.reversed().enumerated() {
            if i > 0 && i % 4 == 0 { out.append(" ") }
            out.append(ch)
        }
        return String(out.reversed())
    }
    private var suffix: String {
        guard value.isInteger else { return "" }
        switch base { case 16: return "h"; case 8: return "o"; case 2: return "b"; default: return "d" }
    }
    private var help: String {
        value.isInteger ? "\(value.name) = \(value.decimal) (decimal)" : "\(value.name) = \(value.text)"
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(value.name).foregroundStyle(.secondary).frame(width: 52, alignment: .leading)
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 0) {
                HStack(spacing: 3) {
                    Text(shownText).monospaced().lineLimit(1).minimumScaleFactor(0.5).textSelection(.enabled)
                    if !suffix.isEmpty { Text(suffix).foregroundStyle(.secondary).font(.system(size: 10)) }
                }
                if value.isInteger && base != 10 {
                    Text(value.decimal).font(.system(size: 10)).monospaced().foregroundStyle(.tertiary).lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 3)
        .fixedSize(horizontal: false, vertical: true)
        .background(InspectorColors.changed.opacity(flash ? 0.35 : 0))
        .contentShape(Rectangle())
        .help(help)
        .contextMenu {
            Button("Copy \(value.text)") { copy(value.text) }
            if value.isInteger { Button("Copy decimal \(value.decimal)") { copy(value.decimal) } }
            CalcActionItems(actions: actions, onKeys: onKeys, separatorFirst: true)
        }
        .onChange(of: value.stored &+ (imaginary?.raw ?? 0)) { _, _ in
            flash = true
            withAnimation(.easeOut(duration: 1.2).delay(0.4)) { flash = false }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Context-menu items for CalcActions (separators where the action asks for one).
struct CalcActionItems: View {
    let actions: [CalcAction]
    var onKeys: ([Int]) -> Void
    var separatorFirst = false
    var body: some View {
        if !actions.isEmpty {
            if separatorFirst { Divider() }
            ForEach(Array(actions.enumerated()), id: \.offset) { _, a in
                if a.separatorBefore { Divider() }
                Button(a.title) { onKeys(a.keys) }.disabled(!a.enabled)
            }
        }
    }
}

func copy(_ s: String) {
    #if os(macOS)
    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s, forType: .string)
    #else
    UIPasteboard.general.string = s
    #endif
}

// MARK: program

struct ProgramPanel: View {
    let s: InspectorSnapshot
    var comments: [Int: String] = [:]
    var onEdit: (Int) -> Void = { _ in }
    var onKeys: ([Int]) -> Void = { _ in }       // 0.7.4: GTO nnn
    // 0.7.8: program editing
    var selection: ClosedRange<Int>?
    var canCopy = false, canEdit = false
    var onSelect: (Int, Bool) -> Void = { _, _ in }
    var onCopy: (ClosedRange<Int>, Bool) -> Void = { _, _ in }
    var onCut: (ClosedRange<Int>) -> Void = { _ in }
    var onDelete: (ClosedRange<Int>) -> Void = { _ in }
    var onPasteAfter: (Int) -> Void = { _ in }
    var onPasteText: (Int) -> Void = { _ in }
    @Environment(\.inspectorStatic) private var isStatic

    private static func rangeTitle(_ r: ClosedRange<Int>) -> String {
        r.lowerBound == r.upperBound ? String(format: "Step %03d", r.lowerBound) : String(format: "Steps %03d–%03d", r.lowerBound, r.upperBound)
    }
    private var shiftIsDown: Bool {
        #if os(macOS)
        return NSEvent.modifierFlags.contains(.shift)
        #else
        return false
        #endif
    }
    /// Copy / Cut / Delete for the selection (the clicked step when it is outside it), Paste after it.
    @ViewBuilder private func editItems(_ line: Int) -> some View {
        if canCopy {
            let r: ClosedRange<Int>? = line > 0 ? ((selection?.contains(line) ?? false) ? selection : line...line) : selection
            if let r {
                Button("Copy \(Self.rangeTitle(r))") { onCopy(r, false) }
                if s.model == 15 { Button("Copy \(Self.rangeTitle(r)) as HP-15C Simulator Text") { onCopy(r, true) } }
                Button("Cut \(Self.rangeTitle(r))") { onCut(r) }.disabled(!canEdit)
                Button("Delete \(Self.rangeTitle(r))") { onDelete(r) }.disabled(!canEdit)
                Divider()
            }
            let at = r?.upperBound ?? line
            Button(at == 0 ? "Paste at the Top" : String(format: "Paste After Step %03d", at)) { onPasteAfter(at) }.disabled(!canEdit)
            Button("Paste Program Text…") { onPasteText(at) }.disabled(!canEdit)
            Divider()
        }
    }

    private func gtoItem(_ line: Int) -> some View {
        let a = CalcActions.gto(s, line: line)
        return Button(a.title) { onKeys(a.keys) }.disabled(!a.enabled)
    }

    private var zero: String { s.model == 12 ? "00" : "000" }

    var body: some View {
        if isStatic && s.hasProgram {
            let first = max(0, s.line - 4)
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(title: "Program (\(s.lines) lines)")
                if first == 0 { ProgramRow(label: zero, keys: "", mnemonic: "", prefix: "", current: s.line == 0, running: s.running) }
                ForEach(s.program.filter { $0.line >= max(1, first) && $0.line < first + 14 }) { p in
                    ProgramRow(label: p.number(model: s.model), keys: p.keys, mnemonic: p.mnemonic, prefix: p.prefix,
                               current: p.line == s.line, running: s.running, comment: comments[p.line] ?? "")
                }
                Spacer(minLength: 0)
            }
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
            .clipped()
        } else if !s.hasProgram {
            ContentUnavailableView("No program listing", systemImage: "list.number",
                                   description: Text("This calculator image has no program memory the inspector can read."))
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        Section {
                            ProgramRow(label: zero, keys: "", mnemonic: "", prefix: "", current: s.line == 0, running: s.running)
                                .contentShape(Rectangle())
                                .onTapGesture { onSelect(0, false) }
                                .contextMenu { gtoItem(0); Divider(); editItems(0) }.id(0)
                            ForEach(s.program) { p in
                                ProgramRow(label: p.number(model: s.model), keys: p.keys, mnemonic: p.mnemonic, prefix: p.prefix,
                                           current: p.line == s.line, running: s.running, comment: comments[p.line] ?? "",
                                           selected: selection?.contains(p.line) ?? false)
                                    .contentShape(Rectangle())
                                    .onTapGesture(count: 2) { onEdit(p.line) }
                                    .onTapGesture { if canCopy { onSelect(p.line, shiftIsDown) } }      // 0.7.8: Shift-click for a range
                                    .contextMenu {
                                        gtoItem(p.line)
                                        Divider()
                                        editItems(p.line)
                                        Button(comments[p.line] == nil ? "Add Comment…" : "Edit Comment…") { onEdit(p.line) }
                                    }
                                    .id(p.line)
                            }
                        } header: { SectionHeader(title: "Program (\(s.lines) lines)") }
                    }
                }
                .onAppear { proxy.scrollTo(s.line, anchor: .center) }
                .onChange(of: s.line) { _, line in
                    if s.running { proxy.scrollTo(line, anchor: .center) }
                    else { withAnimation(.easeInOut(duration: 0.15)) { proxy.scrollTo(line, anchor: .center) } }
                }
            }
        }
    }
}

struct ProgramRow: View {
    let label: String, keys: String, mnemonic: String, prefix: String
    let current: Bool, running: Bool
    var comment = ""
    var selected = false                         // 0.7.8: part of the step selection
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 6) {
            Text(label + "-").monospaced()
                .foregroundStyle(current ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            Text(keys).monospaced().frame(width: 86, alignment: .leading)
            if !prefix.isEmpty {
                Text(prefix).bold().foregroundStyle(prefixColor)
            }
            Text(mnemonic)
            if !comment.isEmpty {
                Text(comment).italic().foregroundStyle(.secondary).truncationMode(.tail)
                    .padding(.leading, 6).help(comment)
            }
            Spacer(minLength: 0)
        }
        .fontWeight(current ? .semibold : .regular)
        .lineLimit(1)
        .padding(.horizontal, 10).padding(.vertical, 2)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(current ? InspectorColors.pointerBand(scheme, running: running) : Color.clear)
        .background(selected ? Color.accentColor.opacity(0.32) : Color.clear)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(current || selected ? .isSelected : [])
    }

    private var prefixColor: Color {
        if current { return prefix == "f" ? InspectorColors.fOnBand(scheme) : InspectorColors.gOnBand(scheme) }
        return prefix == "f" ? InspectorColors.f(scheme) : InspectorColors.g(scheme)
    }
}

/// Green is capacity available to storage, orange is allocated program space (not nonzero usage).
struct Pool16Section: View {
    let pool: Pool16
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(pool.layout.title).font(.caption).bold()
            GeometryReader { g in
                HStack(spacing: 1) {
                    Color.green.frame(width: max(0, g.size.width * Double(pool.availableSlots) / Double(pool.slots)))
                    Color.orange
                }
            }.frame(height: 9).accessibilityLabel(pool.summary)
            Text(pool.summary).font(.caption2)
            Text(pool.range).font(.caption2).foregroundStyle(.secondary)
        }.padding(10)
    }
}
