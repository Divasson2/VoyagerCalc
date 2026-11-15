// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
//
// 0.7.7: the app's own Open path (AppModel.offerMemory) on C9C9 / ECEC / EAEA; only stock and 206-slot 16C
// memory (no 176-slot layout): retired builds refuse host memory, an unknown extended ROM asks for the layout,
// and the choice in Model ▸ 16C inspector layout is the import target. Firmware and test files from the
// user's folders (skipped when absent); nothing of HP's in here.
#if os(macOS)
import XCTest

@MainActor
final class Release077Tests: XCTestCase {
    private func wait(_ what: String, timeout: TimeInterval = 60, _ cond: () -> Bool) throws {
        let end = Date().addingTimeInterval(timeout)
        while !cond() {
            if Date() > end { XCTFail("timed out: " + what); return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
    }
    private func app(_ fw: Data, name: String) throws -> AppModel {
        let m = CalculatorMachine()
        try m.loadFirmware(fw); _ = try m.boot(restoring: nil)
        if m.variant != 160 { try m.switchModel(to: 160) }       // the Model menu path is covered in Pool206FirmwareTests
        let app = AppModel()
        app.persistState = false
        app.attach(m, firmwareName: name)
        try wait("16C snapshot") { app.runningVariant == 160 }
        return app
    }
    private func loadData(_ a: PendingAction?) -> Data? {
        if case .loadMemory(let d, _)? = a { return d }
        return nil
    }

    func testOpenPathLoadsPool206FilesUnchanged() throws {
        guard Pool206Fixtures.hwtest != nil else { throw XCTSkip("no hwtest-pool206 folder") }
        var ran = 0
        for f in Pool206Fixtures.all {
            guard let fw = Pool206Fixtures.firmware(f) else { continue }
            ran += 1
            let app = try app(fw, name: f.file)
            defer { app.stopEngine() }
            XCTAssertTrue(app.firmwareDisplayName.contains(f.code), app.firmwareDisplayName)
            XCTAssertFalse(app.firmwareDisplayName.contains("Unknown"), app.firmwareDisplayName)
            XCTAssertEqual(app.memory16Target, .layout206)
            XCTAssertTrue(app.keepsModeMemory)
            for url in Pool206Fixtures.files(f.code, ["16c"]) {
                let data = try Data(contentsOf: url)
                app.pendingAction = nil; app.errorMessage = nil
                app.offerMemory(data, source: url.lastPathComponent)
                try wait(url.lastPathComponent) { app.pendingAction != nil || app.errorMessage != nil }
                XCTAssertNil(app.errorMessage, "\(f.code)/\(url.lastPathComponent)")
                XCTAssertEqual(loadData(app.pendingAction), data, "\(f.code)/\(url.lastPathComponent) loads unchanged")
                XCTAssertTrue(app.memoryImportStatus?.contains("206") ?? false, app.memoryImportStatus ?? "")
            }
        }
        if ran == 0 { throw XCTSkip("no pool206 firmware found") }
    }

    private func stamped(_ input: Data, ce: UInt8) -> Data {
        var d = input
        let current = UInt8(truncatingIfNeeded: d.reduce(0) { $0 + Int($1) } - Int(d[0x1BFEF]))
        d[0x1BFFF] = d[0x1BFFF] &+ (ce &- current)
        return d
    }
    private func mixed350() throws -> Data {
        guard let url = Pool206Fixtures.files("C9C9", ["16c"]).first(where: { $0.lastPathComponent == "16c-mixed350-ws64.16c" }) else { throw XCTSkip("no hwtest file") }
        return try Data(contentsOf: url)
    }

    /// 0.7.7 (José, 13 Nov): only stock and 206 slots. A retired intermediate build is never read as another
    /// layout: its host memory loading is refused, and no menu choice changes that.
    func testRetiredBuildRefusesHostMemoryEvenWithAChoice() throws {
        guard let fw = Fixtures.retired16 else { throw XCTSkip("no B7B7 firmware") }
        let data = try mixed350()
        let app = try app(fw, name: "b7b7.bin")
        defer { app.stopEngine() }
        XCTAssertEqual(app.memory16Target, .unsupported)
        app.offerMemory(data, source: "mixed350.16c")
        XCTAssertTrue(app.errorMessage?.contains("neither stock nor 206 slots") ?? false, app.errorMessage ?? "no error")
        XCTAssertFalse(app.errorMessage?.contains("176") ?? true)
        app.errorMessage = nil
        app.chooseInspectorLayout(.layout206)
        XCTAssertEqual(app.memory16Target, .unsupported)
        app.offerMemory(data, source: "mixed350.16c")
        XCTAssertNotNil(app.errorMessage)
        XCTAssertNil(app.pendingAction)
    }

    /// An unknown extended ROM whose layout cannot be confirmed asks (Model ▸ 16C inspector layout) instead of
    /// guessing; once 206 is chosen the file is offered "as chosen".
    func testUndeterminedFirmwareAsksThenUsesTheChoice() throws {
        guard let e9 = Fixtures.enhancedE9E9 else { throw XCTSkip("no E9E9 firmware") }
        let data = try mixed350()
        let app = try app(stamped(e9, ce: 0x01), name: "unknown.bin")
        defer { app.stopEngine() }
        XCTAssertEqual(app.memory16Target, .undetermined)
        app.offerMemory(data, source: "mixed350.16c")
        XCTAssertTrue(app.errorMessage?.contains("not guessed") ?? false, app.errorMessage ?? "no error")
        XCTAssertNil(app.pendingAction)
        app.errorMessage = nil
        app.chooseInspectorLayout(.layout206)
        XCTAssertEqual(app.memory16Target, .layout206)
        app.offerMemory(data, source: "mixed350.16c")
        try wait("offer") { app.pendingAction != nil || app.errorMessage != nil }
        XCTAssertNil(app.errorMessage)
        XCTAssertNotNil(app.pendingAction)
        XCTAssertTrue(app.memoryImportStatus?.contains("as chosen") ?? false, app.memoryImportStatus ?? "")
        app.chooseInspectorLayout(.automatic)
        XCTAssertEqual(app.memory16Target, .undetermined)
    }

    /// At the firmware's 48 MHz setting the app's calculator is not held to the 48 MHz instruction budget.
    func testAppCalculatorRuns48MHzUnthrottled() {
        XCTAssertEqual(VoyagerCalculator().unthrottled48MHzMicroseconds, 7000)
    }
}
#endif
