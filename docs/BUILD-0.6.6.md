# 0.6.6 (2026-10-15): HP's original 12C firmware runs (limited)

Source: docs/STOCK-12C-ANALYSIS.md (root cause, found by tracing the stock image headless from reset). Approved by Jose.
**No HP firmware is in the repository, the tests, the tarball or any published folder.** The core and Swift tests use synthetic images
only; the real HP file is read from the user's own folder for local checks (skipped when it is not there).

## 1. Core (core/src/machine.c, include/voyager_core.h)
* **The bug**: the emulator delivered the ADC end-of-conversion interrupt only when the CE multi layout's RAM flag `0x20000855` was 1. HP's
  original firmware keeps the same flag at `0x20000001`, so its main loop waited for ever after the first key (display 0.00, keys ignored).
* **The fix**: the ADC interrupt follows the hardware state: ADCIFE enabled, a conversion started (CR.STRIG), SEOC enabled in the ADC's
  interrupt mask (IER sets, IDR clears; IMR reads back) and IRQ 69 enabled in the NVIC (ISER2 sets, ICER2 clears). On the CE firmware the old
  and new rules fire on the same ticks.
* The stock image loads (`VC_FAMILY_STOCK`, model 12, variant 120) when it holds the 12C ROM only; any other original-layout image
  (10C / 11C / 15C / 16C originals) is still recognised but not started, with an honest message ("not been verified"); the wrong 0.6.5 text
  "the firmware never reports which calculator it is running" is gone.
* CPU-clock variable (tick length 4 / 12 / 48 MHz): `0x20000008` for the stock layout, `0x2000085C` for the CE builds (same variable block, different RAM base).
* New `vc_capabilities()`: `VC_CAP_KEYS_DISPLAY`, `VC_CAP_INSPECT`, `VC_CAP_MEMORY`, `VC_CAP_MODEL_SWITCH`. Stock = keys and display only.
  For stock, `vc_save_memory` / `vc_load_memory` return `VC_ERR_UNSUPPORTED` ("does not keep a Continuous Memory image in the layout this app reads"),
  `vc_inspect*` return an error (no CE image to read), `vc_model` is 12 / 120. `vcore --info` says "program runner: no" for stock.
* Display, annunciators (f, g, BEGIN, D.MY, PRGM) and the key matrix are the same as the CE 12C (checked: identical LCD bits).

## 2. App (Swift)
* A recognised stock 12C is a runnable 12C: 12C face and keys, annunciators, ON/OFF, auto-off.
* `FirmwareCapabilities` (VoyagerCalculator.swift), `CalculatorMachine.capabilities` / `memoryUnavailableReason`; memory work is refused
  **before** the calculator is turned off. `AppModel.capabilities`, `isStock`, `hasInspector`, `hasMemoryFiles`, `inspectorVisible`.
* Greyed out with stock firmware: Show Registers & Program (and the panel itself; it says why), Open / Save Memory File, Program Info,
  Open / Save Program Notes, PDF, listing, Clear Notes, PDF Fonts (corner menu), USB Read from Calculator and Write to Calculator, the Model menu
  (one item, with a line saying there is no model switch). Keys menu: only the chords tried on the stock firmware (Self-Test ON+×, Memory Reset ON+−,
  Decimal Mark ON+.); the service menu is a different one there and the keyboard test / continuous self-test were not verified.
  If a feature is called anyway (a .16c opened from Finder, shortcut), an alert says "<feature> is not available with HP's original 12C firmware" and lists what is not available.
* Not affected: "Save Calculator Memory to File…" (reads the real calculator over USB; does not use the emulator's memory), Reset Calculator, Turbo, faces, keyboard.
* The first time a given stock firmware runs, one Note explains the limits; they are also in the Calculator and File menus and in About.
* The calculator's memory is **not kept between launches** with stock firmware (it starts clear each time), because there is no memory image to save.
* Welcome text mentions HP's original 12C firmware.
* MARKETING_VERSION 0.6.6.

## 3. What is limited with stock firmware (summary)
Registers & Program inspector, Open / Save Memory File, Program Info / notes / PDF / listing, USB memory transfer to and from the emulator,
model switch and model auto-detect, memory kept between launches, service menu (g-ENTER-ON is HP's own, different menu), USB mode, keyboard test,
continuous self-test. Working: keys, display, annunciators, ON/OFF, auto-off after 5 minutes, ON+× self-test, ON+− memory reset, ON+. decimal mark.
The inspector would need the Nut state location in the stock image (a separate analysis; the 12C ROM header is at flash 0x480C).

## 4. Where Jose points the app
File ▸ Choose Firmware… (or the Welcome button) and pick his own copy of HP's `HP12C_SAM4_01-30-2015.bin` (114,688 bytes, checksum D1D1). The Mac has a copy at
`~/Firmware/hp12c-user/HP12C_SAM4_01-30-2015.bin` (outside the project; used for the local checks below).

## 5. Tests
Box (core): test_firmware 91 checks / 0 failed (247 with VC_FIRMWARE_DIR=/workspace/Firmware), test_inspect 4188 / 0, test_pool15 1385 / 0,
test_lcd 900 of 900 states identical, test_multi OK. New core checks: stock load / capabilities / model / refusals, a non-12C original
refused with the honest message, 8 synthetic Thumb programs (assembled with clang; source in test_firmware.c) proving the ADC interrupt is delivered
for the stock, CE and shifted RAM layouts and NOT delivered when IER or the NVIC bit is off, and the clock variable sets the tick length.
Regression against the 0.6.5 core on every firmware file the loader accepts (82 files, same key script): 82 identical, 0 different;
second run with battery 2.2 V and 3.6 V and a longer script: 164 identical, 0 different.
Real stock file (local only): 1 ENTER 2 + = 3.00, 6 ENTER 7 × = 42.00, 10 n 5 i 0 PMT 1000 FV PV = -613.91; key torture (3 passes over the 39 keys,
holds of 200 / 40 / 20 ms): 117 of 117 back to idle, no faults.
Mac: see the end of this file.

## Mac (2026-10-15, one command at a time, DEVELOPER_DIR set, no installs, no signing changes, no GUI launched)
* Source unpacked over ~/Developer/VoyagerCalc; Debug builds, ad-hoc signed: `build/VoyagerCalc-0.6.6.app` (sandbox + USB) and
  `build/VoyagerCalc-0.6.6-nosandbox.app` (USB only); version 0.6.6, signatures verify, both touched. iOS simulator build succeeded.
* Tests (`-scheme VoyagerCalcTests`): **108 executed, 0 failures** (9 more than 0.6.5: FirmwareLoadTests 6 new / 1 replaced, Release066Tests 3), including
  `testRealOriginalHP12CCalculates` with the real stock file (ran, not skipped) and the synthetic ADC-interrupt test.
* Old builds: VoyagerCalc-0.6.4(-nosandbox).app moved to `build/old builds/` as `_old` (nothing was running). 0.6.5 builds left in `build/`.
* The real HP file was copied to `~/Firmware/hp12c-user/HP12C_SAM4_01-30-2015.bin` for the local checks (outside the project, not in any tarball).
