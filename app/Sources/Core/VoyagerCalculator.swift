// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
//
// VoyagerCalculator.swift - thin Swift wrapper around the C core (voyager_core.h).
// Not thread-safe: one owner thread (CalculatorEngine) uses it.

import Foundation
import VoyagerCore

public enum CalculatorError: Error, LocalizedError, Equatable {
    case firmware(String)
    /// Recognised but not available: an original-layout firmware that has not been verified, or a feature HP's original firmware
    /// does not offer (memory files). The text says so in plain words.
    case unsupported(String)
    case state(String)
    case fault(String)
    case argument(String)

    public var errorDescription: String? {
        switch self {
        case .firmware(let s): return s
        case .unsupported(let s): return s
        case .state(let s): return s
        case .fault(let s): return "The emulated chip stopped: \(s)"
        case .argument(let s): return s
        }
    }
}

/// What the LCD shows, as plain values (index 0 = leftmost digit).
public struct LCDState: Equatable, Sendable {
    public var segments: [UInt8] = Array(repeating: 0, count: 10)   // a=1 b=2 c=4 d=8 e=16 f=32 g=64
    public var dots: [Bool] = Array(repeating: false, count: 10)
    public var commas: [Bool] = Array(repeating: false, count: 10)
    public var minus = false
    /// Raw annunciator bits of the LCD memory (bit n = LCD bit n); model tables give names.
    public var annunciatorBits: UInt64 = 0
    public var text = ""

    public init() {}

    public static let blank = LCDState()

    /// Lit annunciator labels for a model.
    public func annunciators(for model: CalculatorModel) -> [Annunciator] {
        model.annunciators.filter { $0.isLit(annunciatorBits) }
    }
}

public enum CalculatorFamily: Int, Sendable {
    case none = 0, hp12c = 12, hp15c = 15, hp16c = 16, multi = 99
    /// HP's original firmware layout (the 2015 HP-12C): runs, with limits (see `FirmwareCapabilities`).
    case stock = 98
}

/// What a loaded firmware supports (0.6.6). HP's original 12C runs keyboard and display only: its RAM
/// layout differs from the CE builds, so the inspector, memory files and the model switch do not apply.
public struct FirmwareCapabilities: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let keysDisplay = FirmwareCapabilities(rawValue: 1 << 0)
    /// Registers & Program (stack, registers, program listing read from the Continuous Memory image).
    public static let inspect = FirmwareCapabilities(rawValue: 1 << 1)
    /// Memory files (VoyagerSave image): open, save, USB transfer, memory kept between launches.
    public static let memory = FirmwareCapabilities(rawValue: 1 << 2)
    /// The firmware reports which calculator runs, so the model follows its own switch.
    public static let modelSwitch = FirmwareCapabilities(rawValue: 1 << 3)
    public static let all: FirmwareCapabilities = [.keysDisplay, .inspect, .memory, .modelSwitch]
}

public final class VoyagerCalculator {
    private let handle: OpaquePointer
    /// The C core handle, for the read-only extensions in this module (Inspector.swift).
    var rawHandle: OpaquePointer { handle }

    public init() {
        guard let h = vc_create() else { fatalError("vc_create failed (out of memory)") }
        handle = h
        // 0.7.1: real 15C CE speed (the core default VC_IPC_REFERENCE 0.75 ran programs ~30 % fast at 4 MHz).
        vc_set_clock_ipc(h, VC_IPC_REAL)
        // 0.7.7: at the firmware's 48 MHz setting a busy calculator runs at full host speed (4 / 12 MHz unchanged).
        _ = vc_set_unthrottled_48mhz(h, VC_UNTHROTTLED_48MHZ_US)
    }
    deinit { vc_destroy(handle) }

    private var lastError: String { String(cString: vc_last_error(handle)) }

    private func check(_ r: Int32) throws {
        let v = Int(r)
        if v >= 0 { return }
        switch v {
        case Int(VC_ERR_FIRMWARE): throw CalculatorError.firmware(lastError)
        case Int(VC_ERR_UNSUPPORTED): throw CalculatorError.unsupported(lastError)
        case Int(VC_ERR_STATE): throw CalculatorError.state(lastError)
        case Int(VC_ERR_FAULT): throw CalculatorError.fault(lastError)
        default: throw CalculatorError.argument(lastError)
        }
    }

    // MARK: firmware and engine

    public func loadFirmware(_ data: Data) throws {
        let r: Int32 = data.withUnsafeBytes { raw in
            vc_load_firmware(handle, raw.bindMemory(to: UInt8.self).baseAddress, raw.count)
        }
        try check(r)
    }

    public var family: CalculatorFamily { CalculatorFamily(rawValue: Int(vc_firmware_family(handle))) ?? .none }
    /// What this firmware supports; empty without firmware.
    public var capabilities: FirmwareCapabilities { FirmwareCapabilities(rawValue: Int(vc_capabilities(handle))) }
    /// Diagnostics (tests): a 32-bit word of the emulated chip's memory.
    public func debugRead32(_ address: UInt32) -> UInt32 { vc_debug_read32(handle, address) }
    /// Active model: 12, 15 or 16. Follows the calculator's own model switch.
    public var model: Int { Int(vc_model(handle)) }
    /// 120, 150, 152 (15C long memory) or 160.
    public var variant: Int { Int(vc_model_variant(handle)) }
    public var firmwareInfo: String { String(cString: vc_firmware_info(handle)) }
    /// The checksum the calculator shows as XYXY ("C8C8"), nil when the image is too short.
    public var firmwareChecksum: String? {
        let v = Int(vc_firmware_checksum(handle))
        return v >= 0 ? String(format: "%02X%02X", v, v) : nil
    }
    /// Bytes dropped from the front of the file: 0x4000 when it was a full flash dump (bootloader first).
    public var firmwareBytesDropped: Int { Int(vc_firmware_stripped(handle)) }
    /// Calculator images in the firmware (120, 150, 152, 160), in the order of the calculator's
    /// own model menu; one for single-image firmware, empty without firmware.
    public var firmwareImages: [Int] {
        if let profile = knownFirmware { return profile.variants }
        var v = [Int32](repeating: 0, count: 8)
        let n = Int(vc_firmware_images(handle, &v, 8))
        return n > 0 ? v.prefix(min(n, 8)).map(Int.init) : []
    }

    /// Start the whole-calculator engine (the calculator is off until ON).
    public func startWhole() throws { try check(vc_start(handle, Int32(VC_ENGINE_WHOLE), 0)) }

    public func setBattery(volts: Double) { _ = vc_set_battery(handle, volts) }

    // MARK: keys and time

    public func press(_ code: Int) { _ = vc_press_key(handle, Int32(code)) }
    public func release(_ code: Int) { _ = vc_release_key(handle, Int32(code)) }

    /// Advance simulated time (10 ms steps).
    public func run(ms: Int) throws { try check(vc_run_ms(handle, UInt32(max(10, ms)))) }

    /// Press, hold, release and let the calculator react (like a finger).
    public func tap(_ code: Int, holdMs: Int = 120, afterMs: Int = 600) throws {
        press(code); try run(ms: holdMs); release(code); try run(ms: afterMs)
    }

    public static func keyCode(model: Int, name: String) -> Int? {
        let k = Int(vc_key_code(Int32(model), name))
        return k >= 0 ? k : nil
    }

    // MARK: memory (2 KB VoyagerSave image)

    public static let memorySize = Int(VC_MEMORY_SIZE)

    public func saveMemory() throws -> Data {
        var buf = [UInt8](repeating: 0, count: Self.memorySize)
        try check(vc_save_memory(handle, &buf))
        return Data(buf)
    }

    public func loadMemory(_ data: Data) throws {
        guard data.count == Self.memorySize else {
            throw CalculatorError.argument("A memory file must be exactly \(Self.memorySize) bytes (this one is \(data.count)).")
        }
        let buf = [UInt8](data)
        try check(vc_load_memory(handle, buf))
    }

    // MARK: 16C memory layouts (0.7.7: stock 29 slots and extended 206 slots only)

    /// Result of the structural pre-check of a memory image against the running firmware
    /// (vc_memory_precheck). A trial load cannot see a layout mismatch: the firmware accepts it
    /// and the registers just read wrong, so this runs first.
    public struct MemoryLayoutCheck: Equatable, Sendable {
        public enum Verdict: Int, Sendable { case ok = 0, warn = 1, unsupported = 3 }
        public var verdict: Verdict
        public var message: String
    }

    /// ARM instructions per CPU clock (vc_set_clock_ipc): the apps run at VC_IPC_REAL (0.577).
    public var clockIPC: Double { vc_clock_ipc(handle) }
    /// 0.7.7: host time (µs per 10 ms slice) a busy calculator may run on at the firmware's 48 MHz setting
    /// (vc_set_unthrottled_48mhz); 0 = held to the 48 MHz instruction budget. The apps use VC_UNTHROTTLED_48MHZ_US.
    public var unthrottled48MHzMicroseconds: UInt32 {
        get { vc_unthrottled_48mhz(handle) }
        set { _ = vc_set_unthrottled_48mhz(handle, newValue) }
    }

    public func precheckMemory(_ data: Data) -> MemoryLayoutCheck? {
        guard data.count == Self.memorySize else { return nil }
        var chk = vc_memcheck()
        let buf = [UInt8](data)
        guard vc_memory_precheck(handle, buf, &chk) == Int32(VC_OK) else { return nil }
        let msg = withUnsafeBytes(of: chk.message) { raw in String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self) }
        return MemoryLayoutCheck(verdict: MemoryLayoutCheck.Verdict(rawValue: Int(chk.verdict)) ?? .ok, message: msg)
    }

    public var knownFirmware: KnownFirmware? {
        vc_firmware_known_profile(handle).map { KnownFirmware($0.pointee) }
    }
    public static var knownFirmwareCatalogue: [KnownFirmware] {
        (0..<Int(vc_firmware_profile_count())).compactMap { i in
            vc_firmware_profile_at(Int32(i)).map { KnownFirmware($0.pointee) }
        }
    }
    /// Known profiles are resolved by CE checksum AND the exact embedded model set.
    /// CCCC / CBCB are the exception: leftover C9C9 ROM headers stay in flash, so those
    /// checksums match the triple 15.2 catalogue rows even though the scan still sees 15.0 / 15.2 / 16C.
    public var firmwareIdentification: String {
        if let p = knownFirmware { return p.displayName + " · CE " + p.code }
        let layout = firmwareMemory16Layout
        let text = layout == .automatic ? "not applicable (no supported 16C ROM)" : layout.title
        return "Unknown firmware, layout detected as " + text
    }
    public var firmwareProfileDetails: String {
        guard let p = knownFirmware else {
            return "No confirmed catalogue entry for CE \(firmwareChecksum ?? "unknown"). ROM-based layout detection is used; an inspector override is available. Mode-memory retention is not assumed."
        }
        let sixteen = p.variants.contains(160) ? "16C: \(p.layout.title). " : ""
        return "Modes: \(p.modeNames). \(sixteen)Per-mode memory slots: \(p.perModeSlots ? "yes" : "no").\n\(p.switchMethod)\n\(p.notes)"
    }

    /// Physical slot counts, not user-register counts (which depend on WSIZE/program).
    /// 0.7.7: only two 16C layouts, stock (29 slots) and 206 slots. `unsupported` is a known firmware whose
    /// pool is neither (B3B3 and the retired intermediate builds: keys and display only); `undetermined` is an
    /// unknown extended ROM where the user chooses stock or 206 slots. Nothing is ever guessed.
    public enum Memory16Layout: Int, CaseIterable, Sendable {
        case automatic = 0, standard = 1, any = 4, layout206 = 5, unsupported = 6, undetermined = 7
        public var title: String {
            switch self {
            case .automatic: return "Automatic (running firmware)"
            case .standard: return "Stock 16C: 29 slots (203 bytes)"
            case .layout206: return "Extended 16C: 206 slots (EAEA / C9C9 / ECEC, up to R720 at WS16)"
            case .any: return "Empty pool (fits stock and 206 slots)"
            case .unsupported: return "Unsupported 16C pool (memory loading and inspector off)"
            case .undetermined: return "Extended 16C, layout not confirmed (choose stock or 206 slots)"
            }
        }
        /// 29 or 206; 0 for anything that is not one of the two supported layouts.
        public var slots: Int { self == .layout206 ? 206 : self == .standard ? 29 : 0 }
        public var floor: Int { self == .layout206 ? 0x2F : 0xFD - 29 }
        /// The two layouts VoyagerCalc reads, writes and converts between.
        public static let supported: [Memory16Layout] = [.standard, .layout206]
        public var isSupported: Bool { Self.supported.contains(self) }
    }

    public var memory16Layout: Memory16Layout {
        Memory16Layout(rawValue: Int(vc_mem16_layout(handle))) ?? .automatic
    }
    /// Physical layout described by the loaded firmware, independent of the inspector override.
    public var firmwareMemory16Layout: Memory16Layout {
        Memory16Layout(rawValue: Int(vc_firmware_mem16(handle))) ?? .automatic
    }
    /// Inspector decoding only; never patches the running firmware or converts RAM.
    public func setMemory16Layout(_ layout: Memory16Layout) {
        _ = vc_set_mem16_layout(handle, Int32(layout.rawValue))
    }
    public static func convertPoolMemory(_ data: Data, from: Memory16Layout, to: Memory16Layout) -> Data? {
        guard data.count == memorySize else { return nil }
        var b = [UInt8](data)
        return vc_memory_convert_pool(&b, Int32(from.rawValue), Int32(to.rawValue)) == 1 ? Data(b) : nil
    }
    public struct Memory16Analysis: Equatable, Sendable {
        public var magicValid: Bool
        public var pointersValid: Bool
        public var lines: Int
        public var candidates: [Memory16Layout]
        public var programHeads: [Memory16Layout]
        public var upperWindowEmpty: Bool
        public var gapEmpty: Bool
        public var stockPoolEmpty: Bool
        public var primaryCandidates: [Memory16Layout]
        public var evidence: [Memory16Layout] { primaryCandidates }
    }
    public static func analyzeMemory16(_ data: Data) -> Memory16Analysis {
        var out = vc_mem16_analysis()
        if data.count == memorySize { _ = vc_memory_analyze16([UInt8](data), &out) }
        let layouts = Memory16Layout.supported
        return Memory16Analysis(magicValid: out.magic_valid != 0, pointersValid: out.pointers_valid != 0,
            lines: Int(out.lines), candidates: layouts.filter { out.candidates & (1 << $0.rawValue) != 0 },
            programHeads: layouts.filter { out.program_heads & (1 << $0.rawValue) != 0 },
            upperWindowEmpty: out.upper_empty != 0, gapEmpty: out.gap_empty != 0, stockPoolEmpty: out.stock_pool_empty != 0,
            primaryCandidates: layouts.filter { out.primary_candidates & (1 << $0.rawValue) != 0 })
    }
    public struct Memory16Import: Equatable, Sendable {
        public var data: Data
        public var source: Memory16Layout
        public var converted: Bool
        public var ambiguous: Bool
        public var note: String
    }
    /// No layout tag/checksum exists in this raw format. Use structural hypotheses,
    /// program-head placement evidence, then byte-identical conversions where possible.
    /// Truly unresolved cases use the selected physical firmware layout, unchanged.
    public static func prepareMemory16(_ data: Data, target: Memory16Layout,
                                       knownSource: Memory16Layout? = nil) throws -> Memory16Import {
        let a = analyzeMemory16(data)
        let supported = Memory16Layout.supported
        func unchanged(_ text: String, ambiguous: Bool) -> Memory16Import {
            Memory16Import(data: data, source: target, converted: false, ambiguous: ambiguous, note: text)
        }
        guard supported.contains(target), data.count == memorySize else {
            return unchanged("No automatic 16C layout conversion.", ambiguous: true)
        }
        if let knownSource, !supported.contains(knownSource) {
            return unchanged("The source layout is neither stock nor 206 slots; using current firmware unchanged.", ambiguous: true)
        }
        let candidates = knownSource.flatMap { supported.contains($0) ? [$0] : nil } ?? a.evidence
        guard !candidates.isEmpty else {
            return unchanged("No conclusive 16C layout evidence; checking the file on the selected firmware.", ambiguous: true)
        }
        if candidates.count > 1 && candidates.contains(target) {
            return unchanged("Ambiguous raw memory layout; using current \(target.slots)-slot firmware layout unchanged.", ambiguous: true)
        }
        if candidates.count == 1 && candidates[0] == target {
            return unchanged("Memory layout matches current \(target.slots)-slot firmware (\(knownSource != nil ? "connected self-test" : "structural evidence")).", ambiguous: false)
        }
        var conversions: [Data] = []
        for from in candidates {
            guard let converted = convertPoolMemory(data, from: from, to: target) else {
                if candidates.count == 1 {
                    throw CalculatorError.argument("Cannot safely convert \(from.slots) → \(target.slots) slots. The image is active, damaged, or data/program exceeds the smaller pool. Nothing was loaded; the original is unchanged.")
                }
                return unchanged("Ambiguous raw memory layout; using current \(target.slots)-slot firmware layout unchanged (no safe common conversion).", ambiguous: true)
            }
            conversions.append(converted)
        }
        guard let first = conversions.first, conversions.allSatisfy({ $0 == first }) else {
            return unchanged("Ambiguous raw memory layout; using current \(target.slots)-slot firmware layout unchanged (interpretations differ).", ambiguous: true)
        }
        let from = candidates[0]
        let why = candidates.count > 1 ? "all supported interpretations produce identical bytes" : knownSource != nil ? "connected self-test" : "structural evidence"
        let description = candidates.count > 1 ? "Automatically normalized compatible raw layouts to \(target.slots) slots" : "Automatically converted \(from.slots) → \(target.slots) slots"
        return Memory16Import(data: first, source: from, converted: true, ambiguous: candidates.count > 1,
            note: "\(description) (\(why)); original unchanged. Undo is available after loading.")
    }
    public static func memory16Hint(_ data: Data) -> String {
        let a = analyzeMemory16(data)
        if !a.magicValid { return "No valid Continuous Memory magic (this is not a content checksum)." }
        if !a.pointersValid { return "The FE/FF program pointers are inconsistent." }
        let ambiguity = a.candidates.count > 1 && a.candidates.contains(.layout206) ? " A sparse file can be read as either layout." : ""
        return "Raw layout hypotheses: " + a.candidates.map { String($0.slots) }.joined(separator: "/") + ". The fixed magic does not encode the layout." + ambiguity
    }

    // MARK: display

    public func lcd() -> LCDState {
        var d = vc_display()
        var out = LCDState()
        guard Int(vc_get_display_cells(handle, &d)) == Int(VC_OK) else { return out }
        withUnsafeBytes(of: d.seg) { out.segments = Array($0) }
        withUnsafeBytes(of: d.dot) { out.dots = $0.map { $0 != 0 } }
        withUnsafeBytes(of: d.comma) { out.commas = $0.map { $0 != 0 } }
        out.minus = d.minus != 0
        out.annunciatorBits = d.ann_bits
        var t = [CChar](repeating: 0, count: 48)
        _ = vc_display_text(&d, &t, t.count)
        out.text = String(cString: t)
        return out
    }

    public var displayText: String { lcd().text }

    public var stats: (arm: UInt64, nut: UInt64, simMs: UInt64, sleeps: UInt64) {
        var s = vc_stats()
        vc_get_stats(handle, &s)
        return (s.arm_instructions, s.nut_instructions, s.sim_ms, s.sleeps)
    }
}

/// A value copy of the shared C catalogue; data lives only in firmware_catalog.def.
public struct KnownFirmware: Equatable, Sendable {
    public let code: String
    public let displayName: String
    public let variants: [Int]
    public let layout: VoyagerCalculator.Memory16Layout
    public let perModeSlots: Bool
    public let switchMenu: Int
    public let switchKeys: [Int: Int]
    public let switchMethod: String
    public let notes: String
    public let sources: String
    public var modeNames: String { variants.map { CalculatorMachine.imageName($0, among: variants) }.joined(separator: " / ") }
    public func key(for variant: Int) -> Int? { switchKeys[variant] }
    init(_ p: vc_firmware_profile) {
        code = String(format: "%02X%02X", Int(p.checksum), Int(p.checksum))
        displayName = String(cString: p.display_name)
        let triple = Int(p.modes) & 16 != 0 && Int(p.modes) & 32 != 0
        if triple {
            variants = [(151, 16), (152, 4), (153, 32)].filter { Int(p.modes) & $0.1 != 0 }.map { $0.0 }
            switchKeys = Dictionary(uniqueKeysWithValues: [(151, Int(p.key150)), (152, Int(p.key152)), (153, Int(p.key160))].filter { $0.1 >= 0 })
        } else {
            variants = [(120, 1), (150, 2), (152, 4), (160, 8)].filter { Int(p.modes) & $0.1 != 0 }.map { $0.0 }
            switchKeys = Dictionary(uniqueKeysWithValues: [(120, Int(p.key120)), (150, Int(p.key150)), (152, Int(p.key152)), (160, Int(p.key160))].filter { $0.1 >= 0 })
        }
        layout = VoyagerCalculator.Memory16Layout(rawValue: Int(p.mem16_layout)) ?? .automatic
        perModeSlots = p.per_mode_slots != 0
        switchMenu = Int(p.switch_menu)
        switchMethod = String(cString: p.switch_method)
        notes = String(cString: p.notes)
        sources = String(cString: p.sources)
    }
}
