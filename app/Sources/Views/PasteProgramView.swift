// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
//
// PasteProgramView.swift - Edit ▸ Paste Program Text… (0.7.8; the Qt app's PasteProgramDialog). A text box for one or
// more program listings (typed, pasted, or added from .txt / .15c files), a live line-by-line check (step, keycodes, key
// names, what is wrong with a line), a choice for key names that fit more than one step, the label clashes with the
// program in the calculator (clashing digit labels are renumbered; letter labels only when asked), the memory check,
// and where to insert. The logic is Core's ProgramPastePreview; nothing is keyed in until Insert.

import SwiftUI
import UniformTypeIdentifiers

struct PasteProgramView: View {
    @EnvironmentObject var app: AppModel
    let request: PasteProgramRequest
    @State private var text: String
    @State private var after: Int
    @State private var renumberLetters = false
    @State private var choices: [Int: String] = [:]
    @State private var addingFiles = false
    @Environment(\.colorScheme) private var scheme

    init(request: PasteProgramRequest) {
        self.request = request
        _text = State(initialValue: request.text)
        _after = State(initialValue: request.after)
    }

    private var preview: ProgramPastePreview {
        ProgramPastePreview(text: text, model: request.model, existing: request.existing, after: after,
                     renumberLetters: renumberLetters, choices: choices, snapshot: request.snapshot)
    }
    private var red: Color { scheme == .dark ? Color(red: 1, green: 0.54, blue: 0.5) : Color(red: 0.7, green: 0.15, blue: 0.12) }
    private var orange: Color { scheme == .dark ? Color(red: 0.95, green: 0.76, blue: 0.31) : Color(red: 0.54, green: 0.35, blue: 0) }
    private var green: Color { scheme == .dark ? Color(red: 0.5, green: 0.79, blue: 0.58) : Color(red: 0.1, green: 0.48, blue: 0.24) }
    private var modelName: String { StepCatalog.forModel(request.model)?.modelName ?? "" }

    var body: some View {
        let p = preview
        VStack(alignment: .leading, spacing: 8) {
            Text("Paste Program Text — \(modelName)").font(.headline)
            Text("Paste or type a program listing: our copied steps, “Export Listing as Text”, HP-15C Simulator files, step numbers with keycodes (001-42,21,11, 12 { 43 22 A }) or key names only (LBL A, STO 1, x<>y). Text after ; is a step comment. Several files can be added one after the other. A program can have at most 999 lines.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextEditor(text: $text)
                .font(.system(size: 12, design: .monospaced))
                .frame(minHeight: 140)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.secondary.opacity(0.35)))
            Table(p.rows) {
                TableColumn("Line") { r in Text("\(r.line)").monospacedDigit() }.width(40)
                TableColumn("Step") { r in Text(r.stepNumber.map { String(format: "%03d", $0) } ?? "").monospacedDigit() }.width(44)
                TableColumn("Keycodes") { r in Text(r.keys).monospaced().foregroundStyle(r.kind == .step ? Color.primary : color(r)) }.width(min: 90, ideal: 110)
                TableColumn("Key names") { r in Text(r.names) }.width(min: 100, ideal: 140)
                TableColumn("Check") { r in
                    if r.kind == .ambiguous {
                        Picker("", selection: Binding(get: { choices[r.line] ?? "" }, set: { choices[r.line] = $0.isEmpty ? nil : $0 })) {
                            Text("Choose…").tag("")
                            ForEach(r.choices) { c in Text(c.title).tag(c.keys) }
                        }
                        .labelsHidden()
                        .help(r.status)
                    } else {
                        Text(r.status).foregroundStyle(color(r)).help(r.status)
                    }
                }
            }
            .frame(minHeight: 160)
            HStack {
                Button("Paste from Clipboard") {
                    let t = AppModel.clipboardText()
                    guard !t.isEmpty else { return }
                    text = text.isEmpty || text.hasSuffix("\n") ? text + t : text + "\n" + t
                }
                Button("Add File(s)…") { addingFiles = true }
                Button("Clear") { text = ""; choices = [:] }
                Spacer()
                Stepper(value: $after, in: 0...max(0, request.existing.count)) {
                    Text("Insert after step \(after == 0 ? "000 (top)" : String(format: "%03d", after))").monospacedDigit()
                }
                .help("The pasted steps go after this step, as when keying them in on the calculator. \(request.existing.count) = after the last step.")
            }
            Text(p.summary).foregroundStyle(!p.parse.modelError.isEmpty || p.parse.errors > 0 ? red : p.parse.ambiguous > 0 ? orange : .primary)
            ForEach(p.plan.describe(), id: \.self) { Text($0).font(.callout) }
            if p.plan.anyLetterClash || renumberLetters {
                Toggle("Also renumber clashing letter labels (\(request.model == 15 ? "A–E" : "A–F")) — this changes which key starts the pasted program", isOn: $renumberLetters)
            }
            if !p.memoryText.isEmpty {
                Text(p.memoryText).foregroundStyle(!p.fit.fits ? red : !p.fit.lostRegisters.isEmpty ? orange : green)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { app.pasteRequest = nil }.keyboardShortcut(.cancelAction)
                Button(p.fit.lostRegisters.isEmpty ? "Insert" : "Insert (registers will be lost)") { app.insertFromSheet(p) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!p.canInsert)
            }
        }
        .padding(16)
        .frame(minWidth: 760, idealWidth: 860, minHeight: 600, idealHeight: 660)
        .fileImporter(isPresented: $addingFiles, allowedContentTypes: [.plainText, .manz15c, .data], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            do {
                let more = try AppModel.programText(from: urls)
                text = text.isEmpty || text.hasSuffix("\n") ? text + more : text + "\n" + more
            } catch { app.errorMessage = "The files cannot be read: \(error.localizedDescription)" }
        }
    }

    private func color(_ r: ProgramPastePreview.Row) -> Color {
        switch r.kind {
        case .error: return red
        case .ambiguous: return orange
        default: return r.renumbered ? orange : (r.status.hasPrefix("ok") ? green : .primary)
        }
    }
}
