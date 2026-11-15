# Building 0.5.6 on the Mac (DONE 2026-10-11 21:45 CEST)

Source: /workspace/dist/VoyagerCalc-0.5.6-src.tar.gz (re-packed after the one compile fix below).
Same steps as BUILD-0.5.5.md, one command at a time, DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer.

1. `tar xzf VoyagerCalc-0.5.6-src.tar.gz -C ~/Developer/VoyagerCalc --strip-components=1`
2. Sandboxed: `xcodebuild -project VoyagerCalc.xcodeproj -scheme VoyagerCalc-macOS -configuration Debug -derivedDataPath build/dd CODE_SIGN_IDENTITY=- build`
3. No-sandbox: the same with `-derivedDataPath build/dd-nosandbox CODE_SIGN_ENTITLEMENTS=Resources/macOS/VoyagerCalc-nosandbox.entitlements`
4. Tests: `TEST_RUNNER_VC_SCREENS_DIR=$HOME/Developer/VoyagerCalc/screens TEST_RUNNER_VC_FIRMWARE_DIR=$HOME/Firmware xcodebuild ... -scheme VoyagerCalcTests -derivedDataPath build/dd test`
5. iOS simulator: `-scheme VoyagerCalc-iOS -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath build/dd-ios build`

## Result
- Compile fix found on the Mac: ProgramDocModel.swift used `$0` inside a closure with a named argument (fixed on the box, re-synced).
- build/VoyagerCalc.app 0.5.6 (sandboxed: app-sandbox + device.usb), build/VoyagerCalc-0.5.6-nosandbox.app 0.5.6 (device.usb only); ad-hoc signatures verify; both touched.
- Mac tests: 63 executed, 0 failures (new: ProgramDocTests x8, ProgramDocAppTests x1). No pdftotext on the Mac, so the PDF test checks the page count there; the text checks run on the box (swift test: 57 tests, 0 failures).
- iOS simulator build succeeded.
- Renamed: VoyagerCalc.app (0.5.5) -> VoyagerCalc-0.5.5_old.app, VoyagerCalc-0.5.5-nosandbox.app -> VoyagerCalc-0.5.5-nosandbox_old.app.
  VoyagerCalc-0.5.4-nosandbox.app is still running (pid 61070): left in place, not killed.
- Snapshot: screens/mac-real/mac-15c-program-comments.png; PDF made by the Mac build: screens/mac-real/mac-financepac-doc.pdf (10 pages).
