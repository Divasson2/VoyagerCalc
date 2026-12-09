// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
//
// 0.7.9: the app's own paths on the newest multi firmware (F3F3, F4F4, C9C9, ECEC), recognised without warning, and the
// 12/15/16 badge click (AppModel.cycleModel): next model at once, no dialog, each model keeps its own memory.
// Firmware from the user's own folders (skipped when absent); nothing of HP's in here.
#if os(macOS)
import XCTest

@MainActor
final class Release079Tests: XCTestCase {
    private func wait(_ what: String, timeout: TimeInterval = 90, _ cond: () -> Bool) throws {
        let end = Date().addingTimeInterval(timeout)
        while !cond() {
            if Date() > end { XCTFail("timed out: " + what); return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
    }

    func testNextImageCyclesInFirmwareOrder() {
        XCTAssertEqual(AppModel.nextImage(after: 120, in: [120, 152, 160]), 152)
        XCTAssertEqual(AppModel.nextImage(after: 152, in: [120, 152, 160]), 160)
        XCTAssertEqual(AppModel.nextImage(after: 160, in: [120, 152, 160]), 120)
        XCTAssertEqual(AppModel.nextImage(after: 160, in: [152, 160]), 152)
        XCTAssertNil(AppModel.nextImage(after: 160, in: [160]))
    }

    private let files: [(code: String, names: [String], variants: [Int])] = [
        ("F4F4", ["HP12c-Multi-pool206-VMS1-F4F4.bin", "HP12c-Multi-pool206-CLxToggle-F4F4-TEST.bin"], [120, 152, 160]),
        ("F3F3", ["HP12c-Multi-pool206-VMS1-F3F3.bin"], [120, 152, 160]),
        ("C9C9", ["HP15c-3ROM-pool206-VMS1-C9C9.bin"], [150, 152, 160]),
        ("ECEC", ["HP12c-Multi-pool206-VMS1-ECEC-TEST.bin"], [120, 152, 160]),
    ]

    func testNewestFirmwareIsRecognisedAndBadgeClickCyclesWithItsOwnMemory() throws {
        var ran = 0
        for f in files {
            guard let fw = Fixtures.find(f.names) else { continue }
            ran += 1
            let m = CalculatorMachine()
            try m.loadFirmware(fw); _ = try m.boot(restoring: nil)
            let app = AppModel()
            app.persistState = false
            app.attach(m, firmwareName: f.names[0])
            defer { app.stopEngine() }
            try wait("\(f.code) snapshot") { app.runningVariant == f.variants[0] }
            XCTAssertFalse(app.firmwareDisplayName.contains("Unknown"), app.firmwareDisplayName)
            XCTAssertTrue(app.firmwareDisplayName.contains(f.code), app.firmwareDisplayName)
            XCTAssertTrue(app.keepsModeMemory, f.code)
            XCTAssertEqual(app.images, f.variants, f.code)
            XCTAssertEqual(app.memory16Target, .layout206)
            // a number in each model, then round the cycle again: every model still has its own
            for (i, v) in f.variants.enumerated() {
                XCTAssertEqual(app.runningVariant, v, "\(f.code) step \(i)")
                app.press(26); app.release(26); app.press(26 + i + 1); app.release(26 + i + 1)   // "1" then 1+n
                app.press(33); app.release(33); app.press(26); app.release(26)                    // STO 1
                app.cycleModel()
                XCTAssertNil(app.pendingAction, "a badge click must not ask anything")
                let next = f.variants[(i + 1) % f.variants.count]
                try wait("\(f.code) → \(next)") { app.runningVariant == next && !app.isSwitchingModel }
            }
            XCTAssertNil(app.errorMessage)
        }
        if ran == 0 { throw XCTSkip("no F4F4/F3F3/C9C9/ECEC firmware in the user's folders") }
    }
}
#endif
