<!-- SPDX-License-Identifier: MIT
     Copyright (c) 2026 José González Divassón -->
# VoyagerCalc for Linux (and later Windows): port plan

Status: Phase 1 (survey, plan, running skeleton) done 2026-10-15. Code: `linux/` (Qt 6 + C++17 around the unchanged C core).
Order of work: **Linux first, Windows second** (same Qt code; Windows needs only a HID transport, an installer and signing).

## 1. Decisions in one paragraph

Qt 6 Widgets, C++17, CMake. The emulator core (`core/`, plain C11) is used as is, as a static library built by the
same CMake project. The Swift app logic is rewritten in C++ **only where the core does not already do it**: the core
already decodes registers, stack, the program listing, the HP-15C memory pool and matrices, display cells and
memory images, so the Qt app is mostly glue, drawing and documents. Qt gives us, for free, things the Mac app
hand-rolls (PDF with embedded subset fonts: `QPdfWriter`; JSON; file dialogs; settings). USB goes through a small
transport interface; Linux = `hidraw`, Windows = Win32 HID later. Users never need `sudo` to run the program.

## 2. What we have (survey)

| Part | Where | Size | Port effort |
|---|---|---|---|
| Emulator core (ARM Cortex-M4 SAM4L, Nut ROMs, LCD, memory, inspector, pool15, matrices, program listing, SHA-256) | `core/src/*.c`, `core/include/voyager_core.h` | ~2.1k lines C11, opaque `vc_calc*`, no OS calls | **none** (already builds with clang; add MSVC check for Windows) |
| Core tests vs Python simulator, pool15 expected values | `core/tests/` | 5 C tests, `pool15_expected.txt`, `fixed.txt`, random sequences | reuse as is (needs firmware kept outside the repo) |
| Engine / machine glue (boot, real-time thread, key hold rules, chords, model switch, memory put/get) | `Core/CalculatorMachine.swift`, `CalculatorEngine.swift`, `VoyagerCalculator.swift`, `KeyChords.swift` | ~800 lines Swift | rewrite in C++ (`Emulator`, `EngineWorker` exist as skeleton) |
| Models, key layouts, shortcuts, photo-face geometry, hit-testing, legend zones | `Models/*.swift`, `KeyZones.swift` | ~600 lines (half generated) | rewrite; geometry **generated** from `art/faces/geometry.json` (done: `linux/tools/gen_face_geometry.py`, `FaceModel.h` port of hit-testing, tested) |
| LCD drawing | `Views/LCDView.swift` | 133 lines | ported (`LcdPainter.cpp`) |
| Views: face, keys, flyout inspector, program info, pool/matrix views, welcome, menus | `Views/*.swift`, `VoyagerCalcApp.swift` | ~2.2k lines SwiftUI | rewrite as Qt Widgets (see section 4) |
| Program analysis (labels, registers, flags) | `Core/ProgramAnalysis.swift` | 251 | rewrite (pure logic, port 1:1) |
| Program document (.voyagerdoc JSON, notes, export names) and PDF | `ProgramDocument*.swift`, `ProgramDocModel.swift`, `PDFWriter.swift`, `TrueTypeFont.swift`, `PDFFontMetrics.swift`, `HP15CKeyGlyphs.swift` | ~1.3k | document model + analysis: rewrite. PDF: **replace** hand-written writer + TrueType subsetter by `QPdfWriter` (embeds subset TrueType fonts, ToUnicode); spike in M4, fallback = port `PDFWriter` |
| Firmware store, saved state, memory files (.12c/.15c/.16c = 2 KB VoyagerSave) | `FirmwareStore.swift`, `SavedState`, `MemoryFile.swift` | ~250 | rewrite (QStandardPaths, QSettings; trivial) |
| USB protocol (VID 03F0, PID 1341, 64-byte reports, dump 0xFE, write `C` in 32-byte blocks, merge writable region 0x70..0x7EF, 15C flag 8 handling, read-back verify x3, backups, warnings) | `Core/CalculatorLink.swift` (197), `App/USBHIDTransport.swift` (192, IOKit), **and** `Firmware/VoyagerInterface-Linux/src/voyagerinterface.py` (`HidrawTransport`, `Link`, `merge`, `warnings_for`) | | port `Link` logic from Swift/Python (identical protocol, two tested implementations); new C++ `HidrawTransport` |
| Fonts | `app/Resources/Fonts/*.ttf` | 2 files | embed in Qt resources (done in `voyagercalc.qrc`), `QFontDatabase::addApplicationFontFromData` |
| Faces | `app/Resources/Faces/face_*_nolcd.png` | 3 PNG | reuse, same files (already in the Qt resources) |
| Test vectors | `app/Tests/Fixtures/*.15c/.16c`, `pool15/*.bin`, Python USB tests + `tests/data` | ~140 Swift tests, 3 C suites, Python tests | reuse the data, re-express assertions in QtTest |

## 3. Reuse vs rewrite, concretely

**Reused as is:** all of `core/` (including `vc_inspect_*`, `vc_inspect_program`, `vc_inspect_pool15`, matrices,
`vc_load_memory`/`vc_save_memory`, `vc_display_*`, `vc_capabilities`, `vc_firmware_*`), face PNGs, fonts, `art/faces/geometry.json`,
all test fixtures and expected-value files.

**Rewritten in C++ (new, in `linux/src/`):**
1. `Emulator` (RAII over `vc_calc`), `EngineWorker` (own thread, 10 ms real-time ticks, turbo, key min-hold 80 ms) — **exist**.
2. `CalculatorMachine` layer: boot (ON + clear "Pr Error" — exists), power on/off, chords (g-ENTER-ON service menu, f-ENTER-ON USB mode), model switch via the firmware's own menu, put/get memory (turn off to read, back on), saved state.
3. `Models`: `KeySpec`, shortcuts, legend zones (f/g click areas), per-model annunciators (exists), file types.
4. `ProgramAnalysis`, `ProgramDocument` (JSON via `QJsonDocument`, same `.voyagerdoc` schema as the Mac app so documents travel between platforms), export-name memory.
5. `CalculatorLink` + `HidTransport` interface (section 5), memory merge/verify/backup/warnings.
6. `FirmwareStore` / `SavedState` (app data folder; user's own firmware copied there, **never** into the program or a repo).
7. All widgets (section 4).

**Not ported:** iOS-only code, SwiftUI specifics, Mac sandbox/bookmark logic, `HardwareKeyRouter` (Qt key events replace it).

## 4. Qt UI structure (simple, end-user first)

One main window, no preferences maze. Everything an end user needs is reachable from the face and four menus.

- `MainWindow`: central `CalculatorWidget`, right-hand **flyout** `InspectorPanel` that slides open (View ▸ Show registers & program, window grows like on the Mac), menu bar, status line for plain-language messages.
- `CalculatorWidget` (**skeleton exists**): photo face, live LCD, mouse press/release = key down/up, hover hint with shortcut, f/g legend click zones (`KeyZones`), keyboard input from per-model shortcut tables (the Mac `Model*.swift` lists; skeleton has the common keys), chords for ON combinations, focus-loss releases keys, HiDPI via device-pixel-ratio-aware scaling.
- `LcdPainter` (**exists**): ten slanted 7-segment digits, points, comma tails, minus, annunciators (same measured geometry as `LCDView.swift`).
- `InspectorPanel` (tabs): *Registers* (stack X Y Z T, LAST X, I, R0-R19…, 16C word size / base, 12C financial), *Program* (listing from `vc_inspect_program`, current step, program analysis: labels, registers, flags), *Memory* (15C pool bar, matrices A–E grids, Complex tag). Data from `vc_inspect_*` at 10 Hz on the engine thread, delivered as plain structs.
- `FirmwareLoader`: first-run welcome card ("Choose your calculator firmware"), File ▸ Choose Firmware…, drag-and-drop a `.bin`, checksum + model shown, clear messages from `vc_last_error()`; HP original 12C runs with limits (greyed features, as 0.6.6).
- `ModelChooser`: Calculator ▸ Model (12C / 15C / 16C) for multi firmware, using the firmware's own switch; confirmation + automatic memory backup before a switch that clears memory.
- Menus: **File** (Open memory…, Save memory…, Export program document (PDF)…, Quit), **Calculator** (Power, Model, Reset, Turbo, Read from calculator (USB), Write to calculator (USB), Fix USB permissions), **View** (flyout, zoom), **Help** (About with font credits: key-cap font by Eric Rechlin, display font by Torsten Manz; MIT licence; firmware notice).
- **PDF export:** `ProgramDocumentPDF` re-implemented with `QPdfWriter` + `QPainter`/`QTextDocument`, always using the two bundled fonts (HP15CSimulatorDisplay / Keys) with the key-legend glyph mapping from `HP15CKeyGlyphs.swift`.
- Look and feel: native Qt style, no custom theming; the face photo is the identity. No telemetry, no network.

## 5. USB HID transfer

```
class HidTransport {            // linux/src/usb/HidTransport.h
  virtual bool open(QString *why) = 0;      // finds 03F0:1341, explains the failure in plain words
  virtual void close() = 0;
  virtual bool write(const uint8_t report[65]) = 0;   // report id 0 + 64 bytes
  virtual bool read(uint8_t report[64], int timeoutMs) = 0;
  virtual QString permissionHelp() const = 0;
};
```
`CalculatorLink` (dump 0xFE, write `C` 32-byte blocks, merge rules, flag-8 handling, verify x3, backup, warnings) is transport-independent and
is tested with a **fake transport** replaying the existing Swift/Python test data.

- **Linux (`HidrawTransport`)**: discovery by scanning `/sys/class/hidraw/*/device/uevent` for `HID_ID=0003:000003F0:00001341` (as `find_hidraw()`), open `/dev/hidrawN` with `poll()`+`read()`/`write()`, no libusb, no hidapi. The calculator must be in USB memory mode (f-ENTER-ON); the app tells the user.
- **Permissions (fool-proof):** udev rule `99-voyagercalc.rules` = the VoyagerInterface rule (`MODE="0660", GROUP="plugdev", TAG+="uaccess"`). On systemd desktops `uaccess` alone gives the logged-in user access immediately, no group change, no re-login. The installer installs it once; if the device is already plugged in it re-triggers udev.
- **"Fix permissions" button** (shown only when open() fails with EACCES): runs `pkexec /opt-or-home/voyagercalc/fix-usb-permissions.sh` (graphical password prompt, installs the rule, reloads udev, `setfacl` for the already-connected device; the same steps as `fix_script()` in `voyagerinterface.py`). If pkexec is absent: shows the one copy-paste `sudo` command in a dialog with a Copy button.
- **Windows later (`WinHidTransport`)**: `SetupDi*` + `HidD_*` + `CreateFile` + overlapped `ReadFile/WriteFile` (about 200 lines, no driver needed; HID class driver). Same interface, CMake `if(WIN32)` selects it. hidapi is the alternative (BSD/GPL dual, vendored) — only if the raw Win32 route misbehaves.

## 6. Build system

CMake ≥ 3.21, Ninja, C11 + C++17, Qt 6.4+ (Debian 13 ships 6.8, Ubuntu 24.04 ships 6.4). Targets: `voyagercore` (static, from `core/src/*.c`),
`voyagerui` (static: engine, widgets, link, documents), `voyagercalc` (executable), QtTest executables registered with CTest.
Windows: same CMakeLists (MSVC; core compiles as C11 — verify `<stdatomic>`/POSIX bits, there are none expected; `m` library guarded). `linux/` will be
renamed `qt/` when the Windows build lands (the code is not Linux specific except `usb/HidrawTransport.cpp` and packaging).

## 7. Packaging for Linux

Goal: a user downloads one file, runs one command (or double-clicks), and it works; no `sudo` to run, no manual group edits, no firmware inside.

1. **Release archive** `voyagercalc-linux-x86_64-<version>.tar.gz` containing: `voyagercalc` + the Qt libraries it needs (bundled via `linuxdeploy --plugin qt` style layout, dynamic linking, LGPL-compliant with Qt's licence texts and a relinking note), fonts/faces (inside the binary as resources), `install.sh`, `uninstall.sh`, `99-voyagercalc.rules`, `fix-usb-permissions.sh`, `README.txt` (4 lines).
2. **`install.sh`** (runs as the *user*, not as root): copies to `~/.local/opt/VoyagerCalc`, writes the `.desktop` file (Applications menu and Desktop icon), icon, `~/.local/bin/voyagercalc`. Then **one** privileged step through `pkexec` (graphical prompt) or `sudo` fallback: install the udev rule to `/etc/udev/rules.d/`, reload, trigger for an already-connected calculator. Prints plain results ("USB access ready. You can start VoyagerCalc from the Applications menu."). Idempotent; `uninstall.sh` reverses it.
3. The app itself never needs root. If the udev step was skipped or fails, the **Fix permissions** button (section 5) repeats it.
4. Later options (not in v1): AppImage (same bundle, one file), `.deb`, Flatpak (needs `--device=all`/udev on the host, so the script route stays for USB).
5. Distros to test first: Debian 13 and Ubuntu 24.04 (GNOME, X11 and Wayland), plus Fedora latest; the bundle makes Qt independent of the distro (needs only glibc ≥ 2.31 from the build machine — build in an Ubuntu 22.04 container).

## 8. Test strategy

- **Core:** unchanged C suites (`core/tests`), run in CI against the user's firmware kept outside the repo.
- **Logic ported from Swift:** each Swift test file gets a QtTest twin using the same fixtures: `Pool15Tests` (80 dumps vs `pool15_expected.txt`), `InspectorTests`, `CalculatorLinkTests` (19; fake transport), `ProgramDocTests`, `ExportNamesTests`, `LegendClickTests` (hit-testing, **started**: `tst_facemodel`), `ModelSwitchTests`, `FirmwareLoadTests` (synthetic image generator), `MemoryDocTests`, `FontPDFTests` (PDF contains the embedded fonts, text extractable).
- **USB:** Python tests of VoyagerInterface (`tests/data` synthetic `.15c/.16c/.bin`) become the golden vectors for merge/verify; hidraw transport tested with a `socketpair`/pty fake and, on a real machine, a manual checklist.
- **UI:** offscreen rendering (`QT_QPA_PLATFORM=offscreen`, `QWidget::grab()`) for screenshots compared with golden images for the three faces (like the Mac `SnapshotTests`), plus `QTest::mouseClick/keyClick` for key input (**started**: `tst_widget`).
- **Rule:** tests needing firmware read it from `VOYAGERCALC_TEST_FIRMWARE`/`…_DIR` and skip when absent; nothing HP-owned is committed.
- CI: GitHub-free for now (local script `linux/tools/run-tests.sh`, later a self-hosted runner/Actions when Jose allows).

## 9. Milestones and estimates

Estimates are focused working days (agent coding + one Jose review round per milestone).

| M | Content | Days |
|---|---|---|
| M0 | **Done:** CMake project, core linked, face + live LCD from the emulator, mouse/keyboard, hit-test port, 3 test suites, offscreen screenshot | 1 |
| M1 | Calculator parity: model data + full keyboard map + f/g legend click zones, chords/power/reset, model chooser, firmware loader + welcome, saved state, About/fonts credit, window sizing/zoom | 5 |
| M2 | Inspector flyout: registers, program listing + current step, pool bar, matrices, 16C/12C variants, turbo | 6 |
| M3 | Program analysis + `.voyagerdoc` + PDF export with embedded fonts (QPdfWriter spike first) + memory files open/save | 6 |
| M4 | USB: transport interface, `CalculatorLink` port with fake-transport tests, hidraw transport, read/write/backup/verify UI, Fix permissions | 5 |
| M5 | Linux packaging: bundle Qt, `install.sh`/`uninstall.sh`, udev rule, `.desktop`, tested on Debian 13 + Ubuntu 24.04 + Fedora VMs | 4 |
| M6 | Polish: hi-DPI, Wayland check, screenshots tests, docs/README, 0.7.0-linux release candidate | 3 |
| | **Linux total** | **≈ 30 days** (about 6 calendar weeks at a few hours a day of Jose's review) |
| W1 | Windows: MSVC build, `WinHidTransport`, Win11 (Parallels) test | 4 |
| W2 | Windows installer (MSIX or Inno/NSIS), Azure Trusted Signing integration, SmartScreen check | 4 |
| | **Windows total** | **≈ 8 days** |

## 10. Risks

- Qt LGPL: dynamic linking only, ship licence texts and a link to Qt sources; never static-link Qt.
- Distro Qt differences (Wayland HiDPI, native dialogs): mitigated by bundling Qt.
- QPdfWriter output differs from the Mac PDF (fonts embed fine; page geometry/typography must be re-tuned): spike in M3 before committing.
- Real-time engine timing on Linux schedulers (10 ms ticks): the worker catches up in whole steps and caps catch-up at 100 ms; tested on the skeleton; revisit if keys feel laggy.
- hidraw permissions on non-systemd or very minimal desktops: covered by the plugdev group in the rule and the copy-paste fallback.
- Photo faces: product photos (current Mac faces) — keep using the same files unless Jose wants vector faces later.

## 11. Open questions for Jose

See the report; the answers are folded into this document when received.

---

## Status after the first test tarball (2026-10-16)

**Done (M1–M3 + packaging):** full Qt UI (12C/15C/16C photo faces with LCD, per-model keyboard maps, Shift=f / Alt=g, right-click latch, model chooser with confirmations
and "Save Backup First…", firmware loader/welcome card with drag and drop, flyout inspector with registers / program / pool bar / matrices, menus, About with font credits),
USB link (hidraw, read/write/backup/verify incl. flag 8, udev rule, "Fix USB Permissions" via pkexec with a copy-paste fallback), documentation PDF and text export with the
embedded fonts (QPdfWriter, A4/Letter), memory files, notes files, saved state, tarballs with install.sh / uninstall.sh.

**Tests (all offscreen):** analysis 7, inspector 11, machine 19, link 21, usb 9, pdf 6, widget 9, app 17 (+1 optional skip). The same suites pass for the aarch64 build under qemu-user.
Screenshots: docs/linux-shots/.

**Not testable on the box:** a real on-screen desktop session (Wayland/GNOME), the pkexec password dialog, real /dev/hidraw and a real calculator, Fedora, a real Debian VM install.
(An x86_64 build was run against a real X server, Xvfb, from the unpacked tarball with only the bundled Qt.)

**Build notes:** Jose's Mac is arm64, so a Debian VM in Parallels is aarch64: the aarch64 tarball is the one to test. It is cross-built on the box (clang --target=aarch64-linux-gnu,
Debian arm64 sysroot, official Qt 6.8.3 arm64, host Qt tools; see linux/tools/cross). The official Qt arm64 and x86_64 libraries need glibc 2.38 or newer: Debian 13 / Ubuntu 24.04+.
Debian 12 would need Qt built from source (later). Tarball: `python3 linux/packaging/build-tarball.py ...` (see its header).
