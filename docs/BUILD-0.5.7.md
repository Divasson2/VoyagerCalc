# Building 0.5.7 on the Mac (DONE 2026-10-12 00:05 CEST)

Source: /workspace/dist/VoyagerCalc-0.5.7-src.tar.gz (no fonts inside). Same steps as BUILD-0.5.5.md,
one command at a time, DEVELOPER_DIR prefix; tests add TEST_RUNNER_VC_FONT_DIR=$HOME/Firmware/Fonts.

## What's new
HP 15C fonts in the documentation PDF: the Display column in the seven-segment display font (all
models), the 15C Keys column as key caps (f/g key, legend in its colour, small text mnemonic beside).
Fonts are Jose's own renamed copies (art/fonts/README.md), never bundled:
- ~/Firmware/Fonts/HP15CSimulatorDisplay.ttf and HP15CSimulatorKeys.ttf (copied there for this build).
- The no-sandbox app reads ~/Firmware/Fonts directly. The sandboxed app cannot: use
  File > PDF Fonts > Use HP 15C Fonts… once and choose ~/Firmware/Fonts (or one .ttf); a read-only
  security-scoped bookmark keeps access across launches. Fonts are read by file, never by family name.
- Without fonts: standard PDF fonts, exactly as 0.5.6.

## Result
- build/VoyagerCalc.app 0.5.7 (app-sandbox + device.usb), build/VoyagerCalc-0.5.7-nosandbox.app 0.5.7 (device.usb);
  ad-hoc signatures verify; both touched; no .ttf in either bundle.
- Fixes found on the Mac (synced to the box): FontPDFTests import (canImport), DocFontStore Sendable warning,
  homeDirectoryForCurrentUser is unavailable on iOS (NSHomeDirectory instead).
- Mac tests: 69 executed, 0 failures (new FontPDFTests x6, ran with the fonts, not skipped). iOS simulator build succeeded.
- Proof: screens/mac-real/mac-financepac-doc-15cfont.pdf (written by the Mac test run, both fonts embedded as subsets).
- Renamed: VoyagerCalc.app (0.5.6) -> VoyagerCalc-0.5.6_old.app; VoyagerCalc-0.5.4-nosandbox.app -> VoyagerCalc-0.5.4-nosandbox_old.app.
  VoyagerCalc-0.5.6-nosandbox.app is running (pid 64841): left in place, not killed.
