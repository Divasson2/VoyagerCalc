// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
//
// CalcModule.swift - HP-15C application modules: a keyboard overlay definition (module.json)
// paired with a 2 KB Continuous Memory file (.vcmem). Built-in modules ship in Resources/Modules/
// and user modules are discovered from ~/Library/Application Support/VoyagerCalc/Modules/.

import Foundation

public struct ModuleKeyOverride: Equatable, Sendable {
    public let yellowLabel: String
    public let blueLabel: String
    public let whiteLabel: String
    public let yellowAction: [Int]
    public let blueAction: [Int]

    public var hasYellow: Bool { !yellowLabel.isEmpty || !yellowAction.isEmpty }
    public var hasBlue: Bool { !blueLabel.isEmpty || !blueAction.isEmpty }
}

public struct CalcModule: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let model: Int
    public let memoryFile: String
    public let manualFile: String
    public let overlayTitle: String
    public let blueLabelScale: Double
    public let menuLegend: String
    public let keys: [Int: ModuleKeyOverride]
    public let baseURL: URL
    public let builtIn: Bool

    public func keyOverride(_ code: Int) -> ModuleKeyOverride? { keys[code] }

    public var memoryURL: URL { baseURL.appendingPathComponent(memoryFile) }

    public var manualURL: URL? {
        guard !manualFile.isEmpty else { return nil }
        let url = baseURL.appendingPathComponent(manualFile)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    public func loadBaseMemory() throws -> Data {
        let data = try Data(contentsOf: memoryURL)
        guard data.count == 2048 else {
            throw NSError(domain: "VoyagerCalc.Modules", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Module memory file \(memoryFile) is \(data.count) bytes (expected 2048)."
            ])
        }
        return data
    }
}

public enum ModuleStore {
    public static var userModulesURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("VoyagerCalc/Modules", isDirectory: true)
    }

    private struct RawKey: Decodable {
        var yellowLabel: String?
        var blueLabel: String?
        var whiteLabel: String?
        var yellowAction: [Int]?
        var blueAction: [Int]?
    }

    private struct RawModule: Decodable {
        var id: String
        var name: String
        var model: Int?
        var memoryFile: String
        var manualFile: String?
        var overlayTitle: String?
        var blueLabelScale: Double?
        var menuLegend: String?
        var keys: [String: RawKey]?
    }

    public static func parse(data: Data, baseURL: URL, builtIn: Bool) throws -> CalcModule {
        let raw = try JSONDecoder().decode(RawModule.self, from: data)
        let id = raw.id.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = raw.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let memoryFile = raw.memoryFile.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty, !name.isEmpty, !memoryFile.isEmpty else {
            throw NSError(domain: "VoyagerCalc.Modules", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "module.json must define id, name, and memoryFile."
            ])
        }
        var parsedKeys: [Int: ModuleKeyOverride] = [:]
        for (k, v) in raw.keys ?? [:] {
            guard let code = Int(k), code >= 0, code < 40 else { continue }
            let ov = ModuleKeyOverride(
                yellowLabel: v.yellowLabel ?? "",
                blueLabel: v.blueLabel ?? "",
                whiteLabel: v.whiteLabel ?? "",
                yellowAction: (v.yellowAction ?? []).filter { $0 >= 0 && $0 < 40 },
                blueAction: (v.blueAction ?? []).filter { $0 >= 0 && $0 < 40 }
            )
            if ov.hasYellow || ov.hasBlue || !ov.whiteLabel.isEmpty {
                parsedKeys[code] = ov
            }
        }
        let title = raw.overlayTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawScale = raw.blueLabelScale ?? 1.0
        let blueScale = (rawScale >= 0.5 && rawScale <= 2.0) ? rawScale : 1.0
        return CalcModule(
            id: id,
            name: name,
            model: raw.model ?? 15,
            memoryFile: memoryFile,
            manualFile: raw.manualFile?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            overlayTitle: (title?.isEmpty == false) ? title! : name,
            blueLabelScale: blueScale,
            menuLegend: raw.menuLegend?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            keys: parsedKeys,
            baseURL: baseURL,
            builtIn: builtIn
        )
    }

    private static func loadFromDirectory(_ root: URL, builtIn: Bool, model: Int, into byID: inout [String: CalcModule]) {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else { return }
        for dir in entries {
            let jsonURL = dir.appendingPathComponent("module.json")
            guard fm.fileExists(atPath: jsonURL.path),
                  let data = try? Data(contentsOf: jsonURL),
                  let mod = try? parse(data: data, baseURL: dir, builtIn: builtIn) else { continue }
            if model > 0 && mod.model != model { continue }
            guard fm.fileExists(atPath: mod.memoryURL.path) else { continue }
            byID[mod.id] = mod
        }
    }

    public static func discover(model: Int = 15, extraUserDir: URL? = nil) -> [CalcModule] {
        var byID: [String: CalcModule] = [:]
        let bundles = [Bundle.main] + Bundle.allBundles + Bundle.allFrameworks
        for b in bundles {
            if let res = b.resourceURL?.appendingPathComponent("Modules", isDirectory: true) {
                loadFromDirectory(res, builtIn: true, model: model, into: &byID)
            }
        }
        loadFromDirectory(extraUserDir ?? userModulesURL, builtIn: false, model: model, into: &byID)
        return byID.values.sorted { a, b in
            if a.builtIn != b.builtIn { return a.builtIn }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    public static func find(id: String, model: Int = 15, extraUserDir: URL? = nil) -> CalcModule? {
        discover(model: model, extraUserDir: extraUserDir).first { $0.id == id }
    }
}

public enum ModuleStateStore {
    private static func safeID(_ s: String) -> String {
        String(s.map { ($0.isLetter || $0.isNumber || $0 == "." || $0 == "_" || $0 == "-") ? $0 : "_" })
    }

    private static func stateURL(firmwareID: String, moduleID: String, baseDir: URL? = nil) -> URL {
        let dir = baseDir ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VoyagerCalc/State", isDirectory: true)
        return dir.appendingPathComponent("module-\(firmwareID.prefix(16))-\(safeID(moduleID)).vcmem")
    }

    public static func load(firmwareID: String, moduleID: String, baseDir: URL? = nil) -> Data? {
        guard !firmwareID.isEmpty, !moduleID.isEmpty else { return nil }
        let url = stateURL(firmwareID: firmwareID, moduleID: moduleID, baseDir: baseDir)
        guard let d = try? Data(contentsOf: url), d.count == 2048 else { return nil }
        return d
    }

    public static func save(firmwareID: String, moduleID: String, memory: Data, baseDir: URL? = nil) {
        guard !firmwareID.isEmpty, !moduleID.isEmpty, memory.count == 2048 else { return }
        let url = stateURL(firmwareID: firmwareID, moduleID: moduleID, baseDir: baseDir)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? memory.write(to: url, options: .atomic)
    }

    public static func clear(firmwareID: String, moduleID: String, baseDir: URL? = nil) {
        guard !firmwareID.isEmpty, !moduleID.isEmpty else { return }
        let url = stateURL(firmwareID: firmwareID, moduleID: moduleID, baseDir: baseDir)
        try? FileManager.default.removeItem(at: url)
    }
}
