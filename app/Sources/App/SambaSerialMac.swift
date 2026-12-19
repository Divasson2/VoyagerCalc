// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
//
// SambaSerialMac.swift - macOS native serial port discovery (IOKit) + POSIX termios vc_flash_port
// + IOPMAssertion sleep guard for VoyagerCalc 1.0.0 built-in firmware read/write.
#if os(macOS)
import Foundation
import Darwin
import IOKit
import IOKit.serial
import IOKit.usb
import IOKit.pwr_mgt
import VoyagerCore

enum FirmwareWizardMode: String, Identifiable {
    case read
    case write
    var id: String { rawValue }
}

struct MacSambaPortInfo: Identifiable, Hashable {
    var id: String { path }
    let path: String
    let label: String
}

struct MacSambaScanResult {
    let sambaPorts: [MacSambaPortInfo]
    let normalModeDetected: Bool
}

final class MacAwakeGuard {
    private var assertionID: IOPMAssertionID = 0
    private var active = false

    init(reason: String) {
        let rc = IOPMAssertionCreateWithName(
            kIOPMAssertionTypeNoIdleSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason as CFString,
            &assertionID
        )
        active = (rc == kIOReturnSuccess)
    }

    deinit {
        if active {
            IOPMAssertionRelease(assertionID)
        }
    }
}

enum SambaSerialMac {
    private static func findIntProperty(_ entry: io_registry_entry_t, key: String) -> Int? {
        if let prop = IORegistryEntrySearchCFProperty(
            entry, kIOServicePlane, key as CFString, kCFAllocatorDefault,
            IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
        ) {
            if let num = prop as? NSNumber { return num.intValue }
        }
        return nil
    }

    static func scanPorts() -> MacSambaScanResult {
        var ports: [MacSambaPortInfo] = []

        // 1. Enumerate IOSerialBSDClient entries matching Atmel SAM-BA 03EB:6124
        if let matching = IOServiceMatching(kIOSerialBSDServiceValue) {
            var iter: io_iterator_t = 0
            if IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iter) == KERN_SUCCESS {
                defer { IOObjectRelease(iter) }
                while case let svc = IOIteratorNext(iter), svc != 0 {
                    defer { IOObjectRelease(svc) }
                    guard let vid = findIntProperty(svc, key: "idVendor"),
                          let pid = findIntProperty(svc, key: "idProduct"),
                          vid == Int(VC_FLASH_SAMBA_VID),
                          pid == Int(VC_FLASH_SAMBA_PID) else { continue }
                    if let cfPath = IORegistryEntryCreateCFProperty(
                        svc, kIOCalloutDeviceKey as CFString, kCFAllocatorDefault, 0
                    )?.takeRetainedValue() as? String {
                        let short = (cfPath as NSString).lastPathComponent
                        ports.append(MacSambaPortInfo(path: cfPath, label: "\(short) (ATSAM4LC2C SAM-BA)"))
                    }
                }
            }
        }

        // 2. Check for normal calculator HID mode (03F0:1341)
        var normalFound = false
        if let usbMatch = IOServiceMatching("IOUSBHostDevice") {
            var iter: io_iterator_t = 0
            if IOServiceGetMatchingServices(kIOMainPortDefault, usbMatch, &iter) == KERN_SUCCESS {
                defer { IOObjectRelease(iter) }
                while case let svc = IOIteratorNext(iter), svc != 0 {
                    defer { IOObjectRelease(svc) }
                    if let vid = findIntProperty(svc, key: "idVendor"),
                       let pid = findIntProperty(svc, key: "idProduct"),
                       vid == Int(VC_FLASH_HID_VID),
                       pid == Int(VC_FLASH_HID_PID) {
                        normalFound = true
                        break
                    }
                }
            }
        }

        return MacSambaScanResult(sambaPorts: ports, normalModeDetected: normalFound)
    }

    static func firmwareBackupDir() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Documents")
        let dir = docs.appendingPathComponent("VoyagerCalc Backups/Firmware", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func uniqueURL(in dir: URL, stem: String, ext: String) -> URL {
        var url = dir.appendingPathComponent("\(stem).\(ext)")
        var n = 1
        while FileManager.default.fileExists(atPath: url.path) {
            url = dir.appendingPathComponent("\(stem)-\(n).\(ext)")
            n += 1
        }
        return url
    }
}

final class SambaSerialPortMac {
    private var fd: Int32 = -1

    deinit { close() }

    func open(path: String) throws {
        close()
        let f = Darwin.open(path, O_RDWR | O_NOCTTY | O_NONBLOCK | O_EXLOCK)
        guard f >= 0 else {
            let e = errno
            if e == EAGAIN || e == EBUSY || e == EWOULDBLOCK {
                throw NSError(domain: "VoyagerCalc.Flasher", code: Int(e),
                              userInfo: [NSLocalizedDescriptionKey: "The USB port \(path) is in use by another app. Close any other flasher app (such as 15CE Flasher or SAM-BA) and try again."])
            }
            let msg = String(cString: strerror(e))
            throw NSError(domain: "VoyagerCalc.Flasher", code: Int(e),
                          userInfo: [NSLocalizedDescriptionKey: "Cannot open \(path): \(msg)."])
        }
        _ = ioctl(f, TIOCEXCL)
        var tio = termios()
        guard tcgetattr(f, &tio) == 0 else {
            Darwin.close(f)
            throw NSError(domain: "VoyagerCalc.Flasher", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Cannot read serial settings for \(path)."])
        }
        cfmakeraw(&tio)
        tio.c_cflag |= tcflag_t(CLOCAL | CREAD)
        tio.c_cflag &= ~tcflag_t(CRTSCTS)
        tio.c_cc.16 = 0 // VMIN
        tio.c_cc.17 = 0 // VTIME
        cfsetispeed(&tio, speed_t(B115200))
        cfsetospeed(&tio, speed_t(B115200))
        guard tcsetattr(f, TCSANOW, &tio) == 0 else {
            Darwin.close(f)
            throw NSError(domain: "VoyagerCalc.Flasher", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Cannot configure serial port \(path)."])
        }
        var modem: Int32 = TIOCM_DTR | TIOCM_RTS
        _ = ioctl(f, TIOCMBIS, &modem)
        tcflush(f, TCIOFLUSH)
        self.fd = f
    }

    func close() {
        if fd >= 0 {
            Darwin.close(fd)
            fd = -1
        }
    }

    private func readBytes(_ buf: UnsafeMutablePointer<UInt8>, len: Int, timeoutMs: UInt32) -> Int32 {
        guard fd >= 0 else { return -1 }
        var pfd = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        let prc = poll(&pfd, 1, Int32(timeoutMs))
        if prc < 0 { return errno == EINTR ? 0 : -1 }
        if prc == 0 { return 0 }
        if (pfd.revents & Int16(POLLERR | POLLHUP | POLLNVAL)) != 0 { return -1 }
        let n = Darwin.read(fd, buf, len)
        if n < 0 { return (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR) ? 0 : -1 }
        return Int32(n)
    }

    private func writeBytes(_ buf: UnsafePointer<UInt8>, len: Int, timeoutMs: UInt32) -> Int32 {
        guard fd >= 0 else { return -1 }
        var sent = 0
        let deadline = Self.nowMs() + UInt64(timeoutMs > 0 ? timeoutMs : 2000)
        while sent < len {
            let now = Self.nowMs()
            let rem = now >= deadline ? 0 : Int32(deadline - now)
            var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
            let prc = poll(&pfd, 1, rem)
            if prc < 0 { if errno == EINTR { continue }; return -1 }
            if prc == 0 { return 0 }
            if (pfd.revents & Int16(POLLERR | POLLHUP | POLLNVAL)) != 0 { return -1 }
            let n = Darwin.write(fd, buf.advanced(by: sent), len - sent)
            if n < 0 {
                if errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR { continue }
                return -1
            }
            sent += n
        }
        tcdrain(fd)
        return Int32(sent)
    }

    private func flushInput() {
        if fd >= 0 { tcflush(fd, TCIFLUSH) }
    }

    private static func nowMs() -> UInt64 {
        clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) / 1_000_000
    }

    func withVTable<R>(_ body: (UnsafePointer<vc_flash_port>) -> R) -> R {
        let unmanaged = Unmanaged.passUnretained(self)
        var vt = vc_flash_port(
            ctx: unmanaged.toOpaque(),
            read: { ctx, buf, len, to in
                guard let ctx, let buf else { return -1 }
                return Unmanaged<SambaSerialPortMac>.fromOpaque(ctx).takeUnretainedValue()
                    .readBytes(buf, len: len, timeoutMs: to)
            },
            write: { ctx, buf, len, to in
                guard let ctx, let buf else { return -1 }
                return Unmanaged<SambaSerialPortMac>.fromOpaque(ctx).takeUnretainedValue()
                    .writeBytes(buf, len: len, timeoutMs: to)
            },
            flush_input: { ctx in
                guard let ctx else { return }
                Unmanaged<SambaSerialPortMac>.fromOpaque(ctx).takeUnretainedValue().flushInput()
            },
            sleep_ms: { _, ms in usleep(ms * 1000) },
            now_ms: { _ in SambaSerialPortMac.nowMs() }
        )
        return withUnsafePointer(to: &vt) { body($0) }
    }
}
#endif
