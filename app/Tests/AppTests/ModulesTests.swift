// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
import CryptoKit
import XCTest

final class ModulesTests: XCTestCase {
    func testBuiltInAviationPacDiscoveryAndMemory() throws {
        let mod = try XCTUnwrap(ModuleStore.find(id: "aviation-pac", model: 15))
        XCTAssertEqual(mod.name, "Aviation Pac")
        XCTAssertEqual(mod.model, 15)
        XCTAssertEqual(mod.overlayTitle, "HP15c Aviation Pac")
        XCTAssertEqual(mod.blueLabelScale, 1.0)
        XCTAssertEqual(mod.menuLegend, "Yellow: GSB A–E, GSB 0–9  ·  Blue: GSB .4–.9")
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
        XCTAssertEqual(mod.blueLabelScale, 1.48)
        XCTAssertEqual(mod.menuLegend, "Yellow: GSB A–E, GSB 0–9  ·  Blue: GSB .0–.9")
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

    func testBundledMemoryChecksums() throws {
        let av = try XCTUnwrap(ModuleStore.find(id: "aviation-pac", model: 15))
        let fi = try XCTUnwrap(ModuleStore.find(id: "finance-pac", model: 15))
        let avMem = try av.loadBaseMemory()
        let fiMem = try fi.loadBaseMemory()
        XCTAssertEqual(avMem.count, 2048)
        XCTAssertEqual(fiMem.count, 2048)
        let avHex = SHA256.hash(data: avMem).map { String(format: "%02x", $0) }.joined()
        let fiHex = SHA256.hash(data: fiMem).map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(avHex, "f0f6c899b597a65093f89c5ff74d6960d29e268863dce28dde0e79c25e8cf2e9")
        XCTAssertEqual(fiHex, "352bbbb3e838ea49779c18156eefcca809282ac30d6c28f7e0aa318504393ffc")
    }

    func testPendingActionModuleLifecycleTexts() {
        let act = PendingAction.activateModule(id: "aviation-pac", name: "Aviation Pac")
        XCTAssertEqual(act.title, "Load Aviation Pac?")
        XCTAssertTrue(act.message.contains("backup"))
        XCTAssertEqual(act.backupTitle, "Save Backup & Load…")
        XCTAssertEqual(act.confirmTitle, "Load Without Backup")

        let rst = PendingAction.resetModuleMemory(name: "Finance Pac")
        XCTAssertEqual(rst.title, "Reset Finance Pac memory?")
        XCTAssertTrue(rst.message.contains("fresh supplied memory"))
        XCTAssertEqual(rst.backupTitle, "Save Backup First…")
        XCTAssertEqual(rst.confirmTitle, "Reset Module Memory")
    }

    func testPerModulePersistenceAndResetLifecycle() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("vc-mod-lifecycle-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let fw = "abcdef0123456789abcdef0123456789"
        let av = try XCTUnwrap(ModuleStore.find(id: "aviation-pac", model: 15))
        let fi = try XCTUnwrap(ModuleStore.find(id: "finance-pac", model: 15))
        let baseAv = try av.loadBaseMemory()
        let baseFi = try fi.loadBaseMemory()

        // First entry: no saved state yet -> falls back to bundled .vcmem
        XCTAssertNil(ModuleStateStore.load(firmwareID: fw, moduleID: av.id, baseDir: tmp))

        // Exit Aviation Pac after editing -> saved state differs from base
        var editedAv = baseAv
        editedAv[0] ^= 0x55
        ModuleStateStore.save(firmwareID: fw, moduleID: av.id, memory: editedAv, baseDir: tmp)
        XCTAssertEqual(ModuleStateStore.load(firmwareID: fw, moduleID: av.id, baseDir: tmp), editedAv)

        // Switch to Finance Pac and edit it -> both modules keep independent saved states
        var editedFi = baseFi
        editedFi[1] ^= 0xAA
        ModuleStateStore.save(firmwareID: fw, moduleID: fi.id, memory: editedFi, baseDir: tmp)
        XCTAssertEqual(ModuleStateStore.load(firmwareID: fw, moduleID: av.id, baseDir: tmp), editedAv)
        XCTAssertEqual(ModuleStateStore.load(firmwareID: fw, moduleID: fi.id, baseDir: tmp), editedFi)

        // Reset Finance Pac -> clears override and restores fresh bundled .vcmem
        ModuleStateStore.clear(firmwareID: fw, moduleID: fi.id, baseDir: tmp)
        XCTAssertNil(ModuleStateStore.load(firmwareID: fw, moduleID: fi.id, baseDir: tmp))
        ModuleStateStore.save(firmwareID: fw, moduleID: fi.id, memory: baseFi, baseDir: tmp)
        XCTAssertEqual(ModuleStateStore.load(firmwareID: fw, moduleID: fi.id, baseDir: tmp), baseFi)
    }

    func testBundledManuals() throws {
        let av = try XCTUnwrap(ModuleStore.find(id: "aviation-pac", model: 15))
        let fi = try XCTUnwrap(ModuleStore.find(id: "finance-pac", model: 15))
        XCTAssertEqual(av.manualFile, "aviation-pac-manual.pdf")
        XCTAssertEqual(fi.manualFile, "finance-pac-manual.pdf")

        let avURL = try XCTUnwrap(av.manualURL)
        let fiURL = try XCTUnwrap(fi.manualURL)
        let avData = try Data(contentsOf: avURL)
        let fiData = try Data(contentsOf: fiURL)
        XCTAssertEqual(avData.count, 1_157_519)
        XCTAssertEqual(fiData.count, 904_533)
        XCTAssertEqual(String(data: avData.prefix(5), encoding: .ascii), "%PDF-")
        XCTAssertEqual(String(data: fiData.prefix(5), encoding: .ascii), "%PDF-")
    }
}
