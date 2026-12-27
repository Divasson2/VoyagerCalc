// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
//
// HP-16C memory layouts. 0.7.7: only two, stock (29 slots, 203 bytes at 0x6F0) and extended 206 slots
// (EAEA / C9C9 / ECEC, 0x168..0x7D7, R0–R720 at WS16). Retired intermediate builds are unsupported for memory
// and the inspector; an unknown extended ROM is detected as 206 or left for the user to choose.
// (core/tests/test_mem16.c and test_layout206.c check the C side in depth.)

import Foundation
import XCTest
#if canImport(VoyagerKit)
@testable import VoyagerKit
#endif

private let eaeaNames = ["HP16c-enhanced-152-pool206-EAEA-TEST.bin", "HP16c-enhanced-152-pool206-EAEA.bin"]
private let stockNames = ["_baseline_hp16c-firmware.bin", "hp16c-firmware.bin"]

final class MemoryLayoutTests: XCTestCase {
    private func fw(_ names: [String]) throws -> Data {
        guard let d = Fixtures.find(names) else { throw XCTSkip("User-owned firmware absent: " + names[0]) }
        return d
    }
    func testPrecheckOnEAEAAndStock() throws {
        let ea = try fw(eaeaNames), st = try fw(stockNames)
        var std = Data(count: VoyagerCalculator.memorySize); std[0x6F8] = 1           // data only in the stock pool
        var wide = Data(count: VoyagerCalculator.memorySize); wide[0x168] = 1          // data below the stock pool
        let a = CalculatorMachine.layoutCheck(std, firmware: ea, variant: 160)
        XCTAssertEqual(a?.verdict, .warn)
        XCTAssertTrue(a?.message.contains("sparse 206-slot") == true, a?.message ?? "")
        XCTAssertEqual(CalculatorMachine.layoutCheck(wide, firmware: ea, variant: 160)?.verdict, .ok)
        XCTAssertEqual(CalculatorMachine.layoutCheck(wide, firmware: st, variant: 160)?.verdict, .warn)
        XCTAssertEqual(CalculatorMachine.layoutCheck(std, firmware: st, variant: 160)?.verdict, .ok)
        XCTAssertEqual(CalculatorMachine.layoutCheck(Data(count: VoyagerCalculator.memorySize), firmware: ea, variant: 160)?.verdict, .ok)
    }
    func testRetiredBuildIsUnsupportedNotAnotherLayout() throws {
        guard let b7 = Fixtures.retired16 else { throw XCTSkip("no B7B7 firmware") }
        let m = CalculatorMachine(); try m.loadFirmware(b7); try m.boot(restoring: nil)
        XCTAssertEqual(m.calc.knownFirmware?.layout, .unsupported)
        XCTAssertEqual(m.calc.firmwareMemory16Layout, .unsupported)
        XCTAssertTrue(m.capabilities.contains(.memory), "its own raw images (saved state) still work; host loading is refused by the app")
        XCTAssertFalse(m.capabilities.contains(.inspect))
        XCTAssertTrue(m.capabilities.contains(.keysDisplay))
        XCTAssertNil(m.calc.inspect()?.pool16)
        m.calc.setMemory16Layout(.layout206)                    // a choice cannot make a retired pool readable
        XCTAssertEqual(m.calc.memory16Layout, .unsupported)
        var wide = Data(count: VoyagerCalculator.memorySize); wide[0x168] = 1
        XCTAssertEqual(CalculatorMachine.layoutCheck(wide, firmware: b7, variant: 160)?.verdict, .unsupported)
        XCTAssertFalse(m.calc.knownFirmware?.notes.contains("176") ?? true)
        XCTAssertFalse(m.calc.knownFirmware?.notes.contains("616") ?? true)
    }
    func testOnlyTwoLayoutsAreOffered() {
        XCTAssertEqual(VoyagerCalculator.Memory16Layout.supported, [.standard, .layout206])
        for l in VoyagerCalculator.Memory16Layout.allCases {
            XCTAssertFalse(l.title.contains("176")); XCTAssertFalse(l.title.contains("616"))
        }
        XCTAssertEqual(VoyagerCalculator.Memory16Layout.standard.slots, 29)
        XCTAssertEqual(VoyagerCalculator.Memory16Layout.layout206.slots, 206)
        XCTAssertEqual(VoyagerCalculator.Memory16Layout.layout206.floor, 0x2F)
        XCTAssertEqual(VoyagerCalculator.Memory16Layout.standard.floor, 0xE0)
        for c in VoyagerCalculator.knownFirmwareCatalogue {
            XCTAssertFalse(c.notes.contains("176") || c.notes.contains("616"), c.code)
        }
    }
    func testFortyEightMHzIsUnthrottledInTheApp() {
        let c = VoyagerCalculator()
        XCTAssertEqual(c.unthrottled48MHzMicroseconds, 7000)
    }
}


final class Layout206Tests: XCTestCase {
    private func firmware(_ name: String) throws -> Data {
        if name == eaea, let d = Fixtures.find(eaeaNames) { return d }
        return try XCTUnwrap(Fixtures.find([name]), "User-owned firmware missing: " + name)
    }
    private func machine(_ name: String) throws -> CalculatorMachine {
        let m = CalculatorMachine(); try m.loadFirmware(firmware(name)); try m.boot(restoring: nil)
        if m.variant != 160 { try m.switchModel(to: 160) }
        return m
    }
    private let eaea = "HP16c-enhanced-152-pool206-EAEA-TEST.bin"
    private func type(_ m: CalculatorMachine, _ s: String) throws {
        for word in s.split(separator: " ").map(String.init) {
            if let k = VoyagerCalculator.keyCode(model: 16, name: word) { try m.tap(k) }
            else { for c in word { try m.tap(XCTUnwrap(VoyagerCalculator.keyCode(model: 16, name: String(c)))) } }
        }
    }
    func testEAEAIsDetectedAndAllWordSizesUse206Slots() throws {
        let m = try machine(eaea)
        XCTAssertEqual(m.calc.memory16Layout, .layout206)
        for ws in [1, 4, 8, 12, 16, 32, 56, 64] {
            try type(m, "HEX 0 f STO DEC \(ws) f STO")
            let s = try XCTUnwrap(m.calc.inspect())
            XCTAssertEqual(s.wordSize, ws)
            XCTAssertEqual(s.registerCount, 206 * 14 / ((ws + 3) / 4))
            XCTAssertEqual(s.registers.count, s.registerCount)
            XCTAssertEqual(s.pool16?.slots, 206)
            XCTAssertEqual(s.pool16?.floor, 0x2F)
            XCTAssertEqual(s.pool16?.remap, 0x0F)
        }
        try type(m, "DEC 16 f STO 720 STO SST 12345 STO R/S")
        let s = try XCTUnwrap(m.calc.inspect())
        XCTAssertEqual(s.registerCount, 721)
        XCTAssertEqual(s.registers.last?.name, "R720")
        XCTAssertEqual(s.registers.last?.decimal, "12345")
    }
    func testFactoryLayoutAndStockProgramAreStillReadable() throws {
        guard let fw = Fixtures.find(["_baseline_hp16c-firmware.bin", "hp16c-firmware.bin"]) else { throw XCTSkip("No factory 16C fixture") }
        let m = CalculatorMachine(); try m.loadFirmware(fw); try m.boot(restoring: nil)
        XCTAssertEqual(m.calc.memory16Layout, .standard)
        try type(m, "DEC 16 f STO g R/S f R↓ g GTO A 1 2 + g GSB g R/S")
        let before = try XCTUnwrap(m.calc.inspect())
        XCTAssertEqual(before.pool16?.floor, 0xE0)
        XCTAssertEqual(before.pool16?.dataBytes, 203)
        let mem = try m.memory()
        let n = CalculatorMachine(); try n.loadFirmware(fw); try n.boot(restoring: nil); try n.putMemory(mem)
        XCTAssertEqual(n.calc.inspect()?.program, before.program)
        XCTAssertTrue(CalculatorMachine.checkMemory(mem, firmware: fw, variant: 160).fits)
    }
    func testEAEA15ModeSwitchRestoresFull16Pool() throws {
        let m = try machine(eaea)
        try type(m, "DEC 16 f STO 720 STO SST 12345 STO R/S")
        try m.switchModel(to: 152)
        XCTAssertEqual(m.calc.memory16Layout, .automatic)
        XCTAssertEqual(m.calc.inspect()?.pool?.variant, 152)
        XCTAssertNil(m.calc.inspect()?.pool16)
        try m.switchModel(to: 160)
        XCTAssertEqual(m.calc.memory16Layout, .layout206)
        XCTAssertEqual(m.calc.inspect()?.registers.last?.decimal, "12345")
    }
    func test206LayoutSurvivesFirmwareChecksumChanges() throws {
        var fw = try firmware(eaea)
        // Alter one spare trailer byte in an in-memory test copy, not code or ROM.
        // Layout recognition must not key only on ChE--EAEAh.
        fw[0x1BFFF] ^= 1
        let m = CalculatorMachine(); try m.loadFirmware(fw); try m.boot(restoring: nil)
        XCTAssertEqual(m.calc.firmwareMemory16Layout, .layout206)
        XCTAssertEqual(m.calc.inspect()?.pool16?.slots, 206)
    }
    private func stockProgram() throws -> (Data, CalculatorMachine) {
        guard let fw = Fixtures.find(stockNames) else { throw XCTSkip("No factory 16C fixture") }
        let m = CalculatorMachine(); try m.loadFirmware(fw); try m.boot(restoring: nil)
        try type(m, "DEC 16 f STO g R/S f R↓ g GTO A 1 2 + g GSB g R/S 7 STO 3 g R/S")
        return (try m.memory(), m)
    }
    func testStockAnd206ConvertBothWaysWithProgramAndRegisters() throws {
        let (stock, sm) = try stockProgram()
        let before = try XCTUnwrap(sm.calc.inspect())
        let wide = try XCTUnwrap(VoyagerCalculator.convertPoolMemory(stock, from: .standard, to: .layout206))
        XCTAssertEqual(VoyagerCalculator.convertPoolMemory(wide, from: .layout206, to: .standard), stock)
        XCTAssertEqual(wide.prefix(0x168), stock.prefix(0x168))
        XCTAssertEqual(wide.suffix(from: 0x7D8), stock.suffix(from: 0x7D8))
        let e = try machine(eaea); try e.putMemory(wide)
        let after = try XCTUnwrap(e.calc.inspect())
        XCTAssertEqual(after.program, before.program)
        XCTAssertEqual(after.registers.first { $0.name == "R3" }?.decimal, "7")
        XCTAssertTrue(CalculatorMachine.checkMemory(wide, firmware: try firmware(eaea), variant: 160).fits)
        let p = try VoyagerCalculator.prepareMemory16(wide, target: .standard)
        XCTAssertTrue(p.converted); XCTAssertEqual(p.data, stock)
    }
    func testLossyOrActiveConversionsAreRefused() throws {
        let (stock, _) = try stockProgram()
        var wide = try XCTUnwrap(VoyagerCalculator.convertPoolMemory(stock, from: .standard, to: .layout206))
        wide[0x168 + 100 * 7] = 1                                 // slot 100 cannot fit the 29-slot stock pool
        XCTAssertNil(VoyagerCalculator.convertPoolMemory(wide, from: .layout206, to: .standard))
        XCTAssertThrowsError(try VoyagerCalculator.prepareMemory16(wide, target: .standard))
        var busy = stock; busy[0x4E] |= 0x80
        XCTAssertNil(VoyagerCalculator.convertPoolMemory(busy, from: .standard, to: .layout206))
        XCTAssertNil(VoyagerCalculator.convertPoolMemory(Data(count: 2048), from: .standard, to: .layout206))
        XCTAssertNil(VoyagerCalculator.convertPoolMemory(stock, from: .unsupported, to: .layout206))
    }
    func testMillerRabin206FixtureRunsOnEAEA() throws {
        let m = try machine(eaea); try m.putMemory(Fixtures.millerRabin)
        let s = try XCTUnwrap(m.calc.inspect())
        XCTAssertEqual(s.pool16?.slots, 206)
        XCTAssertGreaterThan(s.lines, 0)
        let c = ProgramDocumentContent(doc: ProgramDocument(), info: ProgramDocumentInfo(modelName: "HP-16C", firmware: eaea, model: 16), lines: s.program, pool16: s.pool16)
        XCTAssertTrue(c.memoryRows.map { $0.1 }.joined().contains("206"))
        XCTAssertTrue(c.memoryRows.map { $0.1 }.joined().contains("2F–FC"))
        XCTAssertTrue(ProgramDocumentPDF.render(c, paper: .a4).starts(with: Data("%PDF".utf8)))
    }
}


final class FirmwareCatalogueTests: XCTestCase {
    func testSingleCatalogueHasConfirmedModesLayoutsAndSwitchMetadata() throws {
        let rows = VoyagerCalculator.knownFirmwareCatalogue
        XCTAssertEqual(rows.count, 20)
        XCTAssertEqual(Set(rows.map(\.code)).count, rows.count)
        let byCode = Dictionary(uniqueKeysWithValues: rows.map { ($0.code, $0) })
        for code in ["0E0E", "BABA", "B3B3", "B4B4", "B5B5", "B7B7", "C8C8", "E3E3", "E5E5", "E6E6", "E8E8", "E9E9", "EAEA", "C9C9", "ECEC", "F2F2", "F3F3", "F4F4", "CBCB", "CCCC"] {
            let r = try XCTUnwrap(byCode[code])
            XCTAssertFalse(r.displayName.isEmpty); XCTAssertFalse(r.notes.isEmpty); XCTAssertFalse(r.sources.isEmpty)
            XCTAssertFalse(r.switchMethod.isEmpty)
            if r.variants.count > 1 {
                XCTAssertEqual(r.switchMenu, 4)
                XCTAssertEqual(Set(r.switchKeys.keys), Set(r.variants))
            } else { XCTAssertEqual(r.switchMenu, 0); XCTAssertTrue(r.switchKeys.isEmpty) }
        }
        XCTAssertEqual(byCode["0E0E"]?.layout, .standard)
        for code in ["B3B3", "B4B4", "B5B5", "B7B7", "E3E3", "E8E8", "E9E9"] { XCTAssertEqual(byCode[code]?.layout, .unsupported, code) }
        XCTAssertEqual(byCode["C8C8"]?.variants, [150, 152, 160])
        XCTAssertEqual(byCode["C8C8"]?.layout, .standard)
        XCTAssertEqual(byCode["E6E6"]?.layout, .standard)
        for code in ["EAEA", "C9C9", "ECEC", "F2F2", "F3F3", "F4F4"] { XCTAssertEqual(byCode[code]?.layout, .layout206, code) }
        XCTAssertEqual(byCode["E9E9"]?.key(for: 160), 1)
        XCTAssertEqual(byCode["EAEA"]?.key(for: 152), 3)
        XCTAssertEqual(byCode["E8E8"]?.key(for: 160), 5)
        XCTAssertEqual(Set(rows.filter(\.perModeSlots).map(\.code)), ["E9E9", "EAEA", "C9C9", "ECEC", "F2F2", "F3F3", "F4F4", "CBCB", "CCCC"])
        XCTAssertEqual(byCode["CCCC"]?.variants, [151, 152, 153])
        XCTAssertEqual(byCode["CCCC"]?.key(for: 151), 1)
        XCTAssertEqual(byCode["CCCC"]?.key(for: 152), 3)
        XCTAssertEqual(byCode["CCCC"]?.key(for: 153), 5)
        XCTAssertEqual(byCode["CBCB"]?.variants, [151, 152, 153])
        XCTAssertEqual(byCode["C9C9"]?.variants, [150, 152, 160])
    }

    func testRealUserFirmwareMatchesCatalogueAndInspectorIdentity() throws {
        let cases: [([String], String)] = [
            (stockNames, "0E0E"),
            (["hp15c-3rom-mute120-fsm5-rel80-opt5cycle-debounce-menu-stopwatch-48fix-keys-batt-trim4-show-C8C8.bin"], "C8C8"),
            (["HP12c-multi-152-std16-E6E6.bin"], "E6E6"),
            (eaeaNames, "EAEA")]
        var ran = 0
        for (names, code) in cases {
            guard let fw = Fixtures.find(names) else { continue }
            ran += 1
            let m = CalculatorMachine(); try m.loadFirmware(fw); try m.boot(restoring: nil)
            let r = try XCTUnwrap(m.calc.knownFirmware, names[0])
            XCTAssertEqual(r.code, code, names[0])
            XCTAssertEqual(m.images, r.variants)
            XCTAssertEqual(m.keepsMemoryOnModelSwitch, r.perModeSlots)
            XCTAssertEqual(m.calc.firmwareMemory16Layout, r.layout)
            let snap = try XCTUnwrap(m.calc.inspect())
            XCTAssertTrue(snap.firmwareName.contains(r.displayName))
            XCTAssertTrue(snap.firmwareName.contains(code))
            XCTAssertTrue(snap.firmwareDetails.contains(r.switchMethod))
        }
        if ran == 0 { throw XCTSkip("no firmware") }
    }

    private func stamped(_ input: Data, ce: UInt8) -> Data {
        var d = input
        let current = UInt8(truncatingIfNeeded: d.reduce(0) { $0 + Int($1) } - Int(d[0x1BFEF]))
        d[0x1BFFF] = d[0x1BFFF] &+ (ce &- current)
        return d
    }
    func testUnknownVersionIsDetectedAndUserChoiceWins() throws {
        let input = try XCTUnwrap(Fixtures.find(eaeaNames))
        let m = CalculatorMachine(); try m.loadFirmware(stamped(input, ce: 1)); try m.boot(restoring: nil)
        XCTAssertEqual(m.calc.firmwareChecksum, "0101")
        // 0.7.9: an unseen build of a 206-slot family is recognised from its image (ROMs + 206 floor), not by its checksum
        let k = try XCTUnwrap(m.calc.knownFirmware)
        XCTAssertTrue(k.displayName.contains("0101"), k.displayName)
        XCTAssertTrue(k.perModeSlots)
        XCTAssertEqual(m.calc.firmwareMemory16Layout, .layout206)
        XCTAssertFalse(m.calc.firmwareIdentification.contains("Unknown"), m.calc.firmwareIdentification)
        XCTAssertTrue(m.keepsMemoryOnModelSwitch)
        m.calc.setMemory16Layout(.standard)
        XCTAssertEqual(m.calc.memory16Layout, .standard)
        XCTAssertEqual(m.calc.firmwareMemory16Layout, .layout206, "the choice does not patch the firmware")
    }
    func testUnknownExtendedROMWithoutA206FloorIsUndeterminedUntilChosen() throws {
        guard let e9 = Fixtures.enhancedE9E9 else { throw XCTSkip("no E9E9 firmware") }
        let c = VoyagerCalculator(); try c.loadFirmware(stamped(e9, ce: 0x01))
        XCTAssertNil(c.knownFirmware)
        XCTAssertEqual(c.firmwareMemory16Layout, .undetermined, "never guessed")
        c.setMemory16Layout(.layout206)
        XCTAssertEqual(c.memory16Layout, .layout206)
        c.setMemory16Layout(.automatic)
        XCTAssertEqual(c.memory16Layout, .undetermined)
        let m = CalculatorMachine(); try m.loadFirmware(stamped(e9, ce: 0x01)); try m.boot(restoring: nil)
        if m.variant != 160 { try m.switchModel(to: 160) }
        XCTAssertEqual(m.variant, 160)
        XCTAssertEqual(m.calc.memory16Layout, .undetermined)
        XCTAssertNil(m.calc.inspect()?.pool16, "no pool is shown until the user chooses")
    }
    func testChecksumCollisionWithWrongModelsIsNotKnown() throws {
        let input = try XCTUnwrap(Fixtures.find(["HP16c-enhanced-152-pool206-EAEA-TEST.bin"]))
        let c = VoyagerCalculator(); try c.loadFirmware(stamped(input, ce: 0xB7))
        XCTAssertEqual(c.firmwareChecksum, "B7B7")
        // 0.7.9: not the catalogue's B7B7 row (single-ROM, unsupported pool): the profile comes from this image (two modes, 206)
        let k = try XCTUnwrap(c.knownFirmware)
        XCTAssertEqual(k.variants, [152, 160])
        XCTAssertEqual(k.layout, .layout206, "B7B7 is single-ROM, not this two-mode image")
        XCTAssertEqual(c.firmwareMemory16Layout, .layout206)
    }
    func testKnownTableTakesPrecedenceOverROMHeuristic() throws {
        var fw = try XCTUnwrap(Fixtures.find(["HP16c-enhanced-152-pool206-EAEA-TEST.bin"]))
        // Unit-test copy only: preserve CE and model set, perturb heuristic floor literals.
        // Do not boot, export or flash this deliberately inconsistent in-memory image.
        for address in [0x10D9, 0x1A1E, 0x1A47] { fw[0x9824 + address * 2] = 0x4D }
        let c = VoyagerCalculator(); try c.loadFirmware(stamped(fw, ce: 0xEA))
        XCTAssertEqual(c.knownFirmware?.code, "EAEA")
        XCTAssertEqual(c.firmwareMemory16Layout, .layout206)
    }
}


final class AutomaticMemoryLayoutTests: XCTestCase {
    private let out = URL(fileURLWithPath: ProcessInfo.processInfo.environment["VC_TEST_OUT"] ?? "/Users/josegonzalezdivasson/Developer/VoyagerCalc-release/0.7.7/test-adhoc")
    private let eaea = "HP16c-enhanced-152-pool206-EAEA-TEST.bin"
    private func fw(_ name: String) throws -> Data {
        if name == eaea, let d = Fixtures.find(eaeaNames) { return d }
        guard let d = Fixtures.find([name]) else { throw XCTSkip("User-owned firmware absent: " + name) }
        return d
    }
    private func machine(_ name: String, _ variant: Int = 160) throws -> CalculatorMachine {
        let m = CalculatorMachine(); try m.loadFirmware(fw(name)); try m.boot(restoring: nil)
        if m.variant != variant { try m.switchModel(to: variant) }
        return m
    }
    func testEmptyAndZeroOpcodeProgramUseCurrentLayoutSilently() throws {
        let m = try machine(eaea)
        var d = try m.memory()
        for target: VoyagerCalculator.Memory16Layout in [.standard, .layout206] {
            let p = try VoyagerCalculator.prepareMemory16(d, target: target)
            XCTAssertTrue(p.ambiguous); XCTAssertFalse(p.converted); XCTAssertEqual(p.data, d)
        }
        // 00 is a LEGAL LBL 0 instruction, not absence of an opcode.
        d[0x7E0] = 0xFC; d[0x7E1] = 1
        for target: VoyagerCalculator.Memory16Layout in [.layout206] {
            let p = try VoyagerCalculator.prepareMemory16(d, target: target)
            XCTAssertTrue(p.ambiguous); XCTAssertEqual(p.data, d)
        }
        // Stock and sparse206 have the same physical program head; a valid
        // nonzero opcode must not falsely make those interpretations unique.
        d[0x7D0] = 0x0B
        let a = VoyagerCalculator.analyzeMemory16(d)
        XCTAssertTrue(a.programHeads.contains(.standard)); XCTAssertTrue(a.programHeads.contains(.layout206))
        XCTAssertTrue(try VoyagerCalculator.prepareMemory16(d, target: .layout206).ambiguous)
    }
    private func saveFingerprint(_ d: Data, _ name: String) throws {
        let dir = out.appendingPathComponent("chip-rule-dumps")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try d.write(to: dir.appendingPathComponent(name + ".16c"))
    }
    func testChipWindowOffsetsExcludeFDThroughFF() throws {
        var d = try machine(eaea).memory()
        d[0x7D8] = 0xAB; d[0x7E1] = 0xA0 // I and I-high; low12 program pointer remains0.
        XCTAssertTrue(VoyagerCalculator.analyzeMemory16(d).upperWindowEmpty)
        for pos in [0x6E8, 0x6EF, 0x6F0, 0x76F, 0x770, 0x7D7] {
            var changed = d; changed[pos] = 1
            let a = VoyagerCalculator.analyzeMemory16(changed)
            XCTAssertFalse(a.upperWindowEmpty, String(format: "%04x", pos))
            XCTAssertEqual(a.gapEmpty, pos >= 0x6F0)
            XCTAssertEqual(a.stockPoolEmpty, pos < 0x6F0)
        }
        let retired = try VoyagerCalculator.prepareMemory16(d, target: .layout206, knownSource: .unsupported)
        XCTAssertFalse(retired.converted); XCTAssertEqual(retired.data, d)
    }
    private func enterTinyProgram(_ m: CalculatorMachine) throws {
        try m.powerOn()
        for word in ["g", "R/S", "g", "GTO", "A", "1", "g", "GSB", "g", "R/S"] {
            try m.tap(XCTUnwrap(VoyagerCalculator.keyCode(model: 16, name: word)))
        }
        XCTAssertEqual(m.calc.inspect()?.lines, 3, "Fresh fixture must contain LBL A, digit 1, RTN")
    }
    func testFreshEmulatorFilesAndDataMutationsProveMagicIsNotContentChecksum() throws {
        let cases: [(String, Int)] = [
            ("_baseline_hp16c-firmware.bin", 160),
            (eaea, 160),
            ("HP12c-multi-152-std16-E6E6.bin", 160),
            ("hp15c-3rom-mute120-fsm5-rel80-opt5cycle-debounce-menu-stopwatch-48fix-keys-batt-trim4-show-C8C8.bin", 150),
            ("hp15c-3rom-mute120-fsm5-rel80-opt5cycle-debounce-menu-stopwatch-48fix-keys-batt-trim4-show-C8C8.bin", 152),
            (eaea, 152)]
        let dir = out.appendingPathComponent("fresh-emulator-dumps")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var rows: [[String: Any]] = []
        for (name, variant) in cases {
            let m = try machine(name, variant)
            let code = try XCTUnwrap(m.calc.firmwareChecksum)
            var d = try m.memory()
            XCTAssertEqual(d.count, 2048)
            let file = dir.appendingPathComponent("\(code)-\(variant)-empty." + (variant == 160 ? "16c" : "15c"))
            try d.write(to: file)
            rows.append(["path": file.path, "variant": variant, "state": "empty", "magic": d[0x7F0..<0x7F8].map { String(format: "%02x", $0) }.joined()])
            if variant == 160 {
                let a = VoyagerCalculator.analyzeMemory16(d)
                XCTAssertTrue(a.magicValid); XCTAssertTrue(a.pointersValid)
                XCTAssertTrue(Set(a.candidates).isSubset(of: [.standard, .layout206]))
                XCTAssertTrue(a.candidates.contains(m.calc.firmwareMemory16Layout))
                try enterTinyProgram(m)
                d = try m.memory()
                let programFile = dir.appendingPathComponent("\(code)-160-program.16c")
                try d.write(to: programFile)
                rows.append(["path": programFile.path, "variant": variant, "state": "program", "magic": d[0x7F0..<0x7F8].map { String(format: "%02x", $0) }.joined()])
                let magic = d[0x7F0..<0x7F8]
                var storageChange = d
                let base = m.calc.firmwareMemory16Layout == .standard ? 0x6F0 : 0x168
                storageChange[base] ^= 0x55
                XCTAssertTrue(CalculatorMachine.checkMemory(storageChange, firmware: try fw(name), variant: variant).fits, name + " accepts a data-byte mutation without checksum update")
                var programChange = d
                let top = 0x7D0
                programChange[top] ^= 1
                XCTAssertTrue(CalculatorMachine.checkMemory(programChange, firmware: try fw(name), variant: variant).fits, name + " accepts a program-byte mutation without checksum update")
                XCTAssertEqual(programChange[0x7F0..<0x7F8], magic)
                var broken = d; broken[0x7F0] ^= 1
                XCTAssertFalse(VoyagerCalculator.analyzeMemory16(broken).magicValid)
            }
        }
        let reference = try fw("_baseline_hp16c-firmware.bin")[0x4894..<0x48FC]
        for name in [eaea] {
            XCTAssertEqual(try fw(name)[0x4894..<0x48FC], reference)
        }
        try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys]).write(to: out.appendingPathComponent("fresh-emulator-files.json"))
    }
    func testEveryRealFileAndEveryTargetAndWritePerFileResults() throws {
        let url = out.appendingPathComponent("all-memory-corpus.json")
        guard let json = try? Data(contentsOf: url) else { throw XCTSkip("External user corpus not present") }
        let files = try XCTUnwrap(JSONSerialization.jsonObject(with: json) as? [[String: String]])
        var rows: [[String: Any]] = []
        var converted = 0, refused = 0
        for f in files {
            let path = try XCTUnwrap(f["path"]), host = f["host"] ?? "unknown"
            let d = try XCTUnwrap(Data(base64Encoded: try XCTUnwrap(f["data"])))
            let hash = SHA256Hex.of(d), a = VoyagerCalculator.analyzeMemory16(d)
            for target: VoyagerCalculator.Memory16Layout in [.standard, .layout206] {
                var r: [String: Any] = ["path": path, "host": host, "sha256": hash, "size": d.count,
                    "expected": f["expected"] ?? "unlabelled", "diagnostic": f["diagnostic"] ?? "unspecified",
                    "target": target.rawValue, "magicValid": a.magicValid, "pointersValid": a.pointersValid,
                    "lines": a.lines, "candidates": a.candidates.map(\.rawValue), "programHeads": a.programHeads.map(\.rawValue),
                    "upperWindowEmpty": a.upperWindowEmpty, "gapEmpty": a.gapEmpty, "stockPoolEmpty": a.stockPoolEmpty,
                    "primaryCandidates": a.primaryCandidates.map(\.rawValue)]
                do {
                    let p = try VoyagerCalculator.prepareMemory16(d, target: target)
                    r["source"] = p.source.rawValue; r["converted"] = p.converted; r["ambiguous"] = p.ambiguous; r["note"] = p.note
                    if p.converted {
                        converted += 1
                        XCTAssertEqual(p.data.count, d.count, path)
                        XCTAssertEqual(p.data.prefix(0x168), d.prefix(0x168), path)
                        XCTAssertEqual(p.data.suffix(from: 0x7D8), d.suffix(from: 0x7D8), path)
                        let roundTrip = VoyagerCalculator.convertPoolMemory(p.data, from: target, to: p.source)
                        XCTAssertEqual(roundTrip, d, "Lossless reverse conversion: " + path)
                        r["roundTripExact"] = roundTrip == d
                    } else { XCTAssertEqual(p.data, d, path) }
                } catch {
                    refused += 1; r["refused"] = true; r["note"] = String(describing: error)
                }
                XCTAssertEqual(SHA256Hex.of(d), hash)
                rows.append(r)
            }
        }
        XCTAssertGreaterThan(files.count, 400); XCTAssertGreaterThan(converted, 0)
        try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys]).write(to: out.appendingPathComponent("automatic-layout-per-file-results.json"))
        print("Layout corpus: \(files.count) files × 2 targets; \(converted) conversions, \(refused) safe refusals; exact round trips verified")
    }
}
