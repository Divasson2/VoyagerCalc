# Mac "Voyager calculator" app: analysis (read-only phase)

Date: 2026-10-10. Written by Cody for Jose.
Rule for this phase: **read only**. Nothing was changed, built, flashed or sent. The zip was
unpacked to `/workspace/MacVoyagerApp/source-orig/`. Everything about the calculator's USB
protocol comes from reading code (the app source and our CE firmware files). **None of it was
tried on a real calculator.**

---

## 0. Short version

* **VoyagerInterface** is a small **Swift / SwiftUI Xcode project** (about 330 lines of Swift).
  It talks to the calculator as a **USB HID device** (VID `0x03F0` HP, PID `0x1341`, which shows
  up as "HP10bII+"), after **f + ENTER + ON**.
* It does **two** things: **Save from Calc** (read the 2,048-byte Continuous Memory) and
  **Restore to Calc** (write the 2,048 bytes back). **Jose, the restore is already in the
  code.** It is the `writeData()` function, behind the "Restore to Calc" button, and
  `voyagersave/README.md` says restores were confirmed on your real HP-16C CE.
* The **CE firmware's HID command handler** can do more than the app uses. It also accepts
  **key presses** (one byte per key, key code 0–39) and has a **display read** command
  (`'Q'`, which sends back the raw LCD segment registers). So a live remote front end looks
  possible on paper. This needs a careful hardware test before we rely on it.
* The zip has **no calculator images**. It has only The Calculator Store logo and app icon,
  Xcode screenshots, and a profile photo inside the Word file. It also contains **two `.p12`
  code-signing certificate files**. That is a security issue (see §4).
* **Recommendation:** Option **A2+**. Build a standalone Mac simulator whose core is a small
  **native C emulator of the ARM chip** that runs the user's own CE firmware file, the same
  idea as our public Python simulator but without Unicorn. Add **VoyagerSave import and
  export** over USB, reusing the VoyagerInterface HID code. Later, as an optional extra,
  add a **"remote" mode** that mirrors the real calculator. Ship it first as a notarised
  direct-download `.app`.

---

## 1. What VoyagerInterface is

| Item | Finding |
|---|---|
| Language / UI | Swift 5, SwiftUI window (`VoyagerInterfaceApp.swift`, `ContentView.swift`) plus an AppKit `AppDelegate` for the menu and help. `NSSavePanel` / `NSOpenPanel` / `NSAlert`. |
| Project | Full Xcode project `VoyagerInterface.xcodeproj` (Xcode 16 "synchronised folder" format, objectVersion 77). Bundle id `tcs.VoyagerUSBInterface`, version 2.0, team `XZKHVBD7Q9`, minimum macOS 14.6 (tests 15.2), hardened runtime on. |
| USB code | `HIDManager.swift` (208 lines) uses **Apple IOKit HID directly** (`IOHIDManager`, `IOHIDDeviceSetReport`, `IOHIDDeviceGetReport`). |
| hidapi | `hidapi.h`, `libhidapi.0.dylib` and the bridging header are still in the project, but the **current Swift source does not call hidapi**. The **prebuilt `.app` copies** (March 2025) still link `hid_open/hid_read/hid_write`, so they come from an **older hidapi-based version** than the source (Aug 2025). |
| Other files | `Item.swift` (unused SwiftData template), empty test targets, `Assets.xcassets` (TCS logo, app icon), `TCS.iconset`, `AppIcon.icns`, `VoyagerInterface2.dmg` (an old build), `build/` (Xcode build output, about 30 MB of the 34 MB), `Project Documentation*.html/.docx` (a saved Grok chat about Release-build and linking problems; not real documentation), `Thumbs.db`, `.DS_Store`, `__MACOSX/` junk, `.git` (one commit, "Initial Commit" 2025-03-08, and a lot of uncommitted changes). |
| Size | 34 MB / 371 files unpacked. Real source: about 330 lines of Swift. |
| Related | `/workspace/voyager-src/VoyagerInterface/` is a later copy with an **HP-15C memory viewer** we added (`HP15CMemory.swift`, `HP15CNumber.swift`, `HP15CProgram.swift`, `MemoryView.swift`). It has the same `HIDManager.swift`. This decoding code can be reused. |

Small problems seen in passing (for later, not fixed):
* `Info.plist` contains `com.apple.security.device.hid`. That is an entitlement key in the wrong file, so it has no effect.
* Debug entitlements ask for `com.apple.developer.driverkit.family.hid.device`. That is a DriverKit entitlement and not needed for an app.
* `disable-library-validation` was only needed for the hidapi dylib, which is no longer used.
* The "verify" step in `writeData()` only checks that 2,048 bytes come back. It **does not compare** them with what was written.
* All USB work runs on the main thread with `Thread.sleep`, so the window freezes during transfers (plus a fixed 5 s wait after a restore).

## 2. How it talks to the calculator

**Transport:** USB **HID** with 64-byte reports. It is not serial/CDC and not DFU. The
calculator only shows up as a HID device after **f + ENTER + ON** (calculator off, hold f and
ENTER, press ON). That switches the CE to 48 MHz and starts USB (see
`/workspace/hp-ce-hid-f-enter-on-fix.md`). Firmware flashing is a separate path, the
calculator's bootloader, and **VoyagerInterface has no firmware-flash code**.

```swift
private let vid: UInt16 = 0x03F0      // HP
private let pid: UInt16 = 0x1341
private let reportSize: CFIndex = 64
private let fileSize: Int = 2048
```

**Read (`readData()`, "Save from Calc"):** send one output report whose first byte is `254`
(`0xFE`), then poll input reports. Each input report is `[n, n data bytes]` with `n < 64`.
Data is collected until 2,048 bytes arrive or 500 ms pass.

```swift
command[0] = 254
IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0, &command, &length)
...
let packetSize = Int(buffer[0])
calcData.append(contentsOf: buffer[1..<1 + packetSize])
```

**Write (`writeData()`, "Restore to Calc"):** 64 output reports of 32 bytes each:
`[34, 'C', seq, 32 bytes]`. Block number `seq` lands at offset `seq*32`. Then it does a
read-back with `0xFE`. The whole thing is retried up to 256 times until the read-back
returns 2,048 bytes.

```swift
packet[0] = UInt8(nb + 2)          // length of what follows
packet[1] = UInt8(ascii: "C")
packet[2] = UInt8(seq)
data.copyBytes(to: &packet[3], from: calcPos..<calcPos + nb)
```

**What the firmware does with it (from our HP-16C CE 8989 image, flash addresses).**
I disassembled this; nothing was changed.

* USB receive `0x8CEE`: if the first report byte is **≥ 0x40**, that single byte is a
  command. Otherwise the first byte is a **length** and that many following bytes go into a
  512-byte queue.
* Command handler `0x893A` takes one byte at a time:

| Byte | What the firmware does | Used by VoyagerInterface? |
|---|---|---|
| `0x00`–`0x27` | **Key press**: `bl 0x93CA` (key-queue enqueue), then `bl 0x72E4` (run the Nut CPU until it waits). Key code = 10 × row + column, the same codes our simulator uses. | **No** |
| `'Q'` `0x51` / `'q'` `0x71` | **Display read**: sends back 35 bytes `[cmd, 0x20, 0x00, 32 bytes]`. The 32 bytes are the LCD controller's segment registers at `0x40080014…0x40080030` (SAM4L LCDCA DRL0–DRH3). | **No** |
| `0xFE` | **Memory dump**: sends the 2,048 bytes at SRAM `0x20000018` (the VoyagerSave image) in chunks of up to 63 bytes. | Yes (Save) |
| `'C'` `0x43` | **Memory write**: next byte = block, then 32 bytes copied to `0x20000018 + block*32`. No checksum, no reply. | Yes (Restore) |
| `0xFF` | 16C: ignored. **15C:** replies with 1 byte, `0x0F` or `0x10` (looks like a model or memory-mode ID). | No |

```
0x893a  cmp r0,#0x28 ; bge ... ; bl 0x93ca (enqueue key) ; bl 0x72e4 (run Nut)
0x894e  cmp r0,#0x51 ; cmpne r0,#0x71 ; ... 4 x copy 8 bytes from 0x4008002c/24/1c/14 ; send 0x23 bytes
0x89a8  cmp r0,#0xfe ; ... r0=0x20000018, r1=0x800 ; bl send
0x89ba  cmp r0,#0x43 ; ... dst = 0x20000018 + seq*32, copy 32 bytes from rx queue
```

The **HP-15C CE** firmware (`hp15c-3rom-...bin`, handler at `0x16934`) has the **same
table**, with the LCD registers at the same addresses, plus the `0xFF` ID reply. Every
Voyager16 build in `/workspace/Firmware` has the handler at the same place.

Our public simulator already uses this routine: `runner16c.py` has
`HOSTKEY = 0x893A  # key entry: queue one key code and run the Nut CPU`. **The simulator types
keys through the same entry point that USB key bytes would use.**

**What the 2 KB image is:** it is the CE emulator's whole Nut CPU state. That is an 8-byte
header, then the CPU registers A, B, C, M, N, the masks, the RAM chips, and a magic value at
`0x7F0` (see `voyagersave/README.md` / `tools/vs16c.py`). Loading it into a simulator that
runs the same firmware **resumes the calculator exactly**, with the same programs, registers,
stack and modes. This is what our Python runner already does (`c.load(...)`).

## 3. Can the real calculator be driven or mirrored live?

* **Memory read and write:** yes, already working (VoyagerInterface Save/Restore,
  VoyagerSave `-s` / `-r`).
* **Key injection:** **the firmware supports it** (bytes 0–39 in HID mode). Untested on
  hardware. A report would be `[1, keycode]`, or `[n, k1, k2, …]` for several keys.
* **Display readout:** **the firmware supports it** (`'Q'`). We get raw LCD segment bits, not
  text, so we need a segment map. We can build it with our simulator by watching the LCDCA
  writes for known displays.
* **Open questions only a hardware test can answer:** does the physical LCD keep updating in
  HID mode? Does the real keyboard still work? What happens with a long-running program (the
  key command runs the Nut until it waits, so a long R/S may block USB replies)? What does
  48 MHz in HID mode do to the battery? Does a key "press" need a matching release, given
  that the key queue and our debounce/mute code are involved?
* **Firmware flashing:** not part of this HID protocol. It goes through the bootloader as we
  do today. A Mac app should **not** do flashing in version 1.

**About Jose's understanding** ("only reads, no writing back"): the code and our own notes
disagree. Restore exists in VoyagerInterface and in VoyagerSave, and it was used on the real
16C. Jose may have been thinking of an older build. Worth confirming with him.

## 4. Images, assets and legal points

* **No calculator images in the zip.** Assets: `TCS.png` / `Logo.imageset` (The Calculator
  Store logo, 903×903), the app icon, `1f680.svg` (an emoji from the saved web page), 15
  Xcode screenshots in the documentation folder, and a 96×96 profile photo inside the `.docx`.
* So the **calculator artwork has to be made new**. Safest: **our own drawn (vector) keyboard
  and LCD**, Voyager layout with functional key labels, **no HP logo, no HP photos**, a
  neutral name (for example "Voyager CE Simulator" or a TCS name), and the line "not
  affiliated with HP Inc.; HP-15C and HP-16C are trademarks of HP Inc." as in our public
  simulator. HP's own product photos and logo are not ours to use. The Voyager trade dress
  (the gold/brown landscape look) is a grey area, so a clearly redrawn look is safer,
  especially for the App Store, where guideline 5.2 rejects apps that use other companies'
  trademarks without permission.
* **Security, please act:** the zip includes **`The Calculator Store MacbookM1.p12`** and
  **`certificadoprogramador.p12`**. These are Apple code-signing identity files and probably
  contain private keys. I did **not** open them. They should never be inside a project
  folder, git repo or shared zip. If this zip has gone to anyone else, revoke those
  certificates in the Apple developer account and issue new ones. The new project will
  **not** copy them.
  *Update 2026-10-10 (Jose):* the zip was made today and sent only to Cody, so the files
  were never shared and need no revoking. They are still not opened or copied.
* The Word/HTML "documentation" is a saved chat and has nothing useful for the new app.

## 5. Options

Common points for every option:
* **ROM and firmware legality:** the app ships **no HP code**. As in our public simulator,
  the user picks **their own CE firmware `.bin`**, or for option A1 their own Nut ROM (it
  can be taken out of their own CE firmware file). Jose's own custom firmware builds can be
  loaded the same way.
* **VoyagerSave in and out:** open/save `.15c` / `.16c` 2,048-byte files, and import from or
  export to the real calculator over USB with the VoyagerInterface protocol (`0xFE` / `'C'`).

### A1. Native Nut-CPU emulator (nonpareil style) running the original ROM

* **What the user gets:** a classic HP-15C / HP-16C that runs the original ROM. **Our CE
  extras are lost**: stopwatch, service/speed menus, 16C in-dump extended memory, 15.2
  double memory and battery screen. Those live in the ARM wrapper, not in the Nut ROM.
* **What's needed:** a Nut CPU core (about 1–2k lines of C) plus a converter between the CE
  2 KB image and Nut registers/RAM. We know part of the layout; the CE wrapper's chip
  selection (`chip_base` / `new_select`) differs from a real Voyager, so the converter is
  tricky and may never match our extended 16C memory.
* **Licence:** nonpareil (Eric Smith) is GPL. Copying it means a GPL app, which conflicts
  with Mac App Store terms. Writing our own Nut core avoids that.
* **Effort:** medium. **Risk:** wrong memory conversion, behaviour that differs from the CE,
  and no support for our firmware features.

### A2. Native emulator of the ARM CE firmware (recommended core)

* **What the user gets:** the **real CE behaviour, including Jose's custom firmware**
  (menus, stopwatch, extended memory). A real-calculator 2 KB dump loads **byte for byte**,
  exactly as in our Python runner, so "carry on where the calculator left off" just works.
  Save and export are the same in reverse.
* **What's needed:** a small **Cortex-M4 Thumb-2 interpreter in C**. The firmware is 112 KB
  and uses about 176 distinct instructions, with no floating point to speak of. We also need
  simple models of the hardware our `wholecalc.py` already imitates: key matrix GPIO,
  10 ms timer, sleep, ADC, LCDCA (for the display) and the clock registers. To start, the
  "program runner" style (call `0x893A` per key, read the display from Nut RAM) is much less
  work than the whole-calculator model. Our Python simulator becomes the **reference test**:
  same firmware, same keys, same results.
* **Licence:** a fresh interpreter written by us has no Unicorn/QEMU and no GPL. Our
  simulator code is Jose's own (GPL-2.0) and he can reuse or relicense his own code.
* **Effort:** program-runner core 2–3 weeks of focused work. Whole-calculator model
  (power-on, menus, stopwatch, real timing feel) another 2–4 weeks. SwiftUI front end and
  keyboard 1–2 weeks.
* **Risk:** emulator bugs, which we catch by comparing with Unicorn. Firmware addresses
  differ per model and build, so we keep the fingerprint check from `firmware.py`.

### B. Remote front end mirroring the real calculator

* **What the user gets:** the Mac window shows the **real** calculator's display, and mouse
  or keyboard presses go to the real calculator over USB.
* **What's needed:** HID key bytes plus `'Q'` display polling (§2), an LCD segment map, and
  the existing HID code. Small code size.
* **Effort:** 1–2 weeks **if** the hardware test goes well.
* **Risk:** high uncertainty. Untested commands, behaviour in HID mode (live LCD, long
  programs, battery), possible interaction with our key debounce code. It does not work
  without a calculator, and it is not a simulator.

### C. Combination

A2 as the main app, plus a "Connect to calculator" **remote mode** (B) added later only if
the hardware test passes. The window and keyboard are the same; only the engine behind them
changes (simulator or real device).

### Distribution (all options)

| | Direct download (Developer ID, notarised) | Mac App Store |
|---|---|---|
| Sandbox | Not required | **Required** (`com.apple.security.app-sandbox`) |
| USB HID | Works as VoyagerInterface does today | Needs `com.apple.security.device.usb` in the sandbox. IOHIDManager on a vendor HID device usually works, but must be tested. Apple review may ask why. |
| User firmware file | Normal file open | Fine via `NSOpenPanel` (user-selected file read access); keep a security-scoped bookmark to reopen |
| Emulator / JIT | Not an issue (A2 is an interpreter, no JIT) | Allowed, but "emulator that needs a firmware file from elsewhere" and **HP trademarks** are review risks (guideline 5.2) |
| GPL code | Fine | **Avoid** (App Store terms conflict with GPL) |
| Already done by Jose | Yes: VoyagerInterface was notarised | No |

**Suggestion:** first release as a notarised direct download from The Calculator Store
website. Design it sandbox-ready from day one so the App Store stays possible later.

## 6. Recommendation and phased plan

**Recommended: A2 core with VoyagerSave import/export (C later).**

| Phase | Content | Done when |
|---|---|---|
| **M0 (first small milestone)** | C library `voyagercore` (Thumb interpreter + program-runner harness for the **HP-16C CE**), built and tested **on the box** against our Python runner. Load a firmware `.bin`, load `pi-1010-ready.16c` or `miller-rabin-ext-ready.16c`, type `2147483647 GSB A`, read the display, dump 2 KB. | Same display text and **byte-identical** 2 KB dump as `voyagersim.py` |
| M1 | Minimal SwiftUI Mac app: drawn keyboard (mouse + computer keys), text LCD, Open/Save `.16c`, choose firmware file. | Jose runs it on his Mac and gets the same results as the calculator |
| M2 | USB: "Import from calculator" / "Export to calculator" using the VoyagerInterface HID code, moved off the main thread, with a real **byte compare** after a restore and a backup before every export. | A real calculator round trip works |
| M3 | HP-15C CE support (dump base is also `0x20000018`) and the 15C memory viewer from `voyager-src`. | 15C dumps load and resume |
| M4 | Whole-calculator model in C (power-on, service menu, stopwatch, battery screen), LCD segment rendering. | Matches `wholecalc.py` self-tests |
| M5 (optional) | Hardware test of HID keys + `'Q'`, then remote mode (B). | Only with Jose's go-ahead on a test calculator |
| M6 | Artwork, help, notarised release; App Store review afterwards if wanted. | |

## 7. Questions only Jose can answer

1. Restore to calculator **is** in VoyagerInterface and VoyagerSave (and was used on your
   16C). Should the new app export to the calculator, or is import-only safer for customers?
2. Have the two `.p12` certificate files been shared with anyone? If so, revoke them.
3. Which firmware should users load: only your custom builds, stock HP CE firmware, or both?
   Where would a customer get the file? (Does HP or the CE maker publish it?)
4. Is there any agreement with HP or the CE maker about using "HP-15C" / "HP-16C", the look
   or photos? Otherwise we use a neutral name and our own drawing.
5. Direct download only, or must it be in the Mac App Store?
6. Which models first: 16C, 15C (15 and 15.2), or both? Is the 12C (also in `/workspace`) wanted?
7. May we, in a later phase, test the HID key and `'Q'` display commands on a spare calculator?
8. Free, paid, or bundled with the calculators you sell? Licence of the app: closed, or GPL
   like the simulator?
9. Is a Windows version wanted too? There is a Windows VoyagerInterface/VoyagerSave. If so,
   a C core helps reuse.
