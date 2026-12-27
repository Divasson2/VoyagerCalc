// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
//
// 0.7.7: the pool206 firmware profiles C9C9 (HP-15C CE 3-ROM) and ECEC (HP-12C Multi) next to EAEA.
// Firmware from the user's own folders (Fixtures.firmwareDirs, plus their release-* subfolders) and the
// hardware-test memory files from VC_HWTEST_DIR or ~/Firmware/hwtest-pool206-20261108. Nothing of HP's
// is in the repository; the firmware-dependent tests skip without those files.

import Foundation
import XCTest
#if canImport(VoyagerKit)
@testable import VoyagerKit
#endif

enum Pool206Fixtures {
    struct Fw { let code: String; let file: String; let subfolder: String; let variants: [Int]; let boot: Int; let keys: [Int: Int] }
    static let all: [Fw] = [
        Fw(code: "C9C9", file: "HP15c-3ROM-pool206-VMS1-C9C9-TEST.bin", subfolder: "release-C9C9-20261108", variants: [150, 152, 160], boot: 150, keys: [150: 1, 152: 3, 160: 5]),
        Fw(code: "ECEC", file: "HP12c-Multi-pool206-VMS1-ECEC-TEST.bin", subfolder: "release-ECEC-20261108", variants: [120, 152, 160], boot: 120, keys: [120: 1, 152: 3, 160: 5]),
        Fw(code: "EAEA", file: "HP16c-enhanced-152-pool206-EAEA.bin", subfolder: "release-EAEA-final-20261112", variants: [152, 160], boot: 160, keys: [152: 3, 160: 1]),
    ]
    static func firmware(_ f: Fw) -> Data? {
        if let d = Fixtures.find([f.file]) { return d }
        for dir in Fixtures.firmwareDirs {
            if let d = try? Data(contentsOf: dir.appendingPathComponent(f.subfolder).appendingPathComponent(f.file)) { return d }
        }
        return nil
    }
    static var hwtest: URL? {
        var c: [URL] = []
        if let e = ProcessInfo.processInfo.environment["VC_HWTEST_DIR"] { c.append(URL(fileURLWithPath: e)) }
        c.append(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Firmware/hwtest-pool206-20261108"))
        c.append(URL(fileURLWithPath: "/workspace/Firmware/hwtest-pool206-20261108"))
        return c.first { FileManager.default.fileExists(atPath: $0.appendingPathComponent("verify_readback.py").path) }
    }
    static func files(_ code: String, _ exts: [String]) -> [URL] {
        guard let d = hwtest?.appendingPathComponent(code),
              let list = try? FileManager.default.contentsOfDirectory(at: d, includingPropertiesForKeys: nil) else { return [] }
        return list.filter { exts.contains($0.pathExtension) }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
    static func variant(of url: URL) -> Int {
        switch url.pathExtension { case "16c": return 160; case "12c": return 120
        default: return url.lastPathComponent.hasPrefix("15c150") ? 150 : 152 }
    }
    /// verify_readback.py TEST-NAME FILE → (passed, output)
    static func verify(_ name: String, _ image: Data) throws -> (Bool, String) {
        let hw = try XCTUnwrap(hwtest)
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("vc077-\(name)-readback.bin")
        try image.write(to: tmp)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = ["python3", hw.appendingPathComponent("verify_readback.py").path, name, tmp.path]
        let pipe = Pipe(); p.standardOutput = pipe; p.standardError = pipe
        try p.run(); p.waitUntilExit()
        let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return (p.terminationStatus == 0 && out.hasPrefix("PASS"), out)
    }
}

final class Pool206FirmwareTests: XCTestCase {
    func testCatalogueHasThePool206Wrappers() throws {
        let rows = Dictionary(uniqueKeysWithValues: VoyagerCalculator.knownFirmwareCatalogue.map { ($0.code, $0) })
        XCTAssertEqual(rows.count, 20)
        for f in Pool206Fixtures.all {
            let k = try XCTUnwrap(rows[f.code], f.code)
            XCTAssertEqual(k.layout, .layout206, f.code)
            XCTAssertTrue(k.perModeSlots, f.code)
            XCTAssertEqual(k.switchMenu, 4, f.code)
            XCTAssertEqual(k.variants, f.variants, f.code)
            for (v, key) in f.keys { XCTAssertEqual(k.key(for: v), key, "\(f.code) \(v)") }
            XCTAssertFalse(k.displayName.contains("TEST"), f.code)
        }
        XCTAssertNil(rows["C9C9"]?.key(for: 120)); XCTAssertNil(rows["ECEC"]?.key(for: 150))
        XCTAssertEqual(rows.values.filter { $0.perModeSlots }.map { $0.code }.sorted(), ["C9C9", "CBCB", "CCCC", "E9E9", "EAEA", "ECEC", "F2F2", "F3F3", "F4F4"])
    }

    /// The profile, the Model-menu keys for every mode, then every hardware-test file of that firmware
    /// through the 16C import preparation (unchanged, 206) and a load + readback verify.
    func testProfileModelSwitchAndImport() throws {
        guard Pool206Fixtures.hwtest != nil else { throw XCTSkip("no hwtest-pool206 folder (VC_HWTEST_DIR)") }
        var ran = 0
        for f in Pool206Fixtures.all {
            guard let fw = Pool206Fixtures.firmware(f) else { continue }
            ran += 1
            let m = CalculatorMachine()
            try m.loadFirmware(fw); _ = try m.boot(restoring: nil)
            let known = try XCTUnwrap(m.calc.knownFirmware, f.code)
            XCTAssertEqual(known.code, f.code)
            XCTAssertFalse(m.calc.firmwareIdentification.contains("Unknown"), m.calc.firmwareIdentification)
            XCTAssertEqual(m.calc.firmwareMemory16Layout, .layout206, f.code)
            XCTAssertTrue(m.keepsMemoryOnModelSwitch, f.code)
            XCTAssertEqual(m.images, f.variants, f.code)
            XCTAssertEqual(m.variant, f.boot, f.code)
            for v in f.variants where v != f.boot {
                try m.switchModel(to: v); XCTAssertEqual(m.variant, v, "\(f.code) → \(v)")
                try m.switchModel(to: f.boot); XCTAssertEqual(m.variant, f.boot, "\(f.code) → \(f.boot)")
            }
            try m.switchModel(to: 160)
            XCTAssertEqual(m.calc.memory16Layout, .layout206, f.code)
            var n16 = 0
            for url in Pool206Fixtures.files(f.code, ["16c", "15c", "12c"]) {
                let data = try Data(contentsOf: url)
                let v = Pool206Fixtures.variant(of: url)
                if m.variant != v { try m.switchModel(to: v) }
                XCTAssertEqual(m.variant, v)
                var img = data
                if v == 160 {
                    n16 += 1
                    let prepared = try VoyagerCalculator.prepareMemory16(data, target: m.calc.firmwareMemory16Layout)
                    XCTAssertFalse(prepared.converted, "\(url.lastPathComponent): \(prepared.note)")
                    XCTAssertEqual(prepared.data, data, url.lastPathComponent)
                    XCTAssertEqual(prepared.source, .layout206, url.lastPathComponent)
                    img = prepared.data
                }
                let verdict = CalculatorMachine.checkMemory(img, firmware: fw, variant: v)
                if case .fits = verdict {} else { XCTFail("\(f.code)/\(url.lastPathComponent): \(verdict)") }
                try m.putMemory(img)
                let back = try m.memory(turnBackOn: true)
                let (ok, out) = try Pool206Fixtures.verify(url.deletingPathExtension().lastPathComponent, back)
                XCTAssertTrue(ok, "\(f.code)/\(url.lastPathComponent): \(out)")
            }
            XCTAssertEqual(n16, 4, f.code)
        }
        if ran == 0 { throw XCTSkip("no pool206 firmware found") }
    }
}
