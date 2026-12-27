// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
//
// AppModel.swift - app state shared by the views and menus: firmware, the running
// calculator, view options (f/g label clicks, key click), keyboard skin, face style (photo / drawn), memory files.

import Foundation
import SwiftUI
import UniformTypeIdentifiers

enum SkinChoice: String, CaseIterable, Identifiable {
    case automatic, hp16c, hp15c, hp12c
    var id: String { rawValue }
    var title: String {
        switch self {
        case .automatic: return "Automatic (from firmware)"
        case .hp16c: return "16C"
        case .hp15c: return "15C"
        case .hp12c: return "12C"
        }
    }
    var model: CalculatorModel? {
        switch self {
        case .automatic: return nil
        case .hp16c: return .hp16c
        case .hp15c: return .hp15c
        case .hp12c: return .hp12c
        }
    }
}

/// How the calculator is drawn. Photo: the product photo with the live display drawn on
/// its empty LCD glass (landscape; iPhone portrait falls back to the stacked drawn face,
/// see CalculatorView). Drawn: our own vector drawing, every layout.
enum FaceStyle: String, CaseIterable, Identifiable {
    case photo, drawn
    var id: String { rawValue }
    var title: String { self == .photo ? "Photo" : "Drawn" }
}

enum FileTask { case firmware, memory, notes }

/// What the save panel is saving.
enum ExportKind: String { case memory, notes, pdf, text }

/// Something that needs the user's confirmation before it changes the calculator's memory or model.
enum PendingAction: Equatable, Identifiable {
    /// Switch the running calculator image. `keepsMemory` is true on the HP-16C Enhanced (E9E9).
    case switchModel(Int, keepsMemory: Bool)
    case memoryReset
    /// Load a checked 2 KB image (from a file or the real calculator) over the emulator's memory.
    case loadMemory(Data, source: String)
    /// The trial load did not look right; the user may still load it ("Load Anyway").
    case loadMemoryAnyway(Data, source: String, reason: String)
    /// The memory needs another image of this firmware (15.2 double memory): switch, then load.
    case switchThenLoad(Data, source: String, variant: Int, reason: String)
    /// Load an HP-15C application module (offering to back up current memory first).
    case activateModule(id: String, name: String)
    /// Reload the active module's fresh bundled memory file.
    case resetModuleMemory(name: String)
    var id: String {
        switch self {
        case .switchModel(let v, _): return "switch\(v)"
        case .memoryReset: return "reset"
        case .loadMemory(_, let src): return "load " + src
        case .loadMemoryAnyway(_, let src, _): return "load anyway " + src
        case .switchThenLoad(_, let src, let v, _): return "switch \(v) load " + src
        case .activateModule(let id, _): return "module " + id
        case .resetModuleMemory(let name): return "reset module " + name
        }
    }
    var title: String {
        switch self {
        case .switchModel(let v, _): return "Switch to the \(CalculatorMachine.variantName(v))?"
        case .memoryReset: return "Reset the calculator's memory?"
        case .loadMemory(_, let src): return "Load the memory from \(src)?"
        case .loadMemoryAnyway(_, let src, _): return "The memory from \(src) may not fit"
        case .switchThenLoad(_, let src, let v, _): return "The memory from \(src) is for the HP-\(CalculatorMachine.variantName(v))"
        case .activateModule(_, let name): return "Load \(name)?"
        case .resetModuleMemory(let name): return "Reset \(name) memory?"
        }
    }
    var message: String {
        switch self {
        case .switchModel(_, let keeps):
            return keeps
                ? "Each mode keeps its own memory (programs, registers and settings). Switching brings back the other mode's memory."
                : "Switching model clears the calculator's memory (programs, registers and settings), as on the calculator. You can save a backup first."
        case .memoryReset: return "ON + − clears all programs, registers and settings (Pr Error). You can save a backup first."
        case .loadMemory(_, let src): return "This replaces the emulator's memory (programs, registers and settings) with the one from \(src). You can save a backup of the emulator's memory first."
        case .loadMemoryAnyway(_, _, let reason): return reason + " You can load it anyway; save a backup of the emulator's memory first if you want to keep it."
        case .switchThenLoad(_, _, _, let reason): return reason
        case .activateModule(_, let name): return "Save a backup of current calculator memory before loading \(name)? Any changes you make while using the module are saved automatically when you exit it."
        case .resetModuleMemory: return "This replaces the module's current memory with the fresh supplied memory file. You can save a backup first."
        }
    }
    var backupTitle: String {
        switch self {
        case .activateModule: return "Save Backup & Load…"
        default: return "Save Backup First…"
        }
    }
    var confirmTitle: String {
        switch self {
        case .memoryReset: return "Reset Memory"
        case .switchModel: return "Switch Model"
        case .loadMemory: return "Load Memory"
        case .loadMemoryAnyway: return "Load Anyway"
        case .switchThenLoad(_, _, let v, _): return "Switch to \(CalculatorMachine.variantName(v)) and Load"
        case .activateModule: return "Load Without Backup"
        case .resetModuleMemory: return "Reset Module Memory"
        }
    }
}

#if os(macOS)
/// "Write to Calculator", after the calculator's own memory was read and backed up.
struct PendingWrite: Identifiable {
    let id = UUID()
    let memory: Data              // the emulator's memory, to be written
    let emulatorModel: String     // "HP-16C"
    let calculatorModels: [Int]   // variants the calculator's memory fits (empty: unknown)
    let backup: URL
    /// The emulator's memory only fits the 15C (15.2) mode (g MEM Error 10 on 15.0).
    var layoutNote = ""
    var needs152 = false
    var calculatorModel: String? {
        calculatorModels.first.map { "HP-" + (CalculatorMachine.variantName($0).components(separatedBy: " (").first ?? "") }
    }
    var matches: Bool { calculatorModel == emulatorModel }
    var title: String { "Write to the \(calculatorModel ?? "calculator")?" }
    var message: String {
        var m: String
        if let c = calculatorModel {
            m = matches ? "The connected \(c) gets the emulator's \(emulatorModel) memory (programs, registers and settings)."
                : "The connected calculator holds an \(c) memory, but the emulator runs an \(emulatorModel). The calculator will most likely show Pr Error and clear its memory."
        } else {
            m = "The connected calculator's memory does not look like a memory this firmware knows. It gets the emulator's \(emulatorModel) memory."
        }
        if needs152 {
            m += " This memory uses the HP-15C (15.2) double memory: set the calculator to 15C (15.2) mode first (turn it off, hold g and ENTER, press ON, 4, then the key under 15.2), or it will show Error 10."
        }
        return m + layoutNote + " Its current memory was saved to “\(backup.lastPathComponent)” in \(backup.deletingLastPathComponent().path)."
    }
}
#endif

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var snapshot = EngineSnapshot()
    @Published private(set) var isRunning = false
    @Published private(set) var isStarting = false
    @Published private(set) var firmwareName: String?
    private(set) var currentFirmwareData: Data?
    @Published private(set) var firmwareInfo = ""
    @Published private(set) var firmwareDisplayName = ""
    @Published private(set) var firmwareProfileDetails = ""
    @Published private(set) var keepsModeMemory = false
    @Published private(set) var firmwareChecksum: String?
    @Published private(set) var family: CalculatorFamily = .none
    /// What the loaded firmware supports (HP's original 12C: keys and display only, 0.6.6).
    @Published private(set) var capabilities: FirmwareCapabilities = .all
    @Published private(set) var pressedKeys: Set<Int> = []
    /// Keys latched down by ⌘-click / right-click (Mac) or a long press (iOS).
    @Published private(set) var latchedKeys: Set<Int> = []
    /// Calculator images in the firmware (120 / 150 / 152 / 160): the Model menu.
    @Published private(set) var images: [Int] = []
    @Published private(set) var isSwitchingModel = false
    /// Waiting for a model-switch or memory-change confirmation.
    @Published var pendingAction: PendingAction?
    @Published var memoryImportStatus: String?
    @Published private var memoryImportUndo: (data: Data, variant: Int, firmware: String, doc: ProgramDocument, docURL: URL?, file: String?)?
    var canUndoMemoryImport: Bool { memoryImportUndo.map { $0.firmware == firmwareID && $0.variant == runningVariant } ?? false }
    @Published var inspector16Layout: VoyagerCalculator.Memory16Layout = .automatic
    /// The current USB protocol has no firmware-version query. Confirm from the physical self-test.
    @Published var connected16Layout: VoyagerCalculator.Memory16Layout = .automatic
    var active16Layout: VoyagerCalculator.Memory16Layout {
        engine?.performAndWait { $0.calc.firmwareMemory16Layout } ?? .automatic
    }
    /// 0.7.7: an explicit choice in Model ▸ 16C inspector layout is the user's statement of the running
    /// firmware's pool, so it wins over the ROM-detected layout as the memory-import (and write source) target.
    /// 0.7.7: only stock and 206 slots; an unsupported pool stays unsupported whatever is chosen.
    var memory16Target: VoyagerCalculator.Memory16Layout {
        let active = active16Layout
        if active == .unsupported { return .unsupported }
        return inspector16Layout.isSupported ? inspector16Layout : active
    }
    func chooseInspectorLayout(_ l: VoyagerCalculator.Memory16Layout) {
        inspector16Layout = l
        engine?.send(.perform { m in m.calc.setMemory16Layout(l) })
    }
    func undoMemoryImport() {
        guard let previous = memoryImportUndo, canUndoMemoryImport else { return }
        engine?.send(.loadMemory(previous.data) { [weak self] err in
            if let err { self?.errorMessage = (err as? LocalizedError)?.errorDescription ?? "\(err)" }
            else {
                self?.programDoc = previous.doc
                self?.programDocURL = previous.docURL
                self?.memoryFileName = previous.file
                self?.memoryImportUndo = nil
                self?.memoryImportStatus = "Previous emulator memory restored. Original import file unchanged."
            }
        })
    }

    @Published var errorMessage: String?
    @Published var notice: String?
    @Published var importTask: FileTask = .firmware
    /// The two HP 15C Simulator fonts of the documentation PDF: part of the app bundle since 0.6.7 (always used).
    let docFontStore = DocFontStore()
    @Published var showImporter = false
    @Published var exportDocument: MemoryFile?
    /// The save panel's file type and what it is for (memory file, notes, PDF, text).
    @Published var exportType: UTType = .voyager16c
    var exportKind: ExportKind = .memory

    // MARK: program documentation (0.5.6)
    /// The notes for the program in the calculator (sidecar .voyagerdoc), kept between launches.
    @Published var programDoc = ProgramDocument() {
        didSet { if programDoc != oldValue { storeProgramDoc() } }
    }
    /// Where the notes were last opened from / saved to.
    @Published var programDocURL: URL?
    @Published var showProgramInfo = false
    /// The program as of opening Program Info (for its label / register / flag tables).
    @Published var docLines: [ProgramLine] = []
    /// The step whose comment is being edited (double-click in the listing).
    @Published var editingCommentStep: Int?
    @Published var paper: PDFPaper = PDFPaper(rawValue: UserDefaults.standard.string(forKey: "pdfPaper") ?? "") ?? .a4 {
        didSet { UserDefaults.standard.set(paper.rawValue, forKey: "pdfPaper") }
    }
    /// The memory file last opened ("FinancePac.15c"): the document's title and file names.
    @Published var memoryFileName: String?
    /// Notes found next to a memory file being opened, used once it is loaded.
    var pendingSidecar: (doc: ProgramDocument, url: URL)?
    var lastProgramKeys: [String] = []
    /// The last HP-15C Simulator program file imported (0.7.2): its USER-mode "u" markers and notes the program
    /// document has no place for go back out with File ▸ Export Program (.15c)… while the program is unchanged.
    var importedManzProgram: Manz15CProgram?
    /// File ▸ Import Program (.15c)… is keying a program in.
    @Published var isImportingProgram = false
    // 0.7.8: program editing (ProgramEditing.swift): the selected steps, an edit being keyed in, Undo / Redo (20 levels)
    // and the Paste Program Text sheet.
    @Published var programSelection: ClosedRange<Int>?
    @Published var isEditingProgram = false
    @Published var programUndo: [ProgramEditRecord] = []
    @Published var programRedo: [ProgramEditRecord] = []
    @Published var pasteRequest: PasteProgramRequest?
    var memoryFileNameCandidate: String?
    /// Last file name chosen per kind of export (0.6.5).
    var exportNames = ExportNameMemory()
    /// The save panel's name for the export in progress: what was chosen last time for this kind, else `name`.
    func exportNameOverrideForDocs(_ name: String) { exportNameOverride = exportNames.name(for: exportKind.rawValue, default: name) }
    @Published var showAbout = false
    #if os(macOS)
    /// What the USB link is doing ("Reading the calculator…"), nil when idle.
    @Published private(set) var linkStatus: String?
    @Published var pendingWrite: PendingWrite?
    #if os(macOS)
    @Published var firmwareWizardMode: FirmwareWizardMode?
    func openFirmwareWizard(_ mode: FirmwareWizardMode) { firmwareWizardMode = mode }
    #endif
    private let linkQueue = DispatchQueue(label: "VoyagerCalc.usb", qos: .userInitiated)
    private var linkTicket = 0
    #endif
    /// File name offered by the save panel (the calculator's backup has its own).
    private var exportNameOverride: String?
    /// Registers and program panel (inspector). The engine only reads them while it is shown.
    /// Set by WindowFitter (Mac): moves the window into the calculator's shape for the flyout's new state, called just BEFORE
    /// `showInspector` changes so that the window and the flyout change in the same step (0.6.9, no bounce).
    var windowFitHook: ((Bool) -> Void)?

    @Published var showInspector = UserDefaults.standard.bool(forKey: "showInspector") {
        willSet { if newValue != showInspector { windowFitHook?(newValue && hasInspector) } }
        didSet { UserDefaults.standard.set(showInspector, forKey: "showInspector"); engine?.send(.setInspector(showInspector && hasInspector)) }
    }
    @Published var inspection: InspectorSnapshot?

    /// View ▸ Click f/g Labels (0.7.1, on by default as in the Qt app): a click on a gold / blue legend presses f / g and the key.
    /// Off: the whole key area (legends included) is the key itself.
    /// Active HP-15C application module (overlay + dedicated RAM slot), nil = standard HP-15C.
    @Published var activeModule: CalcModule? = nil
    @Published var availableModules: [CalcModule] = ModuleStore.discover(model: 15)
    var isModulesAvailable: Bool { isRunning && hasMemoryFiles && model.id == 15 && !isSwitchingModel }

    @Published var legendClicks: Bool = UserDefaults.standard.object(forKey: AppModel.legendClicksKey) as? Bool ?? true {
        didSet { UserDefaults.standard.set(legendClicks, forKey: AppModel.legendClicksKey) }
    }
    static let legendClicksKey = AppModelKeys.legendClicks
    /// View ▸ Key Click Sound (0.7.1, off by default): the same synthesised deep click as the Qt app.
    @Published var keyClickSound: Bool = UserDefaults.standard.bool(forKey: AppModel.keyClickKey) {
        didSet { UserDefaults.standard.set(keyClickSound, forKey: AppModel.keyClickKey) }
    }
    static let keyClickKey = AppModelKeys.keyClickSound
    /// The HP-15C Matrix Editor window is open (Mac).
    @Published var showMatrixEditor = false
    @Published var skin: SkinChoice = SkinChoice(rawValue: UserDefaults.standard.string(forKey: "skin") ?? "") ?? .automatic {
        didSet { UserDefaults.standard.set(skin.rawValue, forKey: "skin") }
    }

    @Published var faceStyle: FaceStyle = FaceStyle(rawValue: UserDefaults.standard.string(forKey: "faceStyle") ?? "") ?? .photo {
        didSet { UserDefaults.standard.set(faceStyle.rawValue, forKey: "faceStyle") }
    }

    let keyRouter = HardwareKeyRouter()
    private let firmwareStore = FirmwareStore()
    private let stateStore = StateStore()
    /// Keep the calculator memory between launches (off in tests).
    var persistState = true
    private(set) var engine: CalculatorEngine?
    private var latch = KeyLatch()
    /// 0.7.9: per-model memory kept by the app for firmware whose own switch clears memory (badge click).
    private var modeMemory: [Int: Data] = [:]
    private(set) var firmwareID = ""
    /// Run after the backup offered by the confirmation was saved.
    private var afterExport: PendingAction?

    init() {
        keyRouter.model = { [unowned self] in self.model }
        keyRouter.press = { [unowned self] in self.press($0) }
        keyRouter.pressShifted = { [unowned self] in self.press($1, part: $0 == CalculatorMachine.keyF ? .fLabel : .gLabel, fromKeyboard: true) }
        keyRouter.release = { [unowned self] in self.release($0) }
        configureMatrixEditor()
    }

    // MARK: HP-15C Matrix Editor (0.7.1)

    let matrixEditor = MatrixEditorModel()

    /// The editor works on a running HP-15C (15.0 or 15.2) with memory access.
    var isMatrixEditorAvailable: Bool {
        isRunning && hasMemoryFiles && hasInspector && snapshot.model == 15 && !isSwitchingModel
    }

    private func configureMatrixEditor() {
        var h = MatrixEditorModel.Hooks()
        h.fetch = { [weak self] in
            guard let self, let e = self.engine, self.isRunning else { return nil }
            let got = e.performAndWait { m -> (image: Data, variant: Int)? in
                guard m.model == 15, let d = try? m.rawMemory() else { return nil }
                return (d, m.variant)
            }
            guard let r = got ?? nil, r.image.count == VoyagerCalculator.memorySize, CalculatorMachine.is15CVariant(r.variant) else { return nil }
            return r
        }
        h.apply = { [weak self] m, r, c, raw, done in
            guard let self, let e = self.engine else { return done("The calculator is not running.") }
            e.send(.perform { mc in
                var err: String?
                do { try mc.writeMatrix15(m, rows: r, cols: c, raw: raw) }
                catch { err = (error as? LocalizedError)?.errorDescription ?? "\(error)" }
                DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated {
                    if err == nil, let self, self.persistState { self.saveStateNow(turnBackOn: true) }   // kept across a restart, like a loaded file
                    done(err)
                } }
            })
        }
        #if os(macOS)
        h.clipboardText = { NSPasteboard.general.string(forType: .string) ?? "" }
        h.copyText = { t in NSPasteboard.general.clearContents(); NSPasteboard.general.setString(t, forType: .string) }
        #else
        h.clipboardText = { UIPasteboard.general.string ?? "" }
        h.copyText = { UIPasteboard.general.string = $0 }
        #endif
        matrixEditor.hooks = h
    }

    /// Calculator ▸ Matrix Editor… (and Edit ▸ Paste Matrix…): true when the window should open (it is a 15C).
    @discardableResult
    func prepareMatrixEditor(paste: Bool = false) -> Bool {
        guard isRunning, hasMemoryFiles else { return false }
        guard snapshot.model == 15 else {
            errorMessage = "The Matrix Editor is for the HP-15C. Switch the model to the 15C first."
            return false
        }
        matrixEditor.setAvailable(true)            // reloads the selected matrix from the emulator's memory
        if paste { matrixEditor.wantsPaste = true }
        return true
    }

    /// The face shown: follows the running ROM unless the user picked one.
    var model: CalculatorModel { skin.model ?? CalculatorModel.with(id: snapshot.model) }

    /// Width / height of the face being shown in landscape (Mac window aspect).
    var faceAspect: CGFloat {
        if faceStyle == .photo, let face = model.photoFace { return face.aspect }
        return 1.62
    }

    var familyDescription: String {
        switch family {
        case .multi: return "multi firmware (12C / 15C / 16C)"
        case .hp15c: return "15C firmware"
        case .hp16c: return "16C firmware"
        case .hp12c: return "12C firmware"
        case .stock: return "HP's original 12C firmware (keys and display only)"
        case .none: return "no firmware"
        }
    }

    /// HP's original 12C firmware is running (0.6.6): the calculator works, the CE-only features do not.
    var isStock: Bool { family == .stock }
    var hasInspector: Bool { capabilities.contains(.inspect) }
    var hasMemoryFiles: Bool { capabilities.contains(.memory) }
    /// The Registers & Program panel is shown: asked for, and the firmware has something to show.
    var inspectorVisible: Bool { showInspector && hasInspector }

    /// Why a CE-only feature is greyed out, in plain words (menus, the inspector panel, About).
    static let stockLimits = "HP's original 12C firmware runs the keyboard and display only. These need the CE firmware's memory layout and are not available with it: Registers & Program, Open / Save Memory File, Program Info and documentation, the USB transfer of the calculator's memory to and from the emulator, the model switch, and keeping the calculator's memory between launches (it starts clear each time)."
    func stockUnavailable(_ what: String) {
        errorMessage = "\(what) is not available with HP's original 12C firmware. " + Self.stockLimits
    }

    var exportFilename: String { exportNameOverride ?? "Calculator memory" }
    private var firmwareData = Data()

    // MARK: launch / firmware

    func launch() {
        guard engine == nil, !isStarting else { return }
        if let fw = firmwareStore.load() { start(fw, restoring: stateStore.load(firmwareID: SHA256Hex.of(fw.data))) }
    }

    func chooseFirmware() { importTask = .firmware; showImporter = true }

    func firmwarePicked(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let e): errorMessage = e.localizedDescription
        case .success(let url):
            do {
                let fw = try firmwareStore.read(url)
                let probe = VoyagerCalculator()
                try probe.loadFirmware(fw.data)          // check before remembering
                try firmwareStore.remember(url, firmware: fw)
                saveStateNow()
                start(fw, restoring: stateStore.load(firmwareID: SHA256Hex.of(fw.data)))
            } catch {
                errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    var currentFirmwareForFlash: (name: String, data: Data)? {
        if let name = firmwareName, let data = currentFirmwareData, !data.isEmpty { return (name, data) }
        if let stored = firmwareStore.load(), !stored.data.isEmpty { return (stored.name, stored.data) }
        return nil
    }

    private func start(_ fw: StoredFirmware, restoring saved: SavedState?) {
        currentFirmwareData = fw.data
        stopEngine()
        isStarting = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let machine = CalculatorMachine()
            let outcome: Result<String?, Error> = Result {
                try machine.loadFirmware(fw.data)
                return try machine.boot(restoring: saved)
            }
            DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated {
                guard let self else { return }
                self.isStarting = false
                switch outcome {
                case .failure(let e):
                    self.errorMessage = (e as? LocalizedError)?.errorDescription ?? e.localizedDescription
                case .success(let note):
                    self.notice = note
                    self.attach(machine, firmwareName: fw.name)
                    if machine.family == .stock { self.noticeStockOnce(machine.firmwareID) }
                }
            } }
        }
    }

    /// The first time a given HP original firmware runs: say plainly what does not work with it (0.6.6).
    private func noticeStockOnce(_ id: String) {
        let key = "stockNoticeSeen-" + id
        guard persistState, !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        let extra = notice.map { $0 + "\n\n" } ?? ""
        notice = extra + "This is HP's original 12C firmware. The calculator runs, with the keyboard and the display.\n\n" + Self.stockLimits
    }

    /// Run a booted machine: engine thread, snapshots, inspector. (Also used by the tests.)
    func attach(_ machine: CalculatorMachine, firmwareName: String) {
        stopEngine()
        self.firmwareName = firmwareName
        firmwareInfo = machine.calc.firmwareInfo
        firmwareDisplayName = machine.calc.firmwareIdentification
        firmwareProfileDetails = machine.calc.firmwareProfileDetails
        keepsModeMemory = machine.keepsMemoryOnModelSwitch
        firmwareChecksum = machine.calc.firmwareChecksum
        family = machine.family
        capabilities = machine.capabilities
        images = machine.images
        let previousFirmwareID = firmwareID
        firmwareID = machine.firmwareID
        inspector16Layout = .automatic
        memoryImportStatus = nil
        memoryImportUndo = nil
        firmwareData = machine.firmwareData
        if !previousFirmwareID.isEmpty, previousFirmwareID != firmwareID {
            clearAllNotes(forgetStored: true)          // another firmware (0.6.9): its notes belong to a program that is gone
        } else {
            loadStoredProgramDoc()
        }
        let e = CalculatorEngine(machine: machine)
        e.onSnapshot = { [weak self] s in self?.snapshot = s }
        e.onFault = { [weak self] msg in self?.errorMessage = msg }
        e.onInspector = { [weak self] s in self?.inspection = s; self?.programChanged(s) }
        e.send(.setInspector(showInspector && machine.capabilities.contains(.inspect)))
        engine = e
        e.start()
        isRunning = true
    }

    func stopEngine() {
        engine?.stop()
        engine = nil
        isRunning = false
        pressedKeys = []
        latchedKeys = []; latch = KeyLatch()
        inspection = nil
        modeMemory = [:]
        activeModule = nil
    }

    /// Turn the calculator off and keep its memory for the next launch (blocking, short).
    func saveStateNow(turnBackOn: Bool = false) {
        guard let e = engine, hasMemoryFiles else { return }      // HP's original firmware: no memory image to keep
        if let mod = activeModule {
            if let mem = e.performAndWait(timeout: 3, { m in try? m.memory(turnBackOn: turnBackOn) }), let data = mem {
                if persistState { ModuleStateStore.save(firmwareID: firmwareID, moduleID: mod.id, memory: data) }
            }
            return
        }
        if let r = e.performAndWait(timeout: 3, { m in try? m.savedState(turnBackOn: turnBackOn) }), let s = r {
            if persistState { stateStore.save(s) }
        }
    }

    // MARK: HP-15C Modules

    func refreshModules() {
        availableModules = ModuleStore.discover(model: 15)
    }

    func activateModule(_ id: String) {
        guard engine != nil, isModulesAvailable else { return }
        if activeModule?.id == id { return }
        refreshModules()
        guard let found = availableModules.first(where: { $0.id == id }) else {
            errorMessage = "Module “\(id)” was not found."
            return
        }
        pendingAction = .activateModule(id: found.id, name: found.name)
    }

    private func performActivateModule(_ id: String) {
        guard let e = engine, isModulesAvailable else { return }
        if activeModule?.id == id { return }
        refreshModules()
        guard let found = availableModules.first(where: { $0.id == id }) else {
            errorMessage = "Module “\(id)” was not found."
            return
        }
        let targetMem: Data
        if let saved = ModuleStateStore.load(firmwareID: firmwareID, moduleID: found.id) {
            targetMem = saved
        } else {
            do { targetMem = try found.loadBaseMemory() }
            catch { errorMessage = error.localizedDescription; return }
        }
        // Preserve current RAM (normal HP-15C or previous module) before switching
        saveStateNow(turnBackOn: true)
        e.send(.loadMemory(targetMem) { [weak self] err in
            guard let self else { return }
            if let err { self.errorMessage = "Could not load module “\(found.name)”: \(err.localizedDescription)"; return }
            self.activeModule = found
            if self.persistState { ModuleStateStore.save(firmwareID: self.firmwareID, moduleID: found.id, memory: targetMem) }
        })
    }

    func deactivateModule(restoreNormal: Bool = true) {
        guard let mod = activeModule else { return }
        if let e = engine, hasMemoryFiles {
            if let mem = e.performAndWait(timeout: 3, { m in try? m.memory(turnBackOn: true) }), let data = mem {
                if persistState { ModuleStateStore.save(firmwareID: firmwareID, moduleID: mod.id, memory: data) }
            }
        }
        activeModule = nil
        if restoreNormal, let e = engine, hasMemoryFiles, model.id == 15,
           let saved = stateStore.load(firmwareID: firmwareID), saved.memory.count == 2048 {
            e.send(.loadMemory(saved.memory) { _ in })
        }
    }

    func resetModuleMemory() {
        guard let mod = activeModule, engine != nil, hasMemoryFiles else { return }
        pendingAction = .resetModuleMemory(name: mod.name)
    }

    private func performResetModuleMemory() {
        guard let mod = activeModule, let e = engine, hasMemoryFiles else { return }
        do {
            let base = try mod.loadBaseMemory()
            e.send(.loadMemory(base) { [weak self] err in
                guard let self else { return }
                if let err { self.errorMessage = "Could not reset module memory: \(err.localizedDescription)"; return }
                ModuleStateStore.clear(firmwareID: self.firmwareID, moduleID: mod.id)
                if self.persistState { ModuleStateStore.save(firmwareID: self.firmwareID, moduleID: mod.id, memory: base) }
            })
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func openModuleManual() {
        guard let url = activeModule?.manualURL else { return }
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #endif
    }

    func openModulesFolder() {
        let dir = ModuleStore.userModulesURL
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        #if os(macOS)
        NSWorkspace.shared.open(dir)
        #endif
    }

    func resumeAfterBackground() {
        engine?.send(.perform { m in try? m.powerOn() })
    }

    // MARK: keys

    func press(_ code: Int) {
        guard engine != nil else { return }
        clickSound()
        apply(latch.press(code))
    }

    /// Key Click Sound (0.7.1): one click per key press, never blocking.
    private func clickSound() { if keyClickSound { KeyClick.play() } }

    /// 0.7.4: an inspector context-menu command (GTO nnn, RCL / STO ... on a register), keyed as the keystrokes.
    func performKeys(_ keys: [Int]) {
        guard let e = engine, !keys.isEmpty, !isSwitchingModel else { return }
        apply(latch.unlatchAll())
        e.send(.perform { m in try? m.perform(keys: keys) })
    }

    /// View ▸ Show Calculator Back (⌘B): HP-15C and HP-16C.
    var canShowCalculatorBack: Bool { isRunning && !isSwitchingModel && CalculatorBackView.imageName(model: snapshot.model) != nil }

    func release(_ code: Int) {
        apply(latch.release(code))
    }

    /// A press on one part of a key: its gold legend = f then the key, its blue legend = g then
    /// the key, the cap = the key. Latched keys (a latched f or g too) are let go first; a
    /// pending shift is replaced, never doubled (CalculatorMachine.pressShifted).
    /// With Click f/g Labels off (View menu), a click on a legend is a click on the key; keyboard shortcuts for shifted
    /// functions (`fromKeyboard`) always press the shift.
    func press(_ code: Int, part: KeyPart, fromKeyboard: Bool = false) {
        guard engine != nil else { return }
        let prgmMode = snapshot.lcd.annunciators(for: model).contains { $0.label == "PRGM" }
        if !fromKeyboard, let mod = activeModule, mod.model == model.id, !prgmMode, let ov = mod.keyOverride(code) {
            let action = (part == .fLabel) ? ov.yellowAction : (part == .gLabel) ? ov.blueAction : []
            if !action.isEmpty {
                clickSound()
                performKeys(action)
                return
            }
        }
        guard legendClicks || fromKeyboard, let k = model.key(code: code), let shift = k.shift(for: part) else { return press(code) }
        clickSound()
        apply(latch.unlatchAll())
        pressedKeys.insert(shown(code))
        engine?.send(.pressShifted(shift: shift, code: code))
    }

    /// ⌘-click / right-click: latch the key down (highlighted), or let all latched keys go.
    func toggleLatch(_ code: Int) {
        guard engine != nil else { return }
        apply(latch.toggle(code))
    }

    /// iOS long press: the key the finger holds stays down when it lifts.
    func holdBecameLatch(_ code: Int) {
        apply(latch.holdBecameLatch(code))
    }

    func releaseLatchedKeys() { apply(latch.unlatchAll()) }

    private func shown(_ code: Int) -> Int { code == 35 ? 25 : code }

    private func apply(_ actions: [KeyLatch.Action]) {
        for a in actions {
            switch a {
            case .press(let k): pressedKeys.insert(shown(k)); engine?.send(.press(k))
            case .release(let k): pressedKeys.remove(shown(k)); engine?.send(.release(k))
            case .releaseLater(let ks):
                ks.forEach { pressedKeys.remove(shown($0)) }
                engine?.send(.releaseLater(ks, afterMs: KeyLatch.releaseDelayMs))
            }
        }
        latchedKeys = Set(latch.latched.map(shown))
    }

    /// How many times the menu / click path pressed ON (tests: Esc must never press it twice).
    private(set) var powerToggleCount = 0

    func togglePower() {
        powerToggleCount += 1
        press(CalculatorMachine.keyON); release(CalculatorMachine.keyON)
    }

    /// The Calculator menu's "ON / OFF" item (it shows Esc as its shortcut). Esc itself is handled in ONE place, the key router
    /// (HardwareKeyboard's local monitor, which sees the key first, keeps ON held while the key is down so chords like ON + - work);
    /// when the same key reaches the menu (a sheet or text field was in front, so the monitor let it pass) the menu must not press ON a
    /// second time. Only a click on the menu item acts.
    func powerMenuAction(fromKeyboard: Bool) {
        guard !fromKeyboard else { return }
        togglePower()
    }

    #if os(macOS)
    /// True when the menu item's action was started by a key event (its shortcut) rather than a click.
    static var menuActionIsFromKeyboard: Bool {
        guard let t = NSApp.currentEvent?.type else { return false }
        return t == .keyDown || t == .keyUp
    }
    #else
    static var menuActionIsFromKeyboard: Bool { false }
    #endif

    /// g-ENTER-ON: the calculator's service menu (checksum, speed, model switch).
    func serviceMenu() { perform(.serviceMenu) }

    /// A Keys menu chord. ON + − asks first (it clears the memory).
    func perform(_ chord: KeyChord) {
        guard engine != nil else { return }
        if chord.needsConfirmation { pendingAction = .memoryReset; return }
        releaseLatchedKeys()
        engine?.send(.chord(chord))
    }

    // MARK: model chooser

    /// Variant running now (120 / 150 / 152 / 160).
    var runningVariant: Int { snapshot.variant }
    var canSwitchModel: Bool { images.count > 1 && isRunning && !isSwitchingModel }

    func confirmationTitle(for action: PendingAction) -> String {
        switch action {
        case .switchModel(let v, _): return "Switch to the \(CalculatorMachine.imageName(v, among: images))?"
        case .switchThenLoad(_, let src, let v, _): return "The memory from \(src) is for the \(CalculatorMachine.imageName(v, among: images))"
        default: return action.title
        }
    }
    func confirmationConfirmTitle(for action: PendingAction) -> String {
        if case .switchThenLoad(_, _, let v, _) = action {
            return "Switch to \(CalculatorMachine.imageName(v, among: images)) and Load"
        }
        return action.confirmTitle
    }

    /// Model menu: ask first, because switching clears the memory.
    func chooseModel(_ v: Int) {
        if isStock { return stockUnavailable("Switching the model") }
        guard canSwitchModel, images.contains(v) else { return }
        pendingAction = .switchModel(v, keepsMemory: keepsModeMemory)
    }

    /// 0.7.9: a click on the 12/15/16 badge: the next calculator image of the firmware (12 > 15 > 16 > 12, as in the Model
    /// menu), at once with no dialog. Each model keeps its own memory: with a firmware that keeps a memory slot per mode
    /// that is the firmware's own; otherwise (the switch would clear memory) the app puts the model's last memory back.
    func cycleModel() {
        if isStock { return stockUnavailable("Switching the model") }
        guard canSwitchModel, let next = AppModel.nextImage(after: runningVariant, in: images) else { return }
        var incoming: Data? = nil
        if !keepsModeMemory && hasMemoryFiles {
            if let cur = engine?.performAndWait({ m in Result { try m.memory() } }), let img = try? cur.get() { modeMemory[runningVariant] = img }
            incoming = modeMemory[next]
        }
        switchModel(to: next) { [weak self] in
            guard let self, let img = incoming else { return }
            self.engine?.send(.loadMemory(img) { [weak self] err in
                if let err { self?.errorMessage = (err as? LocalizedError)?.errorDescription ?? "\(err)" }
                else if let self, self.persistState { self.saveStateNow(turnBackOn: true) }
            })
        }
    }

    /// The image after `v` in firmware order, wrapping round; nil with fewer than two images.
    nonisolated static func nextImage(after v: Int, in images: [Int]) -> Int? {
        guard images.count > 1 else { return nil }
        guard let i = images.firstIndex(of: v) else { return images.first }
        return images[(i + 1) % images.count]
    }

    /// The confirmation's "Save Backup First…" / "Save Backup & Load…": save a memory file, then go on.
    func backupThenConfirm(_ a: PendingAction) {
        pendingAction = nil
        afterExport = a
        switch a {
        case .activateModule, .resetModuleMemory:
            let fmt = DateFormatter()
            fmt.locale = Locale(identifier: "en_US_POSIX")
            fmt.dateFormat = "yyyy-MM-dd"
            saveMemory(suggestedBaseName: "HP-15C-Backup-\(fmt.string(from: Date()))")
        default:
            saveMemory()
        }
    }

    func confirm(_ a: PendingAction) {
        pendingAction = nil
        switch a {
        case .memoryReset:
            releaseLatchedKeys()
            clearAllNotes(forgetStored: true)          // 0.6.9: a reset clears the notes too (comments, orphans, title, author, description)
            engine?.send(.chord(.memoryReset))
        case .switchModel(let v, _):
            switchModel(to: v)
        case .loadMemory(let data, _), .loadMemoryAnyway(let data, _, _):
            do {
                guard let saved = engine?.performAndWait({ m in Result { try m.memory() } }) else {
                    throw CalculatorError.argument("The emulator did not provide an undo backup in time.")
                }
                let old = try saved.get()
                memoryImportUndo = (old, runningVariant, firmwareID, programDoc, programDocURL, memoryFileName)
            } catch {
                errorMessage = "Could not retain an undo backup; nothing was loaded: \(error)"
                return
            }
            engine?.send(.loadMemory(data) { [weak self] err in
                if let err { self?.errorMessage = (err as? LocalizedError)?.errorDescription ?? "\(err)" }
                else {
                    self?.memoryLoaded()
                    if self?.memoryImportStatus == nil { self?.memoryImportStatus = "Memory loaded. Undo Load restores the previous emulator memory." }
                }
            })
        case .switchThenLoad(let data, _, let v, _):
            switchModel(to: v) { [weak self] in self?.confirm(.loadMemory(data, source: "")) }
        case .activateModule(let id, _):
            performActivateModule(id)
        case .resetModuleMemory:
            performResetModuleMemory()
        }
    }

    /// Run the calculator's own switch (off, g-ENTER-ON, 4, key under the label) and check it.
    /// The face, keys and inspector follow the new model as soon as the engine sees it.
    func switchModel(to v: Int, then next: (@MainActor () -> Void)? = nil) {
        guard let e = engine else { return }
        if activeModule != nil { deactivateModule(restoreNormal: true) }
        releaseLatchedKeys()
        isSwitchingModel = true
        if skin != .automatic { skin = .automatic }      // show the chosen model's own face
        e.send(.switchModel(v) { [weak self] r in
            guard let self else { return }
            self.isSwitchingModel = false
            switch r {
            case .success:
                // Multi / 3-ROM clear memory on switch, so notes go too. Enhanced (E9E9) keeps
                // each mode's memory; leave notes alone (they follow the emulator's live image).
                if !self.keepsModeMemory {
                    self.clearAllNotes(forgetStored: true)
                }
                if self.persistState { self.saveStateNow(turnBackOn: true) }   // remembered for this firmware
                next?()
            case .failure(let err):
                self.errorMessage = (err as? LocalizedError)?.errorDescription ?? "\(err)"
            }
        })
    }

    // MARK: memory files

    func openMemory() {
        guard hasMemoryFiles else { return stockUnavailable("Opening a memory file") }
        importTask = .memory; showImporter = true
    }

    func memoryPicked(_ result: Result<URL, Error>) {
        guard hasMemoryFiles else { return stockUnavailable("Opening a memory file") }     // also a .16c opened from Finder
        switch result {
        case .failure(let e): errorMessage = e.localizedDescription
        case .success(let url):
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                // by content, never by the ending (0.6.9): any 2048-byte file opens; a text program gets its own message
                if let problem = MemoryFileNames.problem(with: data, name: url.lastPathComponent) { errorMessage = problem; return }
                findSidecar(for: url)
                let hint = MemoryFileNames.modelHint(forExtension: url.pathExtension)
                let note = hint.flatMap { $0 != model.id ? "“\(url.lastPathComponent)” was saved from a \($0)C; the calculator now runs as a \(model.name)." : nil }
                offerMemory(data, source: "“\(url.lastPathComponent)”", note: note)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    /// The firmware-layout check, then the confirmation with "Save Backup First…": a 2 KB image
    /// is tried in a scratch calculator on the same firmware and model first (the firmware
    /// checks it at ON and shows Pr Error when it is another model's memory or not valid).
    func offerMemory(_ data: Data, source: String, note: String? = nil, explicitLayout: VoyagerCalculator.Memory16Layout? = nil) {
        let firmwareLayout = active16Layout, target = memory16Target
        let overridden = target != firmwareLayout
        if runningVariant == 160 && target == .unsupported {
            errorMessage = "This firmware's 16C memory is neither stock nor 206 slots, the only layouts VoyagerCalc supports. Host memory loading is off for it; keep a raw backup and update the calculator to EAEA, C9C9 or ECEC. Nothing was loaded."
            return
        }
        if runningVariant == 160 && target == .undetermined {
            errorMessage = "This extended-memory firmware is not a known build, so its 16C layout was not guessed. Choose Stock (29 slots) or 206 slots in Model ▸ 16C inspector layout, then open the file again. Nothing was loaded."
            return
        }
        let fw = firmwareData, v = runningVariant, imgs = images, name = "HP-" + model.name
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var data = data, source = source
            var importNote: String?
            if v == 160, data.count == VoyagerCalculator.memorySize {
                do {
                    let prepared = try VoyagerCalculator.prepareMemory16(data, target: target, knownSource: explicitLayout)
                    data = prepared.data; importNote = prepared.note
                    if overridden { importNote = prepared.note + " Target: \(target.slots) slots, as chosen in Model ▸ 16C inspector layout." }
                    if prepared.converted {
                        let from = prepared.ambiguous ? "compatible raw layouts" : String(prepared.source.slots)
                        source += " (converted \(from) → \(target.slots); original file unchanged)"
                    }
                } catch {
                    DispatchQueue.main.async { [weak self] in self?.errorMessage = (error as? LocalizedError)?.errorDescription ?? "\(error)" }
                    return
                }
            }
            let verdict = CalculatorMachine.checkMemory(data, firmware: fw, variant: v)
            let fitsOther = verdict.fits ? [] : CalculatorMachine.identifyMemory(data, firmware: fw, among: imgs.filter { $0 != v })
            let img = data, src = source, status = importNote
            DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated {
                guard let self else { return }
                self.memoryImportStatus = status
                switch verdict {
                case .fits:
                    _ = note        // the check passed, so a file-name hint is moot (and two alerts would clash)
                    self.pendingAction = .loadMemory(img, source: src)
                case .needsMoreMemory:
                    let m = "It uses more registers than the \(name) mode this firmware is running has (g MEM gives Error 10, and DIM (i) cannot fix it). It is a memory from the HP-15C (15.2) double-memory mode."
                    if let o = fitsOther.first {
                        self.pendingAction = .switchThenLoad(img, source: src, variant: o, reason: m + " Switch the model first (this clears the emulator's memory), then load it.")
                    } else {
                        self.pendingAction = .loadMemoryAnyway(img, source: src, reason: m)
                    }
                case .wrongSize(let n):
                    self.errorMessage = "The memory from \(src) is \(n) bytes; a calculator memory is 2048 bytes. Nothing was loaded."
                case .rejected, .unreadable, .changed:
                    var m = "In a trial load on this firmware's \(name)"
                    switch verdict {
                    case .rejected: m += ", the calculator showed Pr Error with it (its memory would be cleared)."
                    case .changed(let n): m += ", the calculator started but changed \(n) bytes of the registers / program area (it may have cleared them)."
                    default: m += ", the calculator did not show anything after ON."
                    }
                    if let o = fitsOther.first { m += " It fits the HP-\(CalculatorMachine.variantName(o)): choose that in the Model menu, then try again." }
                    else { m += " It may be from another model or firmware." }
                    self.pendingAction = .loadMemoryAnyway(img, source: src, reason: m)
                }
            } }
        }
    }

    func saveMemory(suggestedBaseName: String? = nil) {
        guard hasMemoryFiles else { return stockUnavailable("Saving a memory file") }
        exportKind = .memory; exportType = .memoryType(for: model)
        if let suggestedBaseName, !suggestedBaseName.isEmpty {
            exportNameOverride = suggestedBaseName
        } else {
            exportNameOverride = memoryFileName.map { exportNames.name(for: ExportKind.memory.rawValue, default: ($0 as NSString).deletingPathExtension) }
                ?? exportNames.name(for: ExportKind.memory.rawValue, default: "Calculator memory")
        }
        engine?.send(.saveState { [weak self] r in
            switch r {
            case .success(let s): self?.offerMemorySave(s.memory)
            case .failure(let e): self?.errorMessage = (e as? LocalizedError)?.errorDescription ?? "\(e)"
            }
        })
    }

    /// The name the save panel offers for a memory file: the chosen / last base name plus the ending last typed, else the model's
    /// default (.bin15c). Only a suggestion (0.6.9).
    var memorySuggestedFileName: String {
        exportFilename + "." + (exportNames.ending(for: ExportKind.memory.rawValue).flatMap { $0.isEmpty ? nil : $0 }
                                ?? MemoryFileNames.defaultExtension(forModel: model.id))
    }

    /// Hand a memory image to the user's save dialog. macOS: a plain NSSavePanel with no file type restriction, so whatever ending
    /// the user types is kept (SwiftUI's fileExporter would force its type's ending). iOS: the Files exporter with the default type.
    func offerMemorySave(_ data: Data) {
        #if os(macOS)
        presentMemorySavePanel(data)
        #else
        exportDocument = MemoryFile(data: data)
        #endif
    }

    #if os(macOS)
    private func presentMemorySavePanel(_ data: Data) {
        let panel = NSSavePanel()
        panel.title = "Save Memory File"
        panel.message = "“.bin\(model.id)c” is only a suggestion: you can type any name and ending."
        panel.nameFieldStringValue = memorySuggestedFileName
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.canSelectHiddenExtension = false
        panel.allowsOtherFileTypes = true
        panel.allowedContentTypes = []
        let done: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            MainActor.assumeIsolated { self?.memoryPanelFinished(response, url: panel.url, data: data) }
        }
        if let w = NSApp.keyWindow ?? NSApp.mainWindow { panel.beginSheetModal(for: w, completionHandler: done) }
        else { panel.begin(completionHandler: done) }
    }

    func memoryPanelFinished(_ response: NSApplication.ModalResponse, url: URL?, data: Data) {
        guard response == .OK, let url else { exporterClosed(); return }
        do {
            try data.write(to: url, options: .atomic)
            exportFinished(.success(url))
        } catch {
            exportFinished(.failure(error))
        }
        exporterClosed()
    }
    #endif

    func exportFinished(_ result: Result<URL, Error>) {
        exportDocument = nil
        exportNameOverride = nil
        let kind = exportKind; exportKind = .memory
        if case .success(let url) = result { exportNames.remember(kind.rawValue, url: url) }
        if kind != .memory {
            if case .failure(let e) = result { errorMessage = e.localizedDescription }
            if kind == .notes, case .success(let url) = result { programDocURL = url }
            return
        }
        let next = afterExport; afterExport = nil
        switch result {
        case .failure(let e): errorMessage = e.localizedDescription      // no backup: do not go on
        case .success: if let next { confirm(next) }
        }
    }

    /// The save panel closed. Without a completion (cancelled) the pending switch / reset is
    /// dropped: the user did not get the backup they asked for.
    func exporterClosed() {
        exportDocument = nil
        exportNameOverride = nil
        guard afterExport != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            MainActor.assumeIsolated { self?.afterExport = nil }
        }
    }

    #if os(macOS)
    // MARK: real calculator over USB (plan milestone M2)

    var linkBusy: Bool { linkStatus != nil }

    /// Run blocking USB work on the link queue, with a watchdog: the window never waits on it.
    private func usb<T>(_ status: String, timeout: TimeInterval = 25, _ work: @escaping (CalculatorLink) throws -> T,
                        done: @escaping @MainActor (Result<T, Error>) -> Void) {
        linkTicket += 1
        let ticket = linkTicket
        linkStatus = status
        USBLog.write("==== \(status) (VoyagerCalc \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") ?? "?"))")
        linkQueue.async {
            let r = Result { try work(CalculatorLink(transport: USBHIDTransport())) }
            switch r {
            case .success: USBLog.write("==== done")
            case .failure(let e): USBLog.write("==== failed: \((e as? LocalizedError)?.errorDescription ?? "\(e)")")
            }
            DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated {
                guard let self, self.linkTicket == ticket else { return }
                self.linkStatus = nil; done(r)
            } }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self] in MainActor.assumeIsolated {
            guard let self, self.linkTicket == ticket, self.linkStatus != nil else { return }
            self.linkTicket += 1; self.linkStatus = nil
            USBLog.write("==== watchdog: no answer from the USB queue after \(Int(timeout)) s")
            done(.failure(LinkError.timeout(received: 0)))
        } }
    }

    private func linkFailed(_ e: Error) {
        errorMessage = (e as? LocalizedError)?.errorDescription ?? "\(e)"
    }

    /// Calculator ▸ Read from Calculator: the 2 KB memory over USB, checked, then loaded after
    /// the same confirmation as opening a memory file.
    func readFromCalculator() {
        guard hasMemoryFiles else { return stockUnavailable("Reading the real calculator's memory into the emulator") }
        guard isRunning, !linkBusy else { return }
        usb("Reading the calculator's memory…", { try $0.readMemory() }) { [weak self] r in
            switch r {
            case .success(let d):
                let chosen = self?.connected16Layout
                self?.offerMemory(d, source: "the calculator", explicitLayout: chosen == .automatic ? nil : chosen)
            case .failure(let e): self?.linkFailed(e)
            }
        }
    }

    /// Calculator ▸ Save Calculator Memory to File…: read only.
    func saveCalculatorMemoryToFile() {
        guard !linkBusy else { return }
        usb("Reading the calculator's memory…", { try $0.readMemory() }) { [weak self] r in
            switch r {
            case .success(let d):
                self?.exportNameOverride = "Calculator memory " + Self.stamp()
                if let self { self.exportKind = .memory; self.exportType = .memoryType(for: self.model) }
                self?.offerMemorySave(d)
            case .failure(let e): self?.linkFailed(e)
            }
        }
    }

    /// Calculator ▸ Write to Calculator…: read and back up the calculator's memory, then ask.
    func writeToCalculator() {
        guard hasMemoryFiles else { return stockUnavailable("Writing the emulator's memory to the real calculator") }
        guard isRunning, !linkBusy, let e = engine else { return }
        let sourceLayout = memory16Target, targetLayout = connected16Layout
        if runningVariant == 160, !sourceLayout.isSupported {
            errorMessage = "The emulator's 16C memory is neither stock nor 206 slots (an unsupported or unconfirmed firmware). Choose Stock or 206 slots in Model ▸ 16C inspector layout first. Nothing was written."
            return
        }
        if runningVariant == 160, !targetLayout.isSupported {
            errorMessage = "Before writing 16C memory, choose the connected calculator’s layout in Model → USB 16C layout, using its self-test code (EAEA/C9C9/ECEC: 206 slots; stock: 29). The USB protocol cannot report that version. Nothing was written."
            return
        }
        let fw = firmwareData, imgs = images.isEmpty ? [runningVariant] : images
        let emu = "HP-" + model.name
        linkStatus = "Reading the emulator's memory…"
        e.send(.saveState { [weak self] r in
            guard let self else { return }
            self.linkStatus = nil
            guard case .success(let s) = r else {
                if case .failure(let err) = r { self.linkFailed(err) }
                return
            }
            var payload = s.memory
            if s.variant == 160, sourceLayout != targetLayout {        // stock <-> 206 (the only two layouts)
                guard let converted = VoyagerCalculator.convertPoolMemory(payload, from: sourceLayout, to: targetLayout) else {
                    self.errorMessage = "Cannot safely convert the emulator’s memory to the connected calculator’s layout. High data may not fit, or the calculator is active. Nothing was written."
                    return
                }
                payload = converted
            }
            let outgoing = payload
            self.usb("Backing up the calculator's memory…", { link -> (URL, [Int], Bool) in
                let old = try link.readMemory()
                let fits = CalculatorMachine.identifyMemory(old, firmware: fw, among: imgs)
                let big = CalculatorMachine.needs152(s.memory, firmware: fw, among: imgs)
                return (try Self.saveBackup(old, variant: fits.first), fits, big)
            }) { [weak self] r in
                switch r {
                case .success(let (url, fits, big)):
                    self?.pendingWrite = PendingWrite(memory: outgoing, emulatorModel: emu, calculatorModels: fits, backup: url, layoutNote: s.variant == 160 ? " Layout: \(sourceLayout.slots) → \(targetLayout.slots) slots; conversion if needed. Only the live mode is written." : "", needs152: big)
                case .failure(let e): self?.linkFailed(e)
                }
            }
        })
    }

    func confirmWrite(_ w: PendingWrite) {
        pendingWrite = nil
        usb("Writing to the calculator…", { link -> Data in
            let back = try link.writeMemory(w.memory, flag8: w.emulatorModel == "HP-15C" ? CalculatorLink.flag8(w.memory) : nil)
            Thread.sleep(forTimeInterval: 5)        // as VoyagerInterface: let the calculator settle (off the main thread)
            return back
        }) { [weak self] r in
            switch r {
            case .success:
                self?.notice = "Done: the \(w.emulatorModel) memory was written to the calculator, read back and compared: the registers and program memory match (the calculator kept its own USB-session state). Press ON on the calculator to leave USB mode, then ON again to use it."
            case .failure(let e):
                self?.errorMessage = ((e as? LocalizedError)?.errorDescription ?? "\(e)")
                    + " The calculator's previous memory is in “\(w.backup.lastPathComponent)”."
            }
        }
    }

    static func stamp(_ d: Date = Date()) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return f.string(from: d)
    }

    /// ~/Documents/VoyagerCalc Backups/<model> calculator <date>.<ext>. The real home folder
    /// (not the sandbox container); allowed by the home-relative-path entitlement. If that
    /// fails, the app's own Documents folder.
    nonisolated static func saveBackup(_ data: Data, variant: Int?) throws -> URL {
        let ext = variant.map { MemoryFileNames.defaultExtension(forModel: $0 == 120 ? 12 : $0 == 160 ? 16 : 15) } ?? "bin"
        let name = (variant.map { "HP-" + (CalculatorMachine.variantName($0).components(separatedBy: " (").first ?? "") } ?? "Unknown") + " calculator "
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let file = name + f.string(from: Date()) + "." + ext
        var homes: [URL] = []
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir { homes.append(URL(fileURLWithPath: String(cString: dir))) }
        homes.append(FileManager.default.homeDirectoryForCurrentUser)
        var lastError: Error?
        for home in homes {
            let dir = home.appendingPathComponent("Documents/VoyagerCalc Backups", isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let url = dir.appendingPathComponent(file)
                try data.write(to: url, options: .withoutOverwriting)
                return url
            } catch { lastError = error }
        }
        throw lastError ?? CocoaError(.fileWriteUnknown)
    }
    #endif

    /// Clear the calculator: forget the saved memory and cold-start.
    func resetCalculator() {
        stopEngine()
        clearAllNotes(forgetStored: true)              // 0.6.9: everything of the old program, notes included
        stateStore.clear(firmwareID: firmwareID)
        if let fw = firmwareStore.load() { start(fw, restoring: nil) }
    }
}
