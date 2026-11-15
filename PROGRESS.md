# VoyagerCalc progress

Core (milestone 1) details: `core/PROGRESS.md`. Multi firmware report: `docs/MULTI-FIRMWARE.md`.

## Milestone 2: the SwiftUI app (2026-10-10, Europe/Madrid)

Done on the box:
- [x] MIT `LICENSE`; SPDX MIT headers in every core and app source file.
- [x] Swift wrapper for the C core, plus `CalculatorMachine`:
  - boot
  - save and restore the 2 KB memory (the calculator is turned off for the copy, as the firmware keeps live registers in the CPU)
  - a quick click is held at least 80 ms of calculator time
  - chords
  - the multi-firmware model switch, remembered across launches
- [x] `CalculatorEngine`: own thread, real time (10 ms per 10 ms), turbo, display snapshots to the UI.
- [x] Model abstraction as data: 16C, 15C and 12C faces (legends, key codes, shortcuts, colours, annunciator bits measured on the LCD, file type). The face follows the running ROM, or the user picks one.
- [x] SwiftUI app sources:
  - drawn calculator: landscape 4×10 and portrait 2×(4×5); LCD from segments with points, commas, minus and annunciators
  - hover shortcuts
  - Mac / iPad hardware keyboard (Shift = f, Option = g)
  - firmware picker (bookmark on Mac, copy on iOS)
  - `.16c/.15c/.12c` open/save (fileImporter/fileExporter, AirDrop / open-in)
  - state restore
  - turbo
  - About with the "not affiliated with HP Inc." line
  - menus
- [x] Xcode project, hand-written by `app/tools/genproj.py`, checked with a pbxproj parser. Targets: VoyagerCalc-macOS, VoyagerCalc-iOS, VoyagerCalcTests (macOS, no host app). Shared schemes. `project.yml` for XcodeGen too.
- [x] `swift test` on the box (Linux, Swift 6.2; core + wrapper + models): 8/8 pass. These cover Miller-Rabin through Swift in the whole-calculator engine (`1 d`, memory = Python reference), save/restore, quick click, multi switch + restore in 16C mode, real-time pacing, and model data.
- [x] Core tests still identical (`core/tests/run_all.sh`).
- [x] Box preview screenshots in `screens/preview-*.png` (Pillow port of the drawing; display contents from the real core).

## Photo faces (2026-10-10 evening, Europe/Madrid)

> **Done in 0.5: the HP logo badge on the photo faces is replaced by the three-panel logo.**
> Still open: the "Collector's Edition" script on the 15C / 16C faces (see the 0.5 notes). Also confirm the rights to the
> 15C CE / 16C CE front pictures. They look like press renders (see `art/SOURCES.md`).

- [x] Best straight-on front photo per model taken from thecalculatorstore.com, originals untouched in `art/originals/`, URLs + checksums in `art/SOURCES.md`. All three models have a usable photo. The 16C is the smallest (815 px across the calculator).
- [x] Pipeline `art/tools/make_faces.py`: rectify (12C keystone corrected; 15C / 16C were square), crop to the body with transparent rounded corners, 2000 px wide faces, and empty-LCD versions (glass repainted from a fit of its own shading).
- [x] All 39 key caps and the LCD window measured per photo (normalised), generated into `app/Sources/Models/PhotoFaceGeometry.swift`. `PhotoFace` gives cap rectangles, non-overlapping hit areas (cap + its gold legend + half the gaps) and hit-testing.
- [x] `PhotoFaceView`: photo + live display on the empty glass, with the digit size / place measured on the real LCD. A pressed key sinks and darkens. Hover shortcuts and accessibility as on the drawn keys. TURBO badge under the glass.
- [x] Settings: **Face → Photo / Drawn** (Mac menu bar and the ⋯ menu; default Photo, stored in UserDefaults). The drawn face stays as the fallback, and is also used if a face image is missing.
- [x] iPhone portrait: keeps the stacked drawn face (the landscape photo would be too small to tap, and a rotated photo is the same as turning the phone). The photo is used in landscape: Mac, iPad, iPhone sideways.
- [x] Faces bundled as resources in all three Xcode targets (`app/Resources/Faces/`, `genproj.py` + `project.yml` updated). The snapshot test also renders the photo faces.
- [x] `swift test` on the box: 10/10 pass (2 new PhotoFace tests: every key has a rectangle, areas don't overlap, centre and legend hits land on the right key, ENTER spans two rows).
- [x] Box previews updated: `screens/preview-*-photo*.png` (+ drawn portrait / fallback). The earlier previews are kept as `*_old.png`.
- [x] Mac build of the new view: done, see below.

## Mac build (2026-10-10 23:00–23:10, Europe/Madrid, mac.home)

MacBook Air M4, macOS 27.0.1, Xcode 27.0 (27A266a), SDKs macOS / iOS / iOS Simulator 27.0.
xcode-select points to CommandLineTools, so every command used
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` (xcode-select was not changed).
Project in `~/Developer/VoyagerCalc/` (new folder; nothing there before).

- [x] macOS target, Debug: **BUILD SUCCEEDED** on the first try, with no errors and 3 warnings. I fixed the warnings on the box and rebuilt to 0 warnings:
  - `AppModel.start`: the outer dispatch closure now captures `self` weakly too.
  - `VoyagerCalcApp`: `onChange(of:)` now uses the two-parameter form (macOS 14 / iOS 17).
  - `HardwareKeyboard`: `MainActor.assumeIsolated` now returns a `Bool`, not the non-Sendable `NSEvent`.
- [x] `xcodebuild test` (macOS, firmware from `~/Firmware`: B7B7 + HP12c-multi.bin): **11/11 passed**. That covers Machine 5, ModelData 3, PhotoFace 2, Snapshot 1 (13 PNGs). Real SwiftUI renders are in `screens/mac-real/`.
- [x] macOS Release build (universal arm64 + x86_64), ad-hoc signed (`Signature=adhoc`, hardened runtime, sandbox entitlements), copied to `~/Developer/VoyagerCalc/build/VoyagerCalc.app`.
- [x] iOS target for the simulator (`generic/platform=iOS Simulator`): **BUILD SUCCEEDED**, 0 warnings. No iOS simulator runtime is installed (`simctl list runtimes` is empty), so the app was built but not run in a simulator. I didn't download a runtime.
- [x] The box source is identical to what built (checksums of app/Sources, Tests, Resources, xcodeproj, core/src, core/include, Package.swift match).

Not started (waits for Jose): multi firmware with Path-C extended memory in 16C mode.

## 2026-10-11 — Registers & program inspector (v0.3), new app icon

Core (API v2, read-only): `vc_inspect`, `vc_inspect_stack`, `vc_inspect_register`, `vc_inspect_program`
(core/src/inspect.c, opcode tables core/src/optables.h generated from the firmware by
core/tools/gen_optables.py). Reads only the 2 KB memory window (live X = Nut CPU M register,
Nut RAM for the rest); never writes, never runs code. `vcore --inspect --list` prints them.
- HP-16C: dedicated Path-C (B5B5/B7B7), stock layout, and the E3E3 multi's 16C mode (Path-C).
  Stack X/Y/Z/T, LAST X, I, R0..Rn (count follows WSIZE: 616 at WS16, 139 with Miller-Rabin),
  base, WSIZE, complement, flags 0-5, FLOAT, program listing (keycodes + mnemonic), line, running.
- HP-15C: 15.0 (C8C8) and 15.2 (E3E3 multi): stack, LAST X, I, R0..R(DIM), flags, listing incl.
  two-byte instructions, line.
- HP-12C: stack, LAST X, n i PV PMT FV, R0..R.9. Program listing not decoded yet.
Tests: core/tests/test_inspect.c (4185 checks: Miller-Rabin 117 lines keycodes+mnemonics on Path-C
and stock firmware vs blog-prime listing, phi E+D 84 lines, registers after the run, SST/BST/GTO,
R/S running state and live pointer, R615 at WS16, bases/complements/FLOAT, inspection changes
nothing and a run with inspection == a run without, multi 12C/15C/16C, 15C 15.0);
core/tests/compare_inspect.sh (C core vs the Python simulator's view of the registers, identical);
Swift InspectorTests (4). core/tests/run_all.sh: all pass. swift test: 14 pass (box); Mac: 16 pass.
App: Registers + Program inspector (changed values flash, decimal under/tooltip, BIN grouped,
pointer row highlighted and auto-scrolled, green while running, 10 Hz, only while shown).
Mac: View > Show Registers & Program (⌘I), inspector column. iPad: inspector column. iPhone:
panel under the calculator (portrait) / beside it (landscape), so the keys stay usable.
App icon: art/icon (three bands, no HP logo) -> app/Resources/{macOS,iOS}/Assets.xcassets via
art/icon/make_appiconsets.py (iOS: opaque 1024, corners filled with the badge black).
HP logo badge on the photo faces: replaced in 0.5 (see below).

## 0.4: Model chooser, Keys menu, latched keys (2026-10-11)

- Core API 3: `vc_firmware_images()` finds the calculator images (Nut ROMs) in the flash image by their
  ROM header (words 1-4 = 04E 270 238 2EE, word 5 = model). E3E3 / HP12c-multi: 12C, 15C (15.2), 16C.
  15C 3-ROM builds (C5C5…C8C8): 15C, 15C (15.2), 16C. All 16C builds: 16C only.
- Model menu (Mac menu bar; Model submenu in the ⋯ menu on iOS): lists only those images, checks the
  running one, greyed for single-image firmware. Choosing one asks first ("Switching model clears the
  calculator's memory", with Save Backup First… / Switch Model / Cancel), then runs the calculator's
  own sequence through the core: off, g-ENTER-ON, 4, key under the label (top row 2nd / 4th / 6th key:
  same on E3E3 "12 15.2  16" and C8C8 "15 15.2  16"), clears Pr Error, and checks the new variant (error
  alert if it didn't change). The face (photo, legends, shortcuts) and the inspector follow at once; a
  switch made on the calculator itself is followed too. If a fixed keyboard was picked in settings,
  choosing a model goes back to Automatic.
- Measured: E3E3 clears memory on every switch (as its guide says). C8C8 clears it when switching to or
  from the 16C, but keeps it between 15 and 15.2. The tests check exactly that.
- Saved state is now per firmware file (State/calculator-<sha>.json), so each firmware comes back
  with its own memory and last chosen model.
- Keys menu: Service Menu (g-ENTER-ON), USB Mode (f-ENTER-ON; there's no USB in the app, so the
  calculator just turns on), Memory Reset (ON + −, asks first), Self-Test (ON + ×), Continuous
  Self-Test (ON + +), Keyboard Test (ON + ÷), Swap Decimal Point and Comma (ON + ., 12C/15C).
  All were tried on B7B7, C8C8 and E3E3 in all modes. With the keys held first and then ON, they work everywhere.
  On the 12C, ON first and then the key doesn't work.
- Latched keys: Mac ⌘-click or right-click → Hold Key Down; iOS long press (0.8 s, haptic tick). A
  latched key has a gold outline and stays pressed. Clicking it again, or pressing and releasing any
  other key, lets go of all of them. Latched keys are released 200 ms after the completing key,
  so g, ENTER (latched) + ON opens the service menu like the real chord. Firmware note: a key pressed
  within ~20 ms of turning off is taken by the power-off routine.
- 12C program listing: not done (not quick). Step 1 is at dump 0x7E6 and steps 2-8 at 0x7D8..0x7DE.
  Codes are not keycodes (digit d = d<<4|F, + = B4, STO 1 = 1C, PSE = C3), and the program pointer is
  kept in CPU registers while the calculator is on. That needs its own probing pass, like the 15C/16C tables.
- Tests: ModelSwitchTests (12): images, E3E3 all transitions, C8C8 transitions, single-image error,
  restore on launch, every chord, KeyLatch logic, latched chord. SnapshotTests.testModelChooserSwitchesTheFace
  (real AppModel + engine): 12C gold → 15C → 16C faces + inspector, latched g/ENTER + ON, then a
  switch made on the calculator back to the 12C. Box: swift test 26/26, core run_all OK. Mac: 29/29.
- Mac: ~/Developer/VoyagerCalc/build/VoyagerCalc.app (0.4, ad-hoc). Older builds renamed
  VoyagerCalc_old.app and VoyagerCalc-inspector_old.app. iOS simulator build OK.

## 0.4.1: the final app icon (2026-10-11)

- 0.4 shipped the first icon: the asset catalogs had been made at 00:02 from what is now AppIcon-1024_old.png
  (md5 cebe5734…), before the badge-glyph version was finished (00:11).
- The current AppIcon-1024.png (md5 4aeb943c245014625666402f11957a95). Running `python3 make_icon.py` again
  makes a pixel-identical file with the same md5. make_appiconsets.py was rerun from it. All 11 catalog PNGs changed. The Mac 1024 now has the
  same md5 as the source. The iOS image is opaque RGB with corners filled (18,18,18).
- The built app's AppIcon.icns and Assets.car (extracted on the Mac with iconutil and an AppKit script) match the
  new icon: mean pixel difference 0.00 at 1024 and 0.01 at 256, against 29.6 vs _old and 15.2 vs _old2.
  screens/mac-real/icon-in-app.png is the 512 extracted from the app.
- Mac: ~/Developer/VoyagerCalc/build/VoyagerCalc.app 0.4.1 (ad-hoc, touched). The 0.4 build was renamed VoyagerCalc_old2.app.

## 0.4.2 — program pointer band (2026-10-11)

- Program list: the current line now has a soft green full-width band (light: #D3F1D3 under dark text;
  dark: #2E5E3A under light text), a bit stronger while running (#B4E5B4 / #3A7D4A). The blue arrow is gone.
  Line number goes bold on the band; f/g prefixes use darker or lighter shades there so they stay readable.
- Checked the pointer against the calculator's own PRGM display on 16C Path-C (B7B7), 16C stock,
  E3E3 16C and 15.2, C8C8 15.0 and 15.2: SST, BST, GTO .nnn / GTO CHS nnn, line 000, wrap-around at both ends,
  fresh PRGM entry, inserting and deleting a line, run mode (next line = what PRGM shows), R/S stop, held SST.
  No off-by-one: the core's line was the displayed line in every case, and the listing row content matched the
  display's keycodes on every line. The only difference seen is passing: while SST is held and auto-repeating,
  the display can be one step behind for a single frame.
- Tests: KitTests/ProgramPointerTests (all six configs, every line plus 60 random SST/BST/GTO steps, run mode, R/S stop;
  VC_POINTER_SEED picks other random sequences), SnapshotTests.testPointerBandSnapshotsAndAppPointer (through
  AppModel + engine: highlighted line == displayed line after 25 random key steps; band snapshots).
- Note: a running 16C program sometimes misses a short (150 ms) R/S tap; the test taps again until it stops.

## 0.5 — final logo, badge replaced (2026-10-11)

- App icon: Jose's approved square logo `art/icon/AppIcon-square-1024.png` (md5 7a30200b02e2f15d964120c1a68d51ee,
  make_icon_square.py) is now the source of `art/icon/make_appiconsets.py` (the old script is
  make_appiconsets_old.py; AppIcon-1024.png is kept). Mac set: the file as is (square, its own slightly
  rounded corners and transparency, no squircle mask, no padding). iOS: opaque, corners filled with the
  frame colour #222222.
- Photo faces: the HP badge (12C/15C/16C) is covered by the same three-panel logo on all three faces,
  on exactly the measured badge square (`art/tools/badges.json`: about 147 px on the 2000 px faces). The badge
  plus a 7 px margin is first rebuilt as bare faceplate (the brushed metal of the same rows, level-matched
  to both sides), so no HP edges remain. Old faces kept as `art/faces/*_old.png`.
- Remaining HP marks on the faces (not removed yet): the "Collector's Edition" script under the badge on
  the 15C and 16C faces. The 12C face has none left. The key legends and layout are HP's design (no logo).

## 0.5.1 — real calculator link, plan milestone M2 (2026-10-11)

Calculator menu (macOS only), section "Real Calculator (USB)":
- **Read from Calculator**: reads the 2 KB Continuous Memory over USB HID (0xFE dump), then the
  same path as opening a memory file: the firmware-layout check, then "Load the memory from the
  calculator?" with Save Backup First… / Load Memory / Cancel.
- **Write to Calculator…**: takes the emulator's memory, reads the calculator's memory and saves it to
  `~/Documents/VoyagerCalc Backups/HP-16C calculator 2026-10-11 13.05.22.16c` (model found from the
  memory), asks "Write to the HP-16C?" naming the calculator's model and the emulator's (Write Anyway if
  they differ), writes the 64 'C' blocks, reads back and byte-compares (up to 3 attempts), reports
  "all 2048 bytes match" or the number of differing bytes and the first offset.
- **Save Calculator Memory to File…**: read only, to a file you choose.
- No calculator: "No calculator found. Connect the calculator by USB, turn it off, hold f and ENTER and press ON."

How it works:
- `Sources/Core/CalculatorLink.swift` (platform-neutral, in VoyagerKit): framing, reassembly, read,
  write + verify, timeouts (3 s per dump; no fixed sleeps on the main thread).
- `Sources/App/USBHIDTransport.swift` (`#if os(macOS)`): the IOKit calls of VoyagerInterface's
  HIDManager.swift (IOHIDManager VID 0x03F0 / PID 0x1341, SetReport output, GetReport input, report ID 0, 64 bytes).
- AppModel runs every transfer on a serial USB queue with a 25 s watchdog; a progress capsule shows at the
  bottom of the window. The 5 s settle after a write (as VoyagerInterface) happens on that queue.
- Firmware-layout check (new, also used by Open Memory File now): the image is loaded into a scratch
  calculator with the same firmware and model while it is off, then ON; the firmware shows Pr Error
  for another model's memory (or nothing for garbage), so nothing is loaded and the message says which
  model the memory belongs to when this firmware has it.
- Entitlements (app is sandboxed): `com.apple.security.device.usb`, plus a temporary exception for
  `~/Documents/VoyagerCalc Backups/` (fine for our builds; App Store would want a user-picked folder).
  Signing unchanged (ad-hoc).
- Tests: `KitTests/CalculatorLinkTests.swift`, a fake calculator that parses reports as the CE firmware's
  HID handler does: framing of 0xFE and 'C' reports, reassembly (63/32/17/1-byte chunks), bad length
  byte, overflow, no device, silent device and cut-off dump (timeouts), write + read-back, a dropped block
  retried, a persistent mismatch reported with count and offset; and the memory check (16C vs 15C vs 12C
  images on B7B7 / C8C8 / E3E3).
- Not tested on a real calculator from here: Jose will test it.
- Built and tested on the Mac 2026-10-11 16:22 (UTC+2): macOS and iOS simulator builds succeeded with no source changes;
  42 tests, 0 failures (11 of them CalculatorLinkTests). VoyagerCalc.app (0.5) was running, so 0.5.1 was delivered
  next to it as build/VoyagerCalc-0.5.1.app (ad-hoc, sandbox + device.usb + the Backups folder exception).

## 0.5.2 — memory check fix (2026-10-11)

- Bug (Jose): FinancePac (a long-proven 15C memory file) was refused by 0.5.1's new trial-load check:
  "the calculator would not start with it".
- Root cause: FinancePac, like every dump read from a real calculator over USB, was saved while the
  calculator was ON. Put into a calculator that is off, the first ON press turns it off (the image says
  "on"), so the display stays blank; the second ON shows "0,0000" with all 407 program lines. The 0.5.1
  check pressed ON once and took the blank display as "does not start". Model, ROM (15.0/15.2), timing and
  byte order were all fine. Every real file we have (25 .16c/.15c files) failed the 0.5.1 check the same way;
  our own test images passed only because the emulator saves them while off.
- Fix: the trial presses ON up to three times until the display shows something, then compares the
  registers / program area (image bytes 0x100..0x7DF) before and after: the firmware must keep them.
  Pr Error -> "rejected"; started but changed the memory (the 15C firmware silently cold-starts on a
  16C image) -> "changed"; nothing after three ONs -> "unreadable". All three now only warn: the alert has
  Save Backup First… / Load Anyway / Cancel, so a false positive can't block a load again. Only a file that
  is not 2048 bytes is refused.
- Tests: FinancePac.15c and five known-good .16c files in app/Tests/Fixtures; FinancePac fits the 15C on C8C8
  (15.0, 15.2) and E3E3 (15.2) and loads with 407 lines, and not the 16C / 12C; the .16c files fit the 16C
  (Path-C and stock) and not the 15C; images taken with the calculator on and off fit their own model on
  12C, 15C, 15.2 and 16C.
- Bug 2 (Jose): Read from Calculator on the real calculator: "The calculator stopped answering (0 of 2048
  bytes received)", while VoyagerInterface read it fine. Diff against HIDManager.swift: report type (Output for
  the command, Input for replies), report ID 0, 64-byte zero-padded reports, command in byte 0, 100 ms before
  polling, IOHIDDeviceOpen(None), GetReport polling were already the same. Differences: (1) VoyagerInterface
  is NOT sandboxed (its entitlements have no app-sandbox; hardened runtime only), VoyagerCalc is;
  (2) VoyagerInterface schedules the HID manager on a run loop (IOHIDManagerScheduleWithRunLoop), ours did
  not; (3) our transport did not log why GetReport failed. The open succeeded (otherwise the error would
  have been "access denied"), so the replies were what failed: GetReport not returning data, either refused
  in the sandbox or needing the scheduled manager. Not provable from here; the log will show which.
- Transport now: same calls in the same order as VoyagerInterface, manager scheduled on the USB queue
  thread's run loop, that run loop is run while waiting, plus an input-report callback as a fallback path
  (used only if GetReport never gives data). Every IOReturn and report is logged.
- USB log: Calculator ▸ Real Calculator (USB) ▸ Log USB Traffic (on by default) / Show USB Log in Finder.
  Sandboxed app: ~/Library/Containers/com.josegonzalezdivasson.VoyagerCalc/Data/Library/Logs/VoyagerCalc-usb.log;
  sandbox-off build: ~/Library/Logs/VoyagerCalc-usb.log.
- Sandbox-off diagnostic build for Jose's own USB tests: Resources/macOS/VoyagerCalc-nosandbox.entitlements
  (only device.usb), built with CODE_SIGN_ENTITLEMENTS overridden, same ad-hoc signing.

## 0.5.3 — Write to Calculator fix, 15.0 / 15.2 memory (2026-10-11)

See docs/BUG-0.5.2-ERR10-WRITE.md. Write keeps the calculator's live CPU state (0x00..0x6F) and
trailer, sends only changed blocks, verifies 0x70..0x7DF. Trial load probes g MEM on 15C models:
Error 10 = 15.2 double-memory image -> "Switch to 15C (15.2) and Load". Write confirmation warns
"set the calculator to 15C (15.2) mode first" when the emulator's memory needs 15.2.

## 0.5.4 — Write keeps the program top (2026-10-11)

0.5.3 kept 0x7E0..0x7FF from the calculator, but 0x7E0..0x7EF is the top of user RAM (15C program
lines 1-14, a 16C pointer register): an empty calculator got lines 1-14 = f LBL 0. User area is now
0x70..0x7EF (RAM map identical on C8C8 and E3E3), verified in full. See docs/BUG-0.5.3-PROGRAM-TOP.md.

## 0.5.5 — Click the gold / blue legends (2026-10-11)

Every key now has up to three click / tap zones (Models/KeyZones.swift): the gold legend above the
cap = f + key, the cap = key, the blue legend on the cap's lower front = g + key. Photo faces: the
key's hit area split at the cap top and at the top of the blue legend, measured on each photo by
art/tools/measure_labels.py (bottom 36.5% / 36.4% / 35.2% of a cap on 12C / 15C / 16C; generated
PhotoFaceLabels.swift, report art/faces/labels.json). Drawn faces: the gold legend strip and the
key's front. Zones tile each key's hit area, so neighbours never overlap (tested). A legend click
lets go of latched keys, then CalculatorMachine.pressShifted: the shift (skipped when its
annunciator is already lit: no f f; a pending other shift is replaced, f then g = g), then the key
held until the mouse / finger lifts. Hover shows a faint gold / blue highlight on the legend
(Mac). Option + key on the keyboard takes the same path (g legend). Diagrams: screens/hitzones-*.png
(art/tools/draw_hitzones.py). Tests: LegendClickTests (zones per face, LBL A on 15C and 16C).

## 0.5.6 — Program documentation (PDF / text), 12C listing (2026-10-11)

* Notes per program (Core/ProgramDocument.swift): title, author (empty by default), description
  ("## Usage" headings, "- " bullets), notes per label, name + meaning per register, notes per
  flag, comments per step. Saved as JSON "<memory file>.voyagerdoc" (File ▸ Save / Open Program
  Notes…); read automatically next to an opened memory file when the system allows it (always in
  the no-sandbox build; the sandboxed app uses the open panel). The current notes are also kept
  per firmware between launches.
* Comments store the step's keycodes and those of two neighbours on each side; when the program
  changes (lines inserted / deleted on the calculator, notes opened for an edited program) they
  are re-placed on the nearest step with the same keycodes whose neighbours match; one that fits
  nowhere is kept and flagged orphaned (listed in Program Info and the PDF).
* Detection (Core/ProgramAnalysis.swift, from the inspector's own decoder): labels defined and
  called (GTO / GSB / SOLVE / ∫, indirect via I), registers (STO / RCL / arithmetic, x≷, DSE /
  ISG, I and (i), 16C DSZ / ISZ / x≷I, 15C matrices A–E and RESULT, RAN#, 12C financial n i PV
  PMT FV), flags (SF / CF / F?), each with its steps. 12C: GTO targets as line numbers.
* HP-12C listing: core/src/inspect.c now decodes the 12C program (line 01 = byte 6 of dump
  0x7E0, then 7 lines per register downwards from 0x7D8; pointer and line count in 0x7E0 / 0x7E1),
  opcode table OP12 read from the firmware itself by tools/gen_optables.py (--fw12, 12C mode of
  E3E3), with 12C names (STO .2, RCL PMT, g GTO 05). The inspector lists it (two-digit lines).
* UI: inspector listing has a comment column (double-click or right-click a line to edit);
  File ▸ Program Info… (⇧⌘I) for title / author / description / label, register and flag notes;
  File ▸ Export Program Documentation (PDF)… (⇧⌘E), Export Listing as Text…, PDF Paper Size
  (A4 default, US Letter). iOS: ⋯ ▸ Program Documentation.
* PDF (Core/PDFWriter.swift + ProgramDocumentPDF.swift): pure Swift, standard PDF fonts, same on
  Mac / iOS / Linux tests. Page 1: title, model, firmware, memory file, steps, labels, date,
  author, description; then labels, registers and flags, the listing (step, display as in PRGM
  mode, keys with shift, comment; label lines banded). Header line and "Page n of N" on every
  page; no branding or copyright. Legend glyphs: Symbol font (Σ √ ∫ ≤ ≠ ← →), built superscripts
  (yˣ, SIN⁻¹), x̄ / ŷ accents, ≷ as a small > over <.
* Sample: screens/sample-program-doc.pdf (FinancePac 15.2, example notes marked "[example]"),
  screens/sample-program-doc-page1.png, screens/sample-program-doc-listing-page4.png.
* Tests: ProgramDocTests (FinancePac labels / registers / flags, Miller–Rabin 16C, 12C listing
  and targets, screen view, comment re-matching after insert + delete, PDF page count and text via
  pdftotext, plain text, glyph shaping), ProgramDocAppTests (Mac: comments follow a line keyed on
  the calculator, exports, snapshot mac-15c-program-comments.png).

## 0.5.7 — HP 15C fonts in the documentation PDF (2026-10-12)
- TrueType reader/subsetter (Core/TrueTypeFont.swift); the PDF writer embeds user fonts as Type0/CIDFontType2
  subsets with ToUnicode (text stays searchable). HP15CKeyGlyphs maps every 15C legend (face/gold/blue) to the
  key-cap font's character (screens/hp15c-key-glyph-map.png).
- Display column: seven-segment font for all models. Keys column: key caps for the 15C; 12C/16C keep text keys.
- Fonts are never bundled (no redistribution licence): loaded by file from ~/Firmware/Fonts or a remembered
  "Use HP 15C Fonts…" choice (security-scoped bookmark on macOS, container copy on iOS). See art/fonts/README.md.

## 0.6.0 (2026-10-12): HP-15C complex, matrices, memory pool
- Core: dim15 storage end = matrix A start; flag 8 from 0xC4 bit 0; vc_inspect_pool15 / _imag / _matrix
  (port of docs/pool15c/pool15.py, checked on 80 dumps: core/tests/test_pool15.c).
- Inspector: Complex tag, imaginary column, Memory pool bar + g MEM, Matrices A–E with RESULT and grids.
- PDF / text: Memory configuration block, Matrices and complex table; analysis fixes (DIM (i), MATRIX n, I,
  Re≷Im, flag 8 meaning, RCL DIM (i) not register (i)). Details: docs/BUILD-0.6.0.md.

## 0.6.5 — firmware loader, faces, flyout (2026-10-15)

See docs/BUILD-0.6.5.md. Full-flash dumps, tolerant detection, checksum, HP original 12C recognised but not runnable; single-model emblem; 15C/16C colour neutralised; window grows for the flyout; legend contrast; export name memory; comma tail. Preferences left for 0.7.

## 0.6.6 — HP's original 12C firmware runs, with limits (2026-10-15)

See docs/BUILD-0.6.6.md and docs/STOCK-12C-ANALYSIS.md. ADC interrupt by hardware state (fixes the stock 12C ignoring keys), stock 12C loads and runs
(keys and display), `vc_capabilities`, CE-only features greyed out or refused with a plain message, wrong 0.6.5 loader text removed.

## 0.6.7 — one title bar colour, lighter greyed emblem panels, HP 15C fonts bundled (2026-10-15)

See docs/BUILD-0.6.7.md. Title bar opaque and content below it (no colour change over the flyout; checked with an offscreen render of the real ContentView),
unlit emblem panels 18 % closer to the lit tone (96..88 instead of 70..60), the two HP15C Simulator fonts (Torsten Manz's glyphs, renamed) are in the app bundle and the
documentation PDF always uses them; "Use HP 15C Fonts…" menu items, chooser and bookmark logic removed; fonts credit in About / README / art/fonts/README.md.
Supersedes the 0.5.7 note "fonts are never bundled".

## 0.6.8 — credit text: key-cap font by Eric Rechlin, display font by Torsten Manz (2026-10-15)

See docs/BUILD-0.6.8.md. Text only: About (`DocFontStore.credit`), README.md, art/fonts/README.md and code comments now credit the key-cap font to Eric Rechlin and the
display font to Torsten Manz (his freeware copyright kept); nothing implies the key font is HP's. Font files unchanged. Credit test updated. Version 0.6.8.

## Linux port, Phase 1 (2026-10-15)

See docs/LINUX-PORT-PLAN.md and linux/. Plan (Qt 6 + C++17 around the unchanged C core, hidraw USB with udev rule and "Fix permissions", CMake, install script
without sudo to run) and a running skeleton: face with the live emulator display, mouse and keyboard keys, hit-test port, QtTest suites (face model, widget, emulator),
offscreen screenshot. Windows follows the same code (HID transport, installer, signing later).

## Linux port, first test tarball (2026-10-16)

See linux/STATUS.md and docs/LINUX-PORT-PLAN.md (status section). Full UI, USB link, PDF/text export, memory/notes files and packaging (install.sh / uninstall.sh, Qt bundled, no firmware)
for arm64 and x86_64; all QtTest suites pass offscreen on both. Real desktop, pkexec dialog and real calculator untested. Code only on the box (no GitHub push).
- 0.6.9 plan (investigation only): docs/FEEDBACK-0.6.9-PLAN.md, art/tools/dust_clean.py, screens/0.6.9-dust-sample/ (16 Oct 2026)

## 0.6.9 (2026-10-16)
- Built per docs/FEEDBACK-0.6.9-PLAN.md and Jose's decisions: memory files default to .bin12c/.bin15c/.bin16c (any typed ending kept via NSSavePanel; opening by content; legacy endings read; text-program message; Info.plist no longer claims Manz's .12c/.15c/.16c),
  reset / firmware change / model switch clear ALL notes, window snap + fixed 320 pt flyout, 12C branch target 00 + BRANCH TARGETS always in the text export, ON / OFF with a real Esc menu shortcut (fires once).
- 135 tests, 0 failures; builds VoyagerCalc-0.6.9.app + -nosandbox.app in ~/Developer/VoyagerCalc/build, 0.6.7 builds moved to old builds (_old). See docs/BUILD-0.6.9.md.
- Dust: 12C sample strip only (screens/0.6.9-dust-sample/), not applied to any face; waiting for Jose's approval.
- 0.6.9 addendum: Linux test3, VoyagerInterface Linux 0.1.2 + Mac build, 12C dust applied to source (not yet built): see docs/BUILD-0.6.9.md

## 2026-10-21 Mac 0.7.1 (port of the Qt 0.7.1 changes; not pushed, not published)
Turbo removed (engine always real time); VoyagerCalculator sets vc_set_clock_ipc(VC_IPC_REAL 0.577) (core default stays 0.75);
View ▸ Click f/g Labels (on by default, brighter fill + outline highlight) and Key Click Sound (off; KeyClickSound = the Qt samples);
photo LCD lift: screen 0x666666 over the glass on 15C/16C, 12C unchanged; opaque inspector section headers; key monitor ignores
key-downs aimed at other windows; HP-15C Matrix Editor window (Calculator ▸ Matrix Editor… ⇧⌘M, Edit ▸ Paste Matrix… ⇧⌘V,
Matrix15.swift + MatrixEditorModel + MatrixEditorView); version 0.7.1. Built Release ad hoc on the Mac:
~/Developer/VoyagerCalc/build/VoyagerCalc-0.7.1.app; VoyagerCalcTests 153/153 pass (new: Matrix15Tests 6, Release071Tests 10).

## 2026-10-25 Mac 0.7.2 (box only; not built on the Mac yet, not pushed)
- File ▸ Import Program (.15c)… / Export Program (.15c)… for Torsten Manz HP-15C Simulator files (15C only; disabled with a reason on 16C/12C).
  Own parser/writer (app/Sources/Core/Manz15CProgram.swift, no GPL code), import keys every step into the emulated calculator in program mode
  (ProgramEntry15.swift: memory fit check, backup + restore on any error, listing compared with the file), #T/#D/#L/#R/#F notes kept.
  Export: UTF-16LE + BOM, CRLF, Manz header ("Created with version 4.6.00"), '   %03d {%12s } %s' lines. See docs/MANZ-15C-FORMAT.md.
  Manz15CTests 9 (round trip over the 100 sample programs: 100/100). swift test on the box: 110/110.
- New 16C face from Jose's high-res 16C CE photo (art/tools/make_face_16c_hires.py): "Collector's Edition" painted out with the bezel's own
  brushed silver, HP badge replaced by the 16C emblem, LCD flat #898989, white-balanced to the old face, 2000 x 1233 as before; keys re-measured
  (PhotoFaceGeometry.swift regenerated). Previews: /workspace/voyager16c/.

## 2026-11-06 Mac 0.7.5 (E9E9 model-switch fix; not pushed, not published)
Model menu on HP-16C Enhanced (E9E9): picker keys B/C (1) for 16C and D/E (3) for 15.2
instead of Multi's key 5 for 16C (which left the service menu at `1.L 2.C 3.H`). Detection:
images are 152+160 only (`isEnhanced16C152`). Confirmation/footer: each mode keeps its memory.
Backups of touched sources: `app/build/backup-e9e9-pre-075/`. Release build + VoyagerCalcTests
176/176 (1 skipped), 0 failures. App:
`/Users/josegonzalezdivasson/Developer/VoyagerCalc-release/0.7.5/xcode/VoyagerCalc.app`
and `app/build/VoyagerCalc-0.7.5.app` (0.7.4 left in place).

## 2026-11-13 Mac 0.7.7 rebuild (same version; box only, not built on the Mac, not pushed)
- 16C memory: only stock (29 slots) and extended 206 slots (EAEA / C9C9 / ECEC). The 176-slot layout is gone from the
  core, the Swift wrapper and the menus (Memory16Layout: automatic, standard, any, layout206, unsupported, undetermined).
  Retired builds (B3B3–B7B7, E3E3, E8E8, E9E9) are `.unsupported`: host memory loading, USB 16C memory and the 16C inspector
  are refused with a message. Unknown extended ROMs are 206 when the ROM shows it, otherwise `.undetermined` and the app asks.
- 48 MHz: VoyagerCalculator calls vc_set_unthrottled_48mhz(VC_UNTHROTTLED_48MHZ_US = 7 ms): at the firmware's 48 MHz
  setting a busy 10 ms slice runs on at host speed until WFI or 7 ms of host time; the tick stays real time; 4 / 12 MHz unchanged.
- Tests: MemoryLayoutTests rewritten (stock / 206 / retired / undetermined); Fixtures.firmware16Ext is now EAEA,
  Fixtures.retired16 = B7B7; fixtures e-2881, phi-336 and miller-rabin-ext (176 layout) removed, miller-rabin-206-ready.16c
  added (converted with the 0.7.7-before core; f MEM P-2 r-0165, 2147483647 GSB A → 1 d on EAEA). swift test on the box
  (Linux): 124 KitTests, 0 failures (Manz15CTests skipped on Linux: no CP1252 there). AppTests updated, parse-checked only.
- Later the same day: `tools/convert_16c_memory.py` (+ `tools/README.md`, `tools/test_convert_16c_memory.py`), the
  16C memory converter for old files: 176 slots (B4B4–B7B7, E8E8, E9E9) / E3E3 / stock → 206 slots. Python 3.8+,
  standard library, own MIT code (a port of the core's old 176↔206 converter). Byte-identical to the old C core and to the
  published EAEA conversions. `app/tools/package-mac.sh` adds a `tools` folder (converter + README) next to the app in the
  zip and DMG; the app bundle itself is unchanged. Manual (9.2 Memory files, What's new) and README mention it; PDF rebuilt.
