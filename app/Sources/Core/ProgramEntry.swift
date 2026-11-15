// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
//
// ProgramEntry.swift - key a whole program into the emulated HP-15C or HP-16C (0.7.8, program copy / paste; port of
// ProgramEntry.cpp). Generalises ProgramEntry15: program mode, CLEAR PRGM, then every step's keys as a person would
// press them, so the calculator's own firmware encodes the steps and takes the memory they need (15C pool, 16C
// registers, stock or 206-slot layout). Registers, matrices and settings are kept. Each step is checked as it goes in
// and the final listing is compared step by step; on any problem the memory from before is put back.
// The memory file format is never touched: only keys are pressed.

import Foundation

public struct ProgramEditError: Error, LocalizedError, Equatable {
    public var message: String
    public init(_ m: String) { message = m }
    public var errorDescription: String? { message }
}

private let keyDot = 37

/// 16C: keycode -> face key. Digits 0–9 are their keys, A–F the top-left six keys, two-digit codes are row/column.
private func key16(_ tok: String) -> Int? {
    if tok.count == 1, let c = tok.first, "ABCDEF".contains(c) { return Int(c.asciiValue! - Character("A").asciiValue!) }
    guard let code = Int(tok) else { return nil }
    if tok.count == 1 { return HP15CKeyEntry.keyIndex(code) }       // the digit keys are in the same places
    let row = code / 10, col = code % 10
    guard (1...4).contains(row) else { return nil }
    return (row - 1) * 10 + (col == 0 ? 9 : col - 1)
}

/// The face keys (CalculatorMachine tap indexes) for one step; nil when the step cannot be keyed on this model.
public func stepKeys(model: Int, _ s: ProgStep) -> [Int]? {
    guard let cat = StepCatalog.forModel(model), cat.find(s.keys) != nil else { return nil }
    if model == 15 {
        guard var t = HP15CKeycodes.parseDisplay(s.keys) else { return nil }
        if s.user { t.append(.user) }
        return HP15CKeyEntry.keys(for: HP15CStep(t))
    }
    var out: [Int] = []
    for tk in cat.tokenKey(s.keys).split(separator: " ").map(String.init) {
        if tk.hasPrefix(".") {
            guard let d = key16(String(tk.dropFirst())) else { return nil }
            out += [keyDot, d]
            continue
        }
        guard let k = key16(tk) else { return nil }
        out.append(k)
    }
    return out
}

extension CalculatorMachine {
    private func lit(_ label: String) -> Bool {
        calc.lcd().annunciators(for: CalculatorModel.with(id: calc.model)).contains { $0.label == label }
    }
    private func key(_ code: Int) throws { try calc.tap(code, holdMs: 80, afterMs: 220) }

    /// Replace the program with `steps` (the whole new program). Runs on the engine thread. Throws ProgramEditError with a
    /// message for the user; the memory is then as before.
    public func enterProgram(_ steps: [ProgStep]) throws -> ProgramEntryReport {
        let model = calc.model
        guard let cat = StepCatalog.forModel(model) else { throw ProgramEditError("Programs can only be pasted on the HP-15C and HP-16C. Switch the model first.") }
        var keys: [[Int]] = []
        for (i, s) in steps.enumerated() {
            guard let k = stepKeys(model: model, s) else { throw ProgramEditError("The \(cat.modelName) cannot take step \(String(format: "%03d", i + 1)) {\(cat.displayKeys(s))}.") }
            keys.append(k)
        }
        try powerOn()
        guard let s0 = calc.inspect(includeProgram: true, maxRegisters: 4096) else { throw ProgramEditError("The calculator's memory cannot be read.") }
        if s0.running { throw ProgramEditError("The calculator is running a program. Stop it (R/S) and try again.") }
        let fit = checkFit(s0, steps)
        if !fit.fits { throw ProgramEditError(fit.message) }
        let before = try memory(turnBackOn: true)
        do {
            return try enterSteps(steps, keys, cat)
        } catch {
            try? putMemory(before)
            throw error
        }
    }

    private func enterSteps(_ steps: [ProgStep], _ keys: [[Int]], _ cat: StepCatalog) throws -> ProgramEntryReport {
        let model = calc.model
        let F = HP15CKeyEntry.keyF, G = HP15CKeyEntry.keyG
        func lines() -> Int { calc.inspect(includeProgram: false, maxRegisters: 0)?.lines ?? 0 }
        func no(_ i: Int) -> String { String(format: "%03d", i) }
        if calc.lcd().text.contains("rror") { try key(MachineKeys.backspace) }
        if !lit("PRGM") { try key(G); try key(MachineKeys.runStop) }                 // g P/R
        guard lit("PRGM") else { throw ProgramEditError("The calculator did not go into program mode (g P/R). Clear any message on its display and try again.") }
        try key(F); try key(MachineKeys.rollDown)                                   // f CLEAR PRGM (program only)
        if lines() != 0 { throw ProgramEditError("The calculator did not clear its program (f CLEAR PRGM).") }
        let userAtStart = model == 15 && lit("USER")
        var user = userAtStart
        func setUser(_ on: Bool) throws { if model == 15 && user != on { try key(F); try key(HP15CKeyEntry.keyRCL); user = on } }
        var n = 0
        for (i, step) in steps.enumerated() {
            try setUser(step.user)
            for k in keys[i] { try key(k) }
            let text = calc.lcd().text
            let now = lines()
            if text.contains("rror") {
                try? key(MachineKeys.backspace)
                if text.contains("4") {
                    throw ProgramEditError("The calculator ran out of memory (Error 4) at step \(no(i + 1)) {\(cat.displayKeys(step))}. The calculator's memory is as before.")
                }
                throw ProgramEditError("The calculator did not take step \(no(i + 1)) {\(cat.displayKeys(step))} (display: “\(text.trimmingCharacters(in: .whitespaces))”). The calculator's memory is as before.")
            }
            guard now == n + 1 else {
                throw ProgramEditError("The calculator did not take step \(no(i + 1)) {\(cat.displayKeys(step))} (display: “\(text.trimmingCharacters(in: .whitespaces))”). The calculator's memory is as before.")
            }
            n = now
        }
        try setUser(userAtStart)
        try key(G); try key(MachineKeys.runStop)                                    // back to run mode
        var report = ProgramEntryReport(steps: steps.count)
        let got = stepsFromListing(model: model, lines: calc.inspect()?.program ?? [])
        for (i, s) in steps.enumerated() {
            let g = i < got.count ? got[i] : ProgStep(keys: "")
            if cat.tokenKey(g.keys) != cat.tokenKey(s.keys) || g.user != s.user {
                report.mismatches.append((i + 1, cat.displayKeys(s), cat.displayKeys(g)))
            }
        }
        if got.count != steps.count || !report.mismatches.isEmpty {
            let first = report.mismatches.first.map { " (step \(no($0.step)): {\($0.file)} became {\($0.calculator)})" } ?? ""
            throw ProgramEditError("The program in the calculator does not match what was keyed in\(first). The calculator's memory is as before.")
        }
        return report
    }
}
