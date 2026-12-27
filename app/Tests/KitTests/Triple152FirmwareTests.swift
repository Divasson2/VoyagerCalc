// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
//
// HP-15C CE triple 15.2 firmware (CCCC; CBCB when the file is present). The three images
// are 15.1 / 15.2 / 15.3, each running the 15.2 program with its own memory. C9C9 stays
// 15 / 15.2 / 16. Firmware is never bundled.

import Foundation
import XCTest
#if canImport(VoyagerKit)
@testable import VoyagerKit
#endif

final class Triple152FirmwareTests: XCTestCase {
    func testCatalogueNamesTriple152ImagesAndLeavesC9C9Alone() throws {
        let rows = Dictionary(uniqueKeysWithValues: VoyagerCalculator.knownFirmwareCatalogue.map { ($0.code, $0) })
        let cccc = try XCTUnwrap(rows["CCCC"])
        XCTAssertEqual(cccc.variants, [151, 152, 153])
        XCTAssertEqual(cccc.modeNames, "15.1 / 15.2 / 15.3")
        XCTAssertEqual(cccc.key(for: 151), 1)
        XCTAssertEqual(cccc.key(for: 152), 3)
        XCTAssertEqual(cccc.key(for: 153), 5)
        XCTAssertTrue(cccc.perModeSlots)
        XCTAssertEqual(rows["CBCB"]?.variants, [151, 152, 153])
        XCTAssertEqual(rows["C9C9"]?.variants, [150, 152, 160])
        XCTAssertEqual(rows["C9C9"]?.modeNames, "15C / 15C (15.2) / 16C")
        XCTAssertEqual(CalculatorMachine.imageName(152, among: [151, 152, 153]), "15.2")
        XCTAssertEqual(CalculatorMachine.imageName(152, among: [150, 152, 160]), "15C (15.2)")
    }

    func testCCCCLoadsSwitchesAndKeepsEachImageMemory() throws {
        guard let fw = Fixtures.find(["HP15c-triple-15.2-VMS1-CCCC.bin"]) else {
            throw XCTSkip("no CCCC firmware")
        }
        let m = CalculatorMachine()
        try m.loadFirmware(fw)
        try m.boot(restoring: nil)
        XCTAssertEqual(m.calc.knownFirmware?.code, "CCCC")
        XCTAssertFalse(m.calc.firmwareIdentification.contains("Unknown"), m.calc.firmwareIdentification)
        XCTAssertEqual(m.images, [151, 152, 153])
        XCTAssertEqual(m.variant, 151)
        XCTAssertTrue(m.keepsMemoryOnModelSwitch)
        XCTAssertEqual(m.model, 15)

        try type(m, "1 1 STO 1")
        try m.switchModel(to: 152)
        XCTAssertEqual(m.variant, 152)
        try type(m, "2 2 STO 1")
        try m.switchModel(to: 153)
        XCTAssertEqual(m.variant, 153)
        try type(m, "3 3 STO 1")
        try m.switchModel(to: 151)
        XCTAssertEqual(m.variant, 151)
        try type(m, "RCL 1")
        XCTAssertTrue(m.displayText.contains("11"), m.displayText)
        try m.tap(CalculatorMachine.keyBSP)
        try m.switchModel(to: 152)
        try type(m, "RCL 1")
        XCTAssertTrue(m.displayText.contains("22"), m.displayText)
        XCTAssertEqual(m.calc.inspect()?.pool?.variant, 152)
    }

    private func type(_ m: CalculatorMachine, _ keys: String) throws {
        for k in keys.split(separator: " ") {
            try m.tap(VoyagerCalculator.keyCode(model: m.model, name: String(k))!)
        }
    }
}
