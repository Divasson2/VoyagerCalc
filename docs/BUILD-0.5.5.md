# Building 0.5.5 on the Mac (DONE 2026-10-11 21:15, tarball md5 9733ff282c3b027c4fda41e02ac8cad4)

Source: /workspace/dist/VoyagerCalc-0.5.5-src.tar.gz. Run these one at a time, with the
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer prefix on every Xcode command.

1. Copy the tarball to ~/Developer/ and run `tar xzf VoyagerCalc-0.5.5-src.tar.gz -C ~/Developer/VoyagerCalc --strip-components=1`
2. `cd ~/Developer/VoyagerCalc/app && xcodebuild -project VoyagerCalc.xcodeproj -scheme VoyagerCalc-macOS -configuration Debug -derivedDataPath build/dd CODE_SIGN_IDENTITY=- build`
3. no-sandbox: the same, with `-derivedDataPath build/dd-nosandbox CODE_SIGN_ENTITLEMENTS=Resources/macOS/VoyagerCalc-nosandbox.entitlements`
4. Tests: `TEST_RUNNER_VC_SCREENS_DIR=$HOME/Developer/VoyagerCalc/screens TEST_RUNNER_VC_FIRMWARE_DIR=$HOME/Firmware xcodebuild -project VoyagerCalc.xcodeproj -scheme VoyagerCalcTests -derivedDataPath build/dd test`
5. iOS simulator: `xcodebuild -project VoyagerCalc.xcodeproj -scheme VoyagerCalc-iOS -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath build/dd-ios build`
6. Deliver: if VoyagerCalc.app / VoyagerCalc-0.5.4-nosandbox.app are not running, rename them with the
   next free _oldN (0.5.4 -> VoyagerCalc-0.5.4_old.app, VoyagerCalc-0.5.4-nosandbox_old.app); never kill a running app.
   Copy the new bundles to build/VoyagerCalc.app and build/VoyagerCalc-0.5.5-nosandbox.app, then `touch` both.

## Result (21:15)
- build/VoyagerCalc.app 0.5.5 (sandboxed), build/VoyagerCalc-0.5.5-nosandbox.app 0.5.5 (usb + get-task-allow only), both touched, ad-hoc signatures verify.
- Mac tests: 54 executed, 0 failures (incl. LegendClickTests x5 and SnapshotTests.testLegendClicksThroughTheApp). iOS simulator build succeeded.
- Renamed: VoyagerCalc.app (0.5.4) -> VoyagerCalc-0.5.4_old.app, VoyagerCalc-0.5.3-nosandbox.app -> VoyagerCalc-0.5.3-nosandbox_old.app.
  VoyagerCalc-0.5.4-nosandbox.app was running (pid 61070): left in place, not killed.
- The no-sandbox build overrides CODE_SIGN_ENTITLEMENTS; its entitlements match 0.5.4-nosandbox.
