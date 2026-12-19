// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
//
// FirmwareWizardView.swift - guided macOS SwiftUI wizard for reading (backing up) and writing
// (flashing) firmware on Voyager CE calculators (HP-12C CE, HP-15C CE, HP-16C CE only).
#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import VoyagerCore

private func cString<T>(_ tuple: T) -> String {
    var copy = tuple
    return withUnsafePointer(to: &copy) {
        $0.withMemoryRebound(to: CChar.self, capacity: MemoryLayout<T>.size) {
            String(cString: $0)
        }
    }
}

struct FirmwareWizardView: View {
    let mode: FirmwareWizardMode
    @ObservedObject var app: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var step = 0
    @State private var selectedModel: Int32 = Int32(VC_FLASH_MODEL_15C)
    @State private var freshBatteries = false

    // Step 2: detection
    private static let serialQueue = DispatchQueue(label: "com.josegonzalezdivasson.VoyagerCalc.samba")
    @State private var scanTimer: Timer?
    @State private var isProbing = false
    @State private var detectedPorts: [MacSambaPortInfo] = []
    @State private var selectedPortPath = ""
    @State private var normalModeDetected = false
    @State private var verifiedPort = ""
    @State private var verifiedChipInfo = ""
    @State private var detectError = ""

    // Step 3 (Write): file selection & validation
    @State private var chosenLabel: String = ""
    @State private var usingCurrentFirmware = false
    @State private var chosenData: Data?
    @State private var fileInfoText = ""
    @State private var fileBlockMsg = ""
    @State private var fileWarnMsg = ""
    @State private var overrideChecksum = false
    @State private var canStartWrite = false

    // Step 4: operation progress & result
    @State private var isBusy = false
    @State private var writingLocked = false
    @State private var progress: Double = 0
    @State private var opHeadline = ""
    @State private var opDetail = ""
    @State private var opSuccess = false
    @State private var logLines: [String] = []
    @State private var savedURL: URL?
    @State private var lastBackupURL: URL?
    @State private var lastBackupData: Data?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(mode == .read ? "Read Firmware from Calculator" : "Write Firmware to Calculator")
                .font(.title2.bold())

            Group {
                if step == 0 { prepStep }
                else if step == 1 { detectStep }
                else if step == 2 { pickFileStep }
                else { operationStep }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(20)
        .frame(width: 620, height: 500)
        .interactiveDismissDisabled(writingLocked)
        .onAppear {
            let m = app.model.id
            if m == 12 { selectedModel = Int32(VC_FLASH_MODEL_12C) }
            else if m == 16 { selectedModel = Int32(VC_FLASH_MODEL_16C) }
            else { selectedModel = Int32(VC_FLASH_MODEL_15C) }
            if mode == .write && chosenData == nil {
                selectCurrentFirmware()
            }
        }
        .onDisappear { stopPolling() }
    }

    // MARK: - Step 0: Preparation
    private var prepStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(mode == .read
                 ? "Step 1 — Choose Calculator Model (Read / Backup Firmware)"
                 : "Step 1 — Prepare Calculator & Battery Check (Write Firmware)")
                .font(.headline)

            if mode == .read {
                Picker("Voyager CE Model:", selection: $selectedModel) {
                    Text("HP-12C CE").tag(Int32(VC_FLASH_MODEL_12C))
                    Text("HP-15C CE").tag(Int32(VC_FLASH_MODEL_15C))
                    Text("HP-16C CE").tag(Int32(VC_FLASH_MODEL_16C))
                }
                .pickerStyle(.segmented)
            }

            Text("Connect the USB programming cable to your Mac and to the 6-pin programming connector inside the calculator's battery compartment.")
                .fixedSize(horizontal: false, vertical: true)

            Text("Safety guarantee: VoyagerCalc only reads or writes the 112 KB firmware area (0x04000–0x1FFFF). The calculator's built-in bootloader (0x00000–0x03FFF) is never touched, erased, or unlocked.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if mode == .write {
                GroupBox("Mandatory Fresh-Battery Check") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Weak batteries can cause a brown-out while writing flash memory. Fit two fresh CR2032 batteries (≥ 3.0 V) before proceeding.")
                            .font(.callout)
                        Toggle("I have fitted fresh batteries (≥ 3.0 V) in the calculator", isOn: $freshBatteries)
                    }
                    .padding(6)
                }
            }

            Spacer()
            HStack {
                Button("Cancel") { dismiss() }
                Spacer()
                Button("Next: Enter Programming Mode →") {
                    step = 1
                    startPolling()
                }
                .buttonStyle(.borderedProminent)
                .disabled(mode == .write && !freshBatteries)
            }
        }
    }

    // MARK: - Step 1: Programming Mode & Auto-Detect
    private var detectStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Step 2 — Put the Calculator in Programming Mode").font(.headline)

            GroupBox("Follow these 3 steps on the programming cable box") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("1. Press and hold ERASE on the cable box.")
                    Text("2. While still holding ERASE, press and hold RESET for about 1 second, then release RESET.")
                    Text("3. Release ERASE.")
                    Text("The calculator screen will stay blank — this is normal in programming mode.")
                        .font(.callout).italic().foregroundStyle(.secondary)
                }
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !verifiedPort.isEmpty {
                GroupBox {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Calculator found in programming mode — ATSAM4LC2C verified", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green).font(.headline)
                        Text("Port: \(verifiedPort)").font(.caption.monospaced())
                        Text(verifiedChipInfo).font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else if !detectError.isEmpty {
                GroupBox {
                    Label(detectError, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red).padding(4)
                }
            } else if normalModeDetected {
                GroupBox {
                    Label("Calculator detected in normal mode (USB 03F0:1341). Repeat steps 1–3 above to enter programming mode.",
                          systemImage: "exclamationmark.circle.fill")
                        .foregroundStyle(.orange).padding(4)
                }
            } else {
                HStack(spacing: 8) {
                    ProgressView().scaleEffect(0.75)
                    Text("Waiting for calculator in programming mode (USB 03EB:6124)…")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            }

            if detectedPorts.count > 1 {
                Picker("Port:", selection: $selectedPortPath) {
                    ForEach(detectedPorts) { p in
                        Text(p.label).tag(p.path)
                    }
                }
            }

            Spacer()
            HStack {
                Button("← Back") { stopPolling(); step = 0 }
                Spacer()
                Button(mode == .read ? "Read Firmware Now →" : "Next: Choose Firmware File →") {
                    stopPolling()
                    if mode == .read { startReadOperation() }
                    else { step = 2 }
                }
                .buttonStyle(.borderedProminent)
                .disabled(verifiedPort.isEmpty)
            }
        }
    }

    // MARK: - Step 2 (Write): Pick & Validate .bin
    private var pickFileStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Step 3 — Choose & Verify Firmware File (.bin)").font(.headline)

            HStack {
                Text(chosenLabel.isEmpty ? "No firmware loaded in VoyagerCalc — choose a .bin file." : chosenLabel)
                    .lineLimit(1).truncationMode(.middle)
                Spacer()
                if !usingCurrentFirmware && app.currentFirmwareForFlash != nil {
                    Button("Use Current Firmware") { selectCurrentFirmware() }
                }
                Button(chosenData == nil ? "Choose .bin File…" : "Choose Another .bin File…") { pickBinFile() }
            }

            if !fileInfoText.isEmpty {
                Text(fileInfoText).font(.callout)
            }
            if !fileBlockMsg.isEmpty {
                Label(fileBlockMsg, systemImage: "xmark.octagon.fill")
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !fileWarnMsg.isEmpty {
                Label(fileWarnMsg + " (Allowed for custom or non-standard firmware.)", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("Before writing, VoyagerCalc will automatically read and save a timestamped backup of your current firmware to Documents/VoyagerCalc Backups/Firmware/. Only the 112 KB firmware area is written; the built-in bootloader is never touched.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()
            HStack {
                Button("← Back") { step = 1; startPolling() }
                Spacer()
                Button("Backup & Write Firmware Now") { startWriteOperation(restoringBackup: false) }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canStartWrite)
            }
        }
    }

    // MARK: - Step 3: Progress & Result
    private var operationStep: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(opHeadline)
                .font(.headline)
                .foregroundStyle(isBusy ? Color.primary : (opSuccess ? Color.green : Color.red))

            ProgressView(value: progress, total: 1.0)

            Text(opDetail)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)

            ScrollView {
                Text(logLines.joined(separator: "\n"))
                    .font(.caption.monospaced())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .padding(6)
            .background(Color(nsColor: .textBackgroundColor))
            .cornerRadius(6)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.25)))

            HStack {
                if let url = savedURL {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                    if mode == .read && opSuccess {
                        Button("Use this firmware in VoyagerCalc") {
                            app.firmwarePicked(.success(url))
                            dismiss()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                if mode == .write && !isBusy && !opSuccess && lastBackupData != nil {
                    Button("Write the Backup Again") {
                        startWriteOperation(restoringBackup: true)
                    }
                    .buttonStyle(.borderedProminent)
                }
                Spacer()
                Button("Close") { dismiss() }
                    .disabled(isBusy)
            }
        }
    }

    // MARK: - Polling & Validation
    private func startPolling() {
        stopPolling()
        pollOnce()
        scanTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            Task { @MainActor in pollOnce() }
        }
    }

    private func stopPolling() {
        scanTimer?.invalidate()
        scanTimer = nil
    }

    private func pollOnce() {
        let scan = SambaSerialMac.scanPorts()
        detectedPorts = scan.sambaPorts
        normalModeDetected = scan.normalModeDetected

        if scan.sambaPorts.isEmpty {
            verifiedPort = ""
            verifiedChipInfo = ""
            detectError = ""
            return
        }

        if selectedPortPath.isEmpty || !scan.sambaPorts.contains(where: { $0.path == selectedPortPath }) {
            selectedPortPath = scan.sambaPorts[0].path
        }
        let target = selectedPortPath
        if verifiedPort == target || isProbing { return }
        isProbing = true

        Self.serialQueue.async {
            let serial = SambaSerialPortMac()
            do {
                try serial.open(path: target)
                defer { serial.close() }
                var dev = vc_flash_dev()
                var errBuf = [CChar](repeating: 0, count: 256)
                let rc = serial.withVTable { vt in vc_flash_connect(vt, &dev, &errBuf, errBuf.count) }
                let ver = cString(dev.samba_version)
                let cidr = dev.cidr
                let errStr = String(cString: errBuf)
                DispatchQueue.main.async {
                    isProbing = false
                    if rc == Int32(VC_FLASH_OK) {
                        verifiedPort = target
                        verifiedChipInfo = String(format: "SAM-BA %@ | CHIPID 0x%08X (ATSAM4LC2C OK)", ver, cidr)
                        detectError = ""
                    } else {
                        verifiedPort = ""
                        detectError = errStr
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    isProbing = false
                    verifiedPort = ""
                    detectError = error.localizedDescription
                }
            }
        }
    }

    private func selectCurrentFirmware() {
        guard let cur = app.currentFirmwareForFlash else { return }
        chosenLabel = "Current VoyagerCalc firmware: \(cur.name)"
        chosenData = cur.data
        usingCurrentFirmware = true
        revalidateChosenFile()
    }

    private func pickBinFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "bin") ?? .data]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = SambaSerialMac.firmwareBackupDir()
        if panel.runModal() == .OK, let url = panel.url {
            if let data = try? Data(contentsOf: url) {
                chosenLabel = url.lastPathComponent
                chosenData = data
                usingCurrentFirmware = false
                revalidateChosenFile()
            }
        }
    }

    private func revalidateChosenFile() {
        guard let data = chosenData else { canStartWrite = false; return }
        var info = vc_flash_image_info()
        let rc = data.withUnsafeBytes { raw -> Int32 in
            guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return Int32(VC_FLASH_ERR_IMAGE) }
            return vc_flash_validate_image(base, data.count, Int32(VC_FLASH_MODEL_ANY), &info)
        }
        let desc = cString(info.model_desc)
        let cs = cString(info.checksum_hex)
        let sha = String(cString(info.sha256_hex).prefix(16))
        fileInfoText = "Size: \(info.size) bytes | Detected: \(desc) | CE Checksum: \(cs) | SHA-256: \(sha)…"
        fileBlockMsg = ""
        fileWarnMsg = ""

        if rc == Int32(VC_FLASH_OK) {
            canStartWrite = true
        } else if rc == Int32(VC_FLASH_ERR_CHECKSUM_WARN) {
            fileWarnMsg = cString(info.warning_msg)
            canStartWrite = true
        } else {
            fileBlockMsg = cString(info.error_msg)
            canStartWrite = false
        }
    }

    private var modelShortName: String {
        if selectedModel == Int32(VC_FLASH_MODEL_12C) { return "HP-12C-CE" }
        if selectedModel == Int32(VC_FLASH_MODEL_16C) { return "HP-16C-CE" }
        return "HP-15C-CE"
    }

    // MARK: - Read Operation
    private func startReadOperation() {
        step = 3
        isBusy = true
        opSuccess = false
        progress = 0
        savedURL = nil
        logLines = []
        opHeadline = "Reading & verifying firmware from calculator…"
        opDetail = "Reading 112 KB firmware area (0x4000–0x1FFFF) twice and comparing byte-for-byte…"

        let portPath = verifiedPort
        let modelShort = modelShortName
        let expModel = selectedModel

        Self.serialQueue.async {
            final class Box {
                let onProg: (Double) -> Void
                let onLog: (String) -> Void
                init(onProg: @escaping (Double) -> Void, onLog: @escaping (String) -> Void) {
                    self.onProg = onProg; self.onLog = onLog
                }
            }
            let box = Box(
                onProg: { p in DispatchQueue.main.async { progress = p } },
                onLog: { s in DispatchQueue.main.async { logLines.append(s) } }
            )
            let serial = SambaSerialPortMac()
            do {
                try serial.open(path: portPath)
                defer { serial.close() }
                var dev = vc_flash_dev()
                var errBuf = [CChar](repeating: 0, count: 384)
                let crc = serial.withVTable { vt in vc_flash_connect(vt, &dev, &errBuf, errBuf.count) }
                guard crc == Int32(VC_FLASH_OK) else {
                    let msg = String(cString: errBuf)
                    DispatchQueue.main.async { isBusy = false; opHeadline = "Connection failed"; opDetail = msg }
                    return
                }
                var img = [UInt8](repeating: 0, count: Int(VC_FLASH_IMAGE_SIZE))
                let unm = Unmanaged.passUnretained(box).toOpaque()
                let rc = vc_flash_read_verified(&dev, &img, { u, phase, done, total in
                    guard let u else { return 0 }
                    let b = Unmanaged<Box>.fromOpaque(u).takeUnretainedValue()
                    let t = Double(max(total, 1))
                    let frac = (phase == Int32(VC_FLASH_PHASE_READ_PASS1)) ? (Double(done) / t * 0.5) : (0.5 + Double(done) / t * 0.5)
                    b.onProg(frac)
                    return 0
                }, { u, line in
                    guard let u, let line else { return }
                    Unmanaged<Box>.fromOpaque(u).takeUnretainedValue().onLog(String(cString: line))
                }, unm, &errBuf, errBuf.count)

                guard rc == Int32(VC_FLASH_OK) else {
                    let msg = String(cString: errBuf)
                    DispatchQueue.main.async { isBusy = false; opHeadline = "Read failed"; opDetail = msg }
                    return
                }

                var info = vc_flash_image_info()
                _ = vc_flash_validate_image(img, img.count, expModel, &info)
                let cs = cString(info.checksum_hex)
                let detModel = cString(info.model_desc)
                let df = DateFormatter(); df.dateFormat = "yyyyMMdd-HHmmss"
                let outURL = SambaSerialMac.uniqueURL(
                    in: SambaSerialMac.firmwareBackupDir(),
                    stem: "\(modelShort)-\(cs)-\(df.string(from: Date()))",
                    ext: "bin"
                )
                try Data(img).write(to: outURL, options: .atomic)
                DispatchQueue.main.async {
                    isBusy = false
                    opSuccess = true
                    progress = 1.0
                    savedURL = outURL
                    opHeadline = "Firmware read & verified!"
                    opDetail = "Saved to: \(outURL.path)\nDetected: \(detModel) | CE Checksum: \(cs)\n\nTo restart your calculator: press RESET on the cable box, then press ON."
                }
            } catch {
                DispatchQueue.main.async {
                    isBusy = false
                    opHeadline = "Read failed"
                    opDetail = error.localizedDescription
                }
            }
        }
    }

    // MARK: - Write Operation
    private func startWriteOperation(restoringBackup: Bool) {
        guard let imgData = restoringBackup ? lastBackupData : chosenData else { return }
        step = 3
        isBusy = true
        writingLocked = true
        opSuccess = false
        progress = 0
        savedURL = nil
        logLines = []
        opHeadline = restoringBackup ? "Restoring your backup firmware…" : "Backing up, writing & verifying firmware…"
        opDetail = "Do not unplug the cable or close VoyagerCalc until finished."

        let portPath = verifiedPort
        let modelShort = "VoyagerCE"
        let expModel = Int32(VC_FLASH_MODEL_ANY)
        let allowWarn: Int32 = 1

        Self.serialQueue.async {
            let awake = MacAwakeGuard(reason: "VoyagerCalc writing calculator firmware")
            _ = awake

            final class WBox {
                let modelShort: String
                var backupURL: URL?
                let onProg: (Double) -> Void
                let onLog: (String) -> Void
                init(modelShort: String, onProg: @escaping (Double) -> Void, onLog: @escaping (String) -> Void) {
                    self.modelShort = modelShort; self.onProg = onProg; self.onLog = onLog
                }
            }
            let wbox = WBox(
                modelShort: modelShort,
                onProg: { p in DispatchQueue.main.async { progress = p } },
                onLog: { s in DispatchQueue.main.async { logLines.append(s) } }
            )

            let serial = SambaSerialPortMac()
            do {
                try serial.open(path: portPath)
                defer { serial.close() }
                var dev = vc_flash_dev()
                var errBuf = [CChar](repeating: 0, count: 512)
                let crc = serial.withVTable { vt in vc_flash_connect(vt, &dev, &errBuf, errBuf.count) }
                guard crc == Int32(VC_FLASH_OK) else {
                    let msg = String(cString: errBuf)
                    DispatchQueue.main.async { isBusy = false; writingLocked = false; opHeadline = "Connection failed"; opDetail = msg }
                    return
                }

                var bkp = [UInt8](repeating: 0, count: Int(VC_FLASH_IMAGE_SIZE))
                var rep = vc_flash_write_report()
                let unm = Unmanaged.passUnretained(wbox).toOpaque()
                let rc = imgData.withUnsafeBytes { raw -> Int32 in
                    guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return Int32(VC_FLASH_ERR_IMAGE) }
                    return vc_flash_write_firmware(
                        &dev, base, imgData.count, expModel, allowWarn, &bkp,
                        { u, ptr, len, csPtr, berr, bcap in
                            guard let u, let ptr else { return -1 }
                            let b = Unmanaged<WBox>.fromOpaque(u).takeUnretainedValue()
                            let cs = csPtr.map { String(cString: $0) } ?? "0000"
                            let df = DateFormatter(); df.dateFormat = "yyyyMMdd-HHmmss"
                            let url = SambaSerialMac.uniqueURL(
                                in: SambaSerialMac.firmwareBackupDir(),
                                stem: "\(b.modelShort)-backup-\(cs)-\(df.string(from: Date()))",
                                ext: "bin"
                            )
                            do {
                                try Data(bytes: ptr, count: len).write(to: url, options: .atomic)
                                b.backupURL = url
                                b.onLog("Mandatory backup written: \(url.path)")
                                return 0
                            } catch {
                                let msg = error.localizedDescription
                                if let berr, bcap > 0 { _ = strlcpy(berr, msg, bcap) }
                                return -1
                            }
                        },
                        { u, phase, done, total in
                            guard let u else { return 0 }
                            let b = Unmanaged<WBox>.fromOpaque(u).takeUnretainedValue()
                            let t = Double(max(total, 1))
                            let frac: Double
                            if phase == Int32(VC_FLASH_PHASE_BACKUP) || phase == Int32(VC_FLASH_PHASE_READ_PASS1) { frac = Double(done) / t * 0.1 }
                            else if phase == Int32(VC_FLASH_PHASE_READ_PASS2) { frac = 0.1 + Double(done) / t * 0.1 }
                            else if phase == Int32(VC_FLASH_PHASE_WRITE) { frac = 0.2 + Double(done) / t * 0.6 }
                            else { frac = 0.8 + Double(done) / t * 0.2 }
                            b.onProg(frac)
                            return 0
                        },
                        { u, line in
                            guard let u, let line else { return }
                            Unmanaged<WBox>.fromOpaque(u).takeUnretainedValue().onLog(String(cString: line))
                        },
                        unm, &rep, &errBuf, errBuf.count
                    )
                }

                var csBuf = [CChar](repeating: 0, count: 8)
                imgData.withUnsafeBytes { raw in
                    if let base = raw.bindMemory(to: UInt8.self).baseAddress {
                        vc_flash_ce_checksum(base, imgData.count, nil, nil, &csBuf, nil)
                    }
                }
                let csStr = String(cString: csBuf)
                let errStr = String(cString: errBuf)
                let bURL = wbox.backupURL

                DispatchQueue.main.async {
                    isBusy = false
                    writingLocked = false
                    if rep.backup_taken != 0, let bURL {
                        lastBackupURL = bURL
                        lastBackupData = Data(bkp)
                    }
                    if rc == Int32(VC_FLASH_OK) {
                        opSuccess = true
                        progress = 1.0
                        savedURL = bURL
                        opHeadline = "Firmware written & verified byte-for-byte!"
                        opDetail = "Mandatory backup saved at: \(bURL?.path ?? "")\n\nNext steps on your calculator:\n1. Press RESET on the cable box, then press ON.\n2. 'Pr Error' is normal after flashing — press any key to clear it.\n3. Verify checksum: turn calculator off, hold g + ENTER, press ON, then press 2. It should show \(csStr)."
                    } else {
                        opSuccess = false
                        opHeadline = "Firmware write did not complete"
                        opDetail = errStr + (lastBackupURL != nil ? "\n\nYour pre-write backup is safe at: \(lastBackupURL!.path). Click 'Write the Backup Again' to restore it." : "")
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    isBusy = false
                    writingLocked = false
                    opHeadline = "Write failed"
                    opDetail = error.localizedDescription
                }
            }
        }
    }
}
#endif
