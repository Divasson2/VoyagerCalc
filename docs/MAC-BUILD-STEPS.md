# Mac steps (to run one at a time when mac.home is online)

Done on 2026-10-10 (see PROGRESS.md). On this Mac xcode-select points to CommandLineTools:
prefix every Xcode command with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`
(do not run `xcode-select -s`). For the snapshot PNGs, pass the output folder to the test
runner as `TEST_RUNNER_VC_SCREENS_DIR=<folder>`. No iOS simulator runtime is installed, so
the iOS step builds for `generic/platform=iOS Simulator` only.

Read-only checks (nothing installed, signing untouched, .p12 files not opened, no GUI apps):

1. `xcode-select -p`
2. `xcodebuild -version`
3. `xcodebuild -showsdks`
4. `xcrun simctl list devices available`
5. `which xcodegen brew; sw_vers; uname -m`
6. `ls -la ~/Developer/VoyagerCalc ~/Firmware`

Copy (box `/workspace/dist/VoyagerCalc.tar.gz` → Mac):

7. If `~/Developer/VoyagerCalc` exists: `mv ~/Developer/VoyagerCalc ~/Developer/VoyagerCalc_old`
8. CopyFromBox to `~/Developer/VoyagerCalc.tar.gz`, then `tar xzf ~/Developer/VoyagerCalc.tar.gz -C ~/Developer && rm ~/Developer/VoyagerCalc.tar.gz`

Builds (unsigned / ad hoc, DerivedData inside the project folder):

9. `cd ~/Developer/VoyagerCalc/app && xcodebuild -project VoyagerCalc.xcodeproj -scheme VoyagerCalc-macOS -configuration Debug -derivedDataPath build/dd CODE_SIGN_IDENTITY=- build`
10. `xcodebuild -project VoyagerCalc.xcodeproj -scheme VoyagerCalc-iOS -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath build/dd build`
11. `TEST_RUNNER_VC_SCREENS_DIR=$HOME/Developer/VoyagerCalc/screens TEST_RUNNER_VC_FIRMWARE_DIR=$HOME/Firmware xcodebuild -project VoyagerCalc.xcodeproj -scheme VoyagerCalcTests -derivedDataPath build/dd test` (xcodebuild hands `TEST_RUNNER_*` variables to the tests without the prefix)
12. Copy the snapshot PNGs back to the box `screens/` with CopyToBox.
