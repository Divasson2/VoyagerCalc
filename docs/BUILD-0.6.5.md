# 0.6.5 (2026-10-15): firmware loader, faces, flyout, small fixes

Scope: items from docs/FEEDBACK-0.6.4-PLAN.md marked 0.6.5. **No file-format changes** (Manz `.15c` etc. stay for 0.7).

## 1. Firmware loader (core/src/machine.c, voyager_core.h, VoyagerCalculator.swift, WelcomeView)
* Full flash dumps accepted: 131,072 bytes (`bossac -r` from address 0) or a padded dump up to 262,144 bytes, as long as the image starts at 0x4000: the first
  0x4000 (SAM-BA bootloader) are dropped and the 0x1C000 image is used; the Welcome screen / `vcore --info` say so.
* Checksum shown (CE rule: sum of the 112 KB image minus the byte at 0x1BFEF, low byte, "D1D1"-style).
* Tolerant detection: besides the exact 16-byte paint fingerprints (0A0A, C8C8, E6E6, ... unchanged), the paint routine is
  found by its instruction skeleton (wildcards for register fields, BL / literal offsets) and the Nut ROM by its header
  words (word 5: 0x14F = 12C, 0x10F = 15C, 0x0FF = 16C); builds that keep a pointer to the running-model word at
  0x20000010 are accepted as engines that report the running model.
* HP's original 12C image (D1D1) is recognised as "HP's original HP-12C firmware" and refused with a plain message
  (`VC_ERR_UNSUPPORTED`, family `VC_FAMILY_STOCK`): it never reports the running model, so the display/keyboard cannot be
  driven yet (checked locally: keys do nothing). Nothing is changed on the calculator.
* Specific errors: wrong size (says what was expected), not a Nut image (bad vector table), no 12C/15C/16C ROM, ROM but
  no paint routine, etc.
* Tests: core/tests/test_firmware.c (synthetic images only; 30 checks, 186 with VC_FIRMWARE_DIR pointing at the user's
  own folder) and app/Tests/KitTests/FirmwareLoadTests.swift. No HP firmware is in the repository.

## 2. Faces (art/tools/colour_faces.py, make_faces.py, icon/make_icon_square.py)
* (a) Emblem: each face shows only its own model: the 3-panel emblem with that model's panel lit (12C gold, 15C / 16C
  silver) and the other two dark (art/icon/emblem-{12c,15c,16c}-1024.png). No HP logo. Painted with replace_badge as before.
* (g) 15C / 16C neutralised per photo, same black point, white point and gamma: per-channel linear map taking each photo's
  dark body mean and bright faceplate mean (relative thresholds, LCD and badge masked) to the 15C's grey levels; gamma 1.0
  on both. Then the LCD glass is repainted flat #898989 and the new emblem is placed. Measured (bright / dark means, RGB):
  15C 233.2,238.5,236.7 / 30.1,34.5,33.1 -> 236.1,236.5,235.7 / 32.4,32.7,32.3;
  16C 182.7,187.3,197.2 / 33.2,36.3,40.0 -> 235.6,235.5,236.6 / 37.3,37.3,38.9. The 12C face keeps its photo colours.
  Previous faces: art/faces/face_{12c,15c,16c}[_nolcd]_oldN.png (outside Resources).
* Screens: screens/0.6.5/faces-before-after.png, emblem-before-after.png.

## 3. App
* (b) Opening Registers & Program widens the window by 320 pt (WindowFit.swift) instead of shrinking the calculator;
  closing gives the width back; limited by the screen, left alone when zoomed / full screen or already open at launch.
* (c) Flyout: light grey panel (#ECECEC light, #2C2C2E dark), f / g legends #7F4F00 / #0A4F8C in the light appearance
  (WCAG 5.9 / 7.1 on the panel, 4.9 / 5.9 on the pointer band), running tag darker green; test asserts >= 4.5:1.
  Dark appearance keeps the bright gold / blue (6.4 / 5.5).
  Not changed: legends on the dark-appearance pointer band (4.5 / 4.2, 3.0 / 2.8 on the running band) - noted for later.
* (d) Repeating an export offers the file name used last time for that kind (text, PDF, notes, memory), kept for the
  session and forgotten when another memory file is opened (Models/ExportNames.swift).
* (e) Comma tail redrawn as measured (LCDView.commaTail): thin, slanting down-left, hair gap below the dot, dot unchanged.
* (f) Preferences window: **not done**, left for 0.7 (the PDF-fonts picker uses the main window's file importer, so a
  Settings scene is not small and safe without GUI testing).
* MARKETING_VERSION 0.6.5.

## Tests
core (box): test_firmware 186 checks / 0 failed (30 without the user's firmware folder), test_inspect 4188 / 0, test_pool15 1385 / 0.
Mac: xcodebuild test, scheme VoyagerCalcTests: 99 tests, 0 failures (includes FirmwareLoadTests, ExportNamesTests, Release065Tests).
