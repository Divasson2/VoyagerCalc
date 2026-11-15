// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
//
// ProgramEditing.swift - 0.7.8 program editing on the HP-15C and HP-16C (stock and 206; port of MainWindow's program
// editing in the Qt app): Copy / Cut / Delete / Paste After Step on the steps selected in Registers & Program, Edit ▸
// Paste Program Text… (the sheet in PasteProgramView.swift) and Insert Program File(s)…, Undo / Redo (20 levels).
// Every change builds the whole new program and keys it in through the firmware (Core/ProgramEntry.swift); a failure
// leaves the memory as it was. Each edit keeps the whole memory from before (and after) for Undo. Nothing goes to a real
// calculator: Write to Calculator stays a separate step. The memory file format is not touched.

import Foundation
import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// One edit, for Undo / Redo.
struct ProgramEditRecord: Equatable, Sendable {
    var before: Data, after: Data          // the whole memory before and right after the edit
    var docBefore: ProgramDocument, docAfter: ProgramDocument
    var variant: Int
    var firmware: String?
    var what: String
}

/// What the Paste Program Text sheet works on (taken when it opens).
struct PasteProgramRequest: Identifiable {
    let id = UUID()
    var model: Int
    var existing: [ProgStep]
    var after: Int
    var text: String
    var snapshot: InspectorSnapshot
}

extension AppModel {
    static let programUndoLevels = 20

    /// Copy works on a running 15C / 16C with the inspector; the rest also needs memory access and nothing else going on.
    var canCopyProgram: Bool { isRunning && hasInspector && !isSwitchingModel && (snapshot.model == 15 || snapshot.model == 16) }
    var canEditProgram: Bool { canCopyProgram && hasMemoryFiles && !isEditingProgram && !isImportingProgram && !usbBusyForEditing }
    private var usbBusyForEditing: Bool {
        #if os(macOS)
        return linkStatus != nil
        #else
        return false
        #endif
    }
    var undoProgramTitle: String { programUndo.last.map { "Undo \($0.what)" } ?? "Undo Program Edit" }
    var redoProgramTitle: String { programRedo.last.map { "Redo \($0.what)" } ?? "Redo Program Edit" }
    /// Paste goes after the last selected step, else after the current program line.
    var pasteTarget: Int { programSelection?.upperBound ?? inspection?.line ?? 0 }

    func forgetProgramEdits() { programUndo = []; programRedo = []; programSelection = nil }

    private func comments() -> [Int: String] {
        Dictionary(programDoc.comments.filter { !$0.orphaned }.map { ($0.step, $0.text) }, uniquingKeysWith: { a, _ in a })
    }
    func currentSteps(_ s: InspectorSnapshot) -> [ProgStep] {
        stepsFromListing(model: s.model, lines: s.hasProgram ? s.program : [], comments: comments())
    }
    private static func range(_ a: Int, _ b: Int) -> String { a == b ? String(format: "step %03d", a) : String(format: "steps %03d–%03d", a, b) }

    // MARK: selection

    /// A click on step `step` (Shift: extend the selection to it).
    func selectStep(_ step: Int, extend: Bool) {
        guard step > 0 else { programSelection = nil; return }
        if extend, let r = programSelection { programSelection = min(r.lowerBound, step)...max(r.upperBound, step) }
        else { programSelection = step...step }
    }

    // MARK: copy, cut, delete

    func copyProgramSteps(_ r: ClosedRange<Int>? = nil, simulatorText: Bool = false) {
        guard canCopyProgram, let r = r ?? programSelection else { return }
        fetchProgram { [weak self] s in
            guard let self, let s, s.model == 15 || s.model == 16 else { return }
            let all = self.currentSteps(s)
            let a = max(1, r.lowerBound), b = min(r.upperBound, all.count)
            guard a <= b else { return }
            let part = Array(all[(a - 1)..<b])
            let text = simulatorText ? programManzText(part, title: self.programDoc.title)
                                     : programFragmentText(model: s.model, steps: part, firstStep: a, title: self.programDoc.title)
            Self.setClipboard(text)
            self.programSelection = a...b
        }
    }

    func cutProgramSteps(_ r: ClosedRange<Int>? = nil) {
        guard canEditProgram, let r = r ?? programSelection else { return }
        fetchProgram { [weak self] s in
            guard let self, let s, s.model == 15 || s.model == 16 else { return }
            let all = self.currentSteps(s)
            let a = max(1, r.lowerBound), b = min(r.upperBound, all.count)
            guard a <= b else { return }
            Self.setClipboard(programFragmentText(model: s.model, steps: Array(all[(a - 1)..<b]), firstStep: a, title: self.programDoc.title))
            self.applyProgramEdit(deleteSteps(all, first: a, last: b), what: "Cut", select: nil,
                                  notice: "Cut \(Self.range(a, b)) (\(b - a + 1) step\(b > a ? "s" : "")) to the clipboard.")
        }
    }

    func deleteProgramSteps(_ r: ClosedRange<Int>? = nil) {
        guard canEditProgram, let r = r ?? programSelection else { return }
        fetchProgram { [weak self] s in
            guard let self, let s, s.model == 15 || s.model == 16 else { return }
            let all = self.currentSteps(s)
            let a = max(1, r.lowerBound), b = min(r.upperBound, all.count)
            guard a <= b else { return }
            self.applyProgramEdit(deleteSteps(all, first: a, last: b), what: "Delete", select: nil, notice: nil)
        }
    }

    // MARK: paste

    /// Edit ▸ Paste (after the selection): straight in when the clipboard reads cleanly and asks nothing, else the sheet.
    func pasteProgram(after: Int? = nil) {
        guard canEditProgram else { return }
        let text = Self.clipboardText()
        let at = after ?? pasteTarget
        fetchProgram { [weak self] s in
            guard let self, let s, s.model == 15 || s.model == 16 else { return }
            let existing = self.currentSteps(s)
            let p = ProgramPastePreview(text: text, model: s.model, existing: existing, after: at, snapshot: s)
            guard p.canPasteWithoutAsking else {
                self.pasteRequest = PasteProgramRequest(model: s.model, existing: existing, after: p.after, text: text, snapshot: s)
                return
            }
            let notice = p.plan.anyClash ? "Pasted \(p.steps.count) steps after step \(String(format: "%03d", p.after)). Labels renumbered: \(p.plan.describe().joined(separator: "; "))" : nil
            self.applyProgramEdit(p.newProgram, what: "Paste", select: (p.after + 1)...(p.after + p.steps.count), notice: notice)
        }
    }

    /// Edit ▸ Paste Program Text… (and dropped / added files): the sheet, prefilled with `text`.
    func pasteProgramText(after: Int? = nil, text: String = "") {
        guard canEditProgram else { return }
        let at = after ?? pasteTarget
        fetchProgram { [weak self] s in
            guard let self, let s, s.model == 15 || s.model == 16 else { return }
            let existing = self.currentSteps(s)
            self.pasteRequest = PasteProgramRequest(model: s.model, existing: existing, after: min(max(at, 0), existing.count), text: text, snapshot: s)
        }
    }

    /// The sheet's Insert.
    func insertFromSheet(_ p: ProgramPastePreview) {
        pasteRequest = nil
        guard p.canInsert, !p.steps.isEmpty else { return }
        #if os(macOS)
        if !p.fit.lostRegisters.isEmpty {
            let alert = NSAlert()
            alert.messageText = "Registers will be lost"
            alert.informativeText = p.fit.message + "\n\nInsert the steps anyway?"
            alert.addButton(withTitle: "Insert")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        #endif
        let notice = p.plan.anyClash ? "Inserted \(p.steps.count) steps after step \(String(format: "%03d", p.after)). \(p.plan.describe().joined(separator: "; "))" : nil
        applyProgramEdit(p.newProgram, what: "Paste", select: (p.after + 1)...(p.after + p.steps.count), notice: notice)
    }

    /// Program listings from files, one after the other, each marked as its own program (label clashes between them).
    static func programText(from urls: [URL]) throws -> String {
        var text = ""
        for url in urls {
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            if !text.isEmpty && !text.hasSuffix("\n") { text += "\n" }
            text += "# file: \(url.lastPathComponent)\n" + decodeProgramFile(data)
        }
        return text
    }

    #if os(macOS)
    /// Edit ▸ Insert Program File(s)…
    func insertProgramFiles(after: Int? = nil) {
        guard canEditProgram else { return }
        let panel = NSOpenPanel()
        panel.title = "Insert Program Files"
        panel.message = "Program listings (.txt) or HP-15C Simulator files (.15c), inserted one after the other. They are checked before anything is keyed in."
        panel.allowedContentTypes = [.plainText, .manz15c]
        panel.allowsOtherFileTypes = true
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        let at = after ?? pasteTarget
        let done: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            MainActor.assumeIsolated {
                guard let self, response == .OK, !panel.urls.isEmpty else { return }
                do { self.pasteProgramText(after: at, text: try Self.programText(from: panel.urls)) }
                catch { self.errorMessage = "The files cannot be read: \(error.localizedDescription)" }
            }
        }
        if let w = NSApp.keyWindow ?? NSApp.mainWindow { panel.beginSheetModal(for: w, completionHandler: done) }
        else { panel.begin(completionHandler: done) }
    }
    #endif

    // MARK: keying the new program in

    func applyProgramEdit(_ program: [ProgStep], what: String, select: ClosedRange<Int>?, notice: String?) {
        guard canEditProgram, let e = engine else { return }
        isEditingProgram = true
        let docBefore = programDoc        // now: an inspector update can rematch the notes before the job's answer arrives
        let variant = snapshot.variant, firmware = firmwareChecksum
        e.send(.perform { m in
            let r = Result { () -> (Data, Data, ProgramEntryReport, InspectorSnapshot?) in
                let before = try m.memory(turnBackOn: true)
                let report = try m.enterProgram(program)
                let after = try m.memory(turnBackOn: true)
                return (before, after, report, m.calc.inspect())
            }
            DispatchQueue.main.async { MainActor.assumeIsolated { [weak self] in
                self?.programEdited(r, program, what, select, notice, docBefore, variant, firmware)
            } }
        })
    }

    private func programEdited(_ r: Result<(Data, Data, ProgramEntryReport, InspectorSnapshot?), Error>, _ program: [ProgStep], _ what: String,
                               _ select: ClosedRange<Int>?, _ notice: String?, _ docBefore: ProgramDocument, _ variant: Int, _ firmware: String?) {
        isEditingProgram = false
        switch r {
        case .failure(let e):
            errorMessage = "\(what) did not work: " + ((e as? LocalizedError)?.errorDescription ?? "\(e)")
        case .success(let (before, after, report, snap)):
            var doc = docBefore
            if let snap {          // the step comments travel with their steps
                doc.comments = doc.comments.filter(\.orphaned)
                for (i, st) in program.enumerated() where !st.comment.isEmpty { doc.setComment(st.comment, at: i + 1, lines: snap.program) }
                lastProgramKeys = snap.program.map(\.keys)
            }
            programDoc = doc
            programUndo.append(ProgramEditRecord(before: before, after: after, docBefore: docBefore, docAfter: doc, variant: variant, firmware: firmware, what: what))
            if programUndo.count > Self.programUndoLevels { programUndo.removeFirst(programUndo.count - Self.programUndoLevels) }
            programRedo = []
            programSelection = select
            if persistState { saveStateNow(turnBackOn: true) }
            if !report.mismatches.isEmpty {
                let list = report.mismatches.prefix(5).map { String(format: "%03d", $0.step) + " {\($0.file)} → {\($0.calculator)}" }
                errorMessage = "The program was keyed in, but some steps differ: \(list.joined(separator: "; ")). Undo puts the program back."
            } else if let notice { self.notice = notice }
        }
    }

    // MARK: undo / redo

    func undoProgramEdit() { restoreProgramEdit(undo: true) }
    func redoProgramEdit() { restoreProgramEdit(undo: false) }

    private func restoreProgramEdit(undo: Bool) {
        guard let rec = (undo ? programUndo : programRedo).last, canEditProgram, let e = engine else { return }
        guard rec.variant == snapshot.variant, rec.firmware == firmwareChecksum else {
            forgetProgramEdits()
            errorMessage = "The model or firmware changed since the edit, so it cannot be undone."
            return
        }
        isEditingProgram = true
        e.send(.perform { m in
            let now = try? m.memory(turnBackOn: true)
            DispatchQueue.main.async { MainActor.assumeIsolated { [weak self] in
                guard let self else { return }
                self.isEditingProgram = false
                if now != (undo ? rec.after : rec.before) {
                    #if os(macOS)
                    let alert = NSAlert()
                    alert.messageText = undo ? "Undo \(rec.what)?" : "Redo \(rec.what)?"
                    alert.informativeText = "The calculator's memory changed after this edit (registers, settings or the program). \(undo ? "Undo" : "Redo") puts back the whole memory as it was \(undo ? "before" : "after") the edit, so those later changes are lost."
                    alert.addButton(withTitle: undo ? "Undo" : "Redo")
                    alert.addButton(withTitle: "Cancel")
                    guard alert.runModal() == .alertFirstButtonReturn else { return }
                    #endif
                }
                self.putProgramEdit(rec, undo: undo)
            } }
        })
    }

    private func putProgramEdit(_ rec: ProgramEditRecord, undo: Bool) {
        guard let e = engine else { return }
        if undo { programUndo.removeLast() } else { programRedo.removeLast() }
        isEditingProgram = true
        let target = undo ? rec.before : rec.after
        e.send(.perform { m in
            let r = Result { try m.putMemory(target) }
            DispatchQueue.main.async { MainActor.assumeIsolated { [weak self] in
                guard let self else { return }
                self.isEditingProgram = false
                if case .failure(let err) = r { self.errorMessage = (err as? LocalizedError)?.errorDescription ?? "\(err)"; return }
                if undo { self.programRedo.append(rec) } else { self.programUndo.append(rec) }
                self.programDoc = undo ? rec.docBefore : rec.docAfter
                self.lastProgramKeys = []
                self.programSelection = nil
                if self.persistState { self.saveStateNow(turnBackOn: true) }
            } }
        })
    }

    // MARK: clipboard

    static func setClipboard(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
    }
    static func clipboardText() -> String {
        #if os(macOS)
        return NSPasteboard.general.string(forType: .string) ?? ""
        #else
        return UIPasteboard.general.string ?? ""
        #endif
    }

    #if os(macOS)
    /// Edit menu ⌘C / ⌘X / ⌘V / ⌘Z go to a text field or table when one has the keyboard (the Program Info sheet, the
    /// Matrix Editor), else to the program steps.
    static func textHasKeyboard(for action: Selector) -> Bool {
        guard let t = NSApp.target(forAction: action) as? NSResponder else { return false }
        return t is NSText || t is NSTableView || t is NSOutlineView
    }
    static func forward(_ action: Selector) { NSApp.sendAction(action, to: nil, from: nil) }
    #endif
}
