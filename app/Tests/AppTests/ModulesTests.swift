// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
import XCTest

final class ModulesTests: XCTestCase {
    func testBuiltInAviationPacDiscoveryAndMemory() throws {
        let mod = try XCTUnwrap(ModuleStore.find(id: "aviation-pac", model: 15))
        XCTAssertEqual(mod.name, "Aviation Pac")
        XCTAssertEqual(mod.model, 15)
        XCTAssertEqual(mod.overlayTitle, "HP15c Aviation Pac")
        XCTAssertTrue(mod.builtIn)

        let mem = try mod.loadBaseMemory()
        XCTAssertEqual(mem.count, 2048)

        let k0 = try XCTUnwrap(mod.keyOverride(0))
        XCTAssertEqual(k0.yellowLabel, "Lat.Lon Load")
        XCTAssertEqual(k0.yellowAction, [21, 0])

        let k7 = try XCTUnwrap(mod.keyOverride(6))
        XCTAssertEqual(k7.yellowLabel, "C°→F°")
        XCTAssertEqual(k7.yellowAction, [21, 6])
        XCTAssertEqual(k7.blueLabel, "Mach→Tas")
        XCTAssertEqual(k7.blueAction, [21, 37, 6])

        let k1 = try XCTUnwrap(mod.keyOverride(26))
        XCTAssertEqual(k1.yellowLabel, "m→ft")
        XCTAssertEqual(k1.yellowAction, [21, 26])
        XCTAssertTrue(k1.blueLabel.isEmpty)

        XCTAssertNil(mod.keyOverride(5))
    }

    func testBuiltInFinancePacDiscoveryAndMemory() throws {
        let mod = try XCTUnwrap(ModuleStore.find(id: "finance-pac", model: 15))
        XCTAssertEqual(mod.name, "Finance Pac")
        XCTAssertEqual(mod.model, 15)
        XCTAssertEqual(mod.overlayTitle, "HP15c FINANCE")
        XCTAssertTrue(mod.builtIn)

        let mem = try mod.loadBaseMemory()
        XCTAssertEqual(mem.count, 2048)

        XCTAssertEqual(mod.keyOverride(0)?.yellowLabel, "n")
        XCTAssertEqual(mod.keyOverride(0)?.yellowAction, [21, 0])
        XCTAssertEqual(mod.keyOverride(6)?.yellowLabel, "%T")
        XCTAssertEqual(mod.keyOverride(6)?.yellowAction, [21, 6])
        XCTAssertEqual(mod.keyOverride(7)?.yellowLabel, "-TAX")
        XCTAssertEqual(mod.keyOverride(7)?.blueLabel, "+TAX")
        XCTAssertEqual(mod.keyOverride(7)?.blueAction, [21, 37, 7])
        XCTAssertEqual(mod.keyOverride(26)?.blueLabel, "NPV")
        XCTAssertEqual(mod.keyOverride(26)?.blueAction, [21, 37, 26])
    }

    func testUserModuleDiscoveryAndStateStore() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("vc-mod-test-(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let modDir = tmp.appendingPathComponent("custom-nav", isDirectory: true)
        try FileManager.default.createDirectory(at: modDir, withIntermediateDirectories: true)

        let json = """
        {
          "id": "custom-nav",
          "name": "Custom Nav",
          "model": 15,
          "memoryFile": "nav.vcmem",
          "overlayTitle": "HP15c Custom Nav",
          "keys": { "0": { "yellowLabel": "NAV A", "yellowAction": [21, 0] } }
        }
        """
        try json.data(using: .utf8)!.write(to: modDir.appendingPathComponent("module.json"))
        try Data(repeating: 0x42, count: 2048).write(to: modDir.appendingPathComponent("nav.vcmem"))

        let mods = ModuleStore.discover(model: 15, extraUserDir: tmp)
        XCTAssertTrue(mods.contains { $0.id == "aviation-pac" })
        XCTAssertTrue(mods.contains { $0.id == "custom-nav" })

        let ram = Data(repeating: 0x5A, count: 2048)
        let fw = "0123456789abcdef0123456789abcdef"
        ModuleStateStore.save(firmwareID: fw, moduleID: "aviation-pac", memory: ram, baseDir: tmp)
        XCTAssertEqual(ModuleStateStore.load(firmwareID: fw, moduleID: "aviation-pac", baseDir: tmp), ram)
        ModuleStateStore.clear(firmwareID: fw, moduleID: "aviation-pac", baseDir: tmp)
        XCTAssertNil(ModuleStateStore.load(firmwareID: fw, moduleID: "aviation-pac", baseDir: tmp))
    }
}
