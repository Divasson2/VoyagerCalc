# 0.6.7 (2026-10-15): one title bar colour, lighter greyed emblem panels, HP 15C Simulator fonts bundled

Source: /workspace/dist/VoyagerCalc-0.6.7-src.tar.gz (built the way 0.6.6 was: tarball copied to the Mac, unpacked over ~/Developer/VoyagerCalc,
xcodebuild there). **No HP firmware is in the repository, the tests, the tarball or any bundle.** Synthetic images only in the tests.
MARKETING_VERSION 0.6.7 (app/tools/genproj.py regenerated app/VoyagerCalc.xcodeproj; project.yml updated to match).

## 1. Title bar colour (Views/WindowChrome.swift, Views/MainViews.swift)
* **Bug**: SwiftUI lets the content run under a translucent title bar. The calculator's dark background and the Registers & Program flyout's
  light grey column both ran under it, so the bar took the colour of whatever was behind: one colour over the calculator, another over the flyout
  (render of 0.6.6, light appearance: 223 over the calculator, 240 over the flyout; dark appearance: 40 / 58).
* **Fix**: the title bar is the standard opaque one and the content starts below it (`titlebarAppearsTransparent = false`, `.fullSizeContentView`
  removed from the window's style mask), so nothing shows through. The bar has the window's own title bar colour from edge to edge, with or
  without the flyout, in light and dark appearance (render of 0.6.7: 255 everywhere / 40 everywhere). Public AppKit API only; the title text and
  traffic lights are unchanged. `WindowChromeSetter` (in ContentView's background) applies it when the content gets its window and again on
  didBecomeKey / didExitFullScreen, in case SwiftUI restores its own style.
* Considered and rejected: a dark band drawn into the title bar container (matches the calculator but needs the private view hierarchy and the
  title text would have to be hidden); it rendered fine in the experiment but is more fragile.
* **Verification**: Release067Tests.testTitleBarHasOneColourAcrossTheWindow builds the real `ContentView` (real AppModel with a synthetic CE image,
  flyout closed and open) in a real NSWindow that is **never put on screen**, draws the whole window including the title bar with `cacheDisplay`
  and samples the title bar at 7 points across the width (light and dark appearance); all must be equal. Pictures (0.6.6 behaviour and 0.6.7)
  are written to the screens folder: screens/0.6.7/titlebar-0.6.6-<flyout|noflyout>-<light|dark>.png, titlebar-0.6.7-*.png, titlebar-compare-*.png.
  **Not verified**: the real running app (no GUI launched); the test window uses SwiftUI's usual style mask but is not the WindowGroup's own window.
* ContentView, CalculatorWithInspector, CalculatorMenu, the Model / Keys menu views moved from App/VoyagerCalcApp.swift to Views/MainViews.swift
  (pure move) so the test target (which cannot contain the @main file) can render them.

## 2. Greyed emblem panels (art/icon/make_icon_square.py, art/tools/relight_emblem.py)
* The emblem on each face lights the model's own panel; the other two were greyed (70..60) with dark lettering: hard to read.
  They are now 18 % of the way closer to the lit tone: (96,96,96)..(88,88,88) (mean about 92 on the faces), neutral grey, lit panels and the
  lit/grey logic unchanged. Faces repainted (badge square only): art/faces/face_<m>[_nolcd].png and app/Resources/Faces/face_<m>_nolcd.png.
  Previous faces: art/faces/*_oldN.png; previous emblems: art/icon/emblem-<m>-1024_old.png. Before / after: screens/0.6.7-emblem-before-after.png.
* Test: Release067Tests.testEmblemUnlitPanelsAreLighterButStillGrey samples the three faces (grey panels 86..100 and neutral, own panel > 190).

## 3. HP 15C Simulator fonts bundled (App/DocFontStore.swift, Resources/Fonts, project)
* app/Resources/Fonts/HP15CSimulatorDisplay.ttf and HP15CSimulatorKeys.ttf (copies of art/fonts/*, Torsten Manz's glyphs, renamed: name table only,
  copyright field kept). Resources of the macOS and iOS targets and of the test target: Contents/Resources of VoyagerCalc.app (sandboxed and
  no-sandbox builds are the same target), bundle folder on iOS.
* `DocFontStore` is now just `load()` from the bundle (`bundledURL`, searched in the bundle holding the code, then Bundle.main). Removed:
  File ▸ PDF Fonts submenu ("Using…", "Use HP 15C Fonts…", "Forget HP 15C Fonts") and the corner menu's "Use HP 15C Fonts…", `chooseDocFonts`,
  `docFontsPicked`, `forgetDocFonts`, `reloadDocFonts`, the `.fonts` import task, `AppModel.docFonts`, the security-scoped bookmark, the iOS container copy
  and the ~/Firmware/Fonts lookup. The PDF always uses both fonts (exportPDF loads them every time).
* Credit: About window (`DocFontStore.credit`), README.md, art/fonts/README.md (rewritten). The "never bundled" comments (DocFontStore, AppModel,
  PDFWriter, ProgramDocumentPDF, HP15CKeyGlyphs, FontPDFTests) now say bundled since 0.6.7.
* The source tarball carries only the two renamed fonts, rename_fonts.py and the README of art/fonts (not the unrenamed originals, key map or glyph pictures).
* Tests: Release067Tests (fonts found in the bundle, PDF embeds both subsets, **File ▸ Export PDF through the real AppModel** embeds both, credit text),
  FontPDFTests now read the repository copy and no longer skip.
* Note: the key-cap font's copyright field (name ID 0) reads "HP Inc" (it is the HP 15C v2.0 font of Dec 2022); the display font reads
  "HP15C Simulator Font © 2005 Torsten Manz, Freeware". Both are kept untouched. Redistribution was confirmed by Jose.

## Mac (2026-10-15, one command at a time, DEVELOPER_DIR set, no installs, no signing changes, no GUI launched)
* Tarball /workspace/dist/VoyagerCalc-0.6.7-src.tar.gz, sha256 90299fb4a5901664c790fcf6f90d1056f651a4a7a34ade9e62b33b63ea56185b (10,735,127 bytes), copied to
  ~/Developer/VoyagerCalc-0.6.7-src.tar.gz (sha256 checked on the Mac) and unpacked over ~/Developer/VoyagerCalc (`--strip-components=1`).
  (Before it, three interim source packs were unpacked the same way to run the title bar experiment and the new tests; the final unpack overwrote them.
  The docs in the tarball predate this Mac section, which was added afterwards to the box and Mac copies of this file.)
* Debug builds, ad-hoc signed (xcodebuild as in BUILD-0.5.5.md step 2 / 3): `build/VoyagerCalc-0.6.7.app` (sandbox + USB) and
  `build/VoyagerCalc-0.6.7-nosandbox.app` (USB only); version 0.6.7, `codesign --verify --deep --strict` passes, both touched.
  Both contain Contents/Resources/HP15CSimulatorDisplay.ttf (37,156 bytes) and HP15CSimulatorKeys.ttf (49,152 bytes), identical to art/fonts
  (sha256 7ee8eb67... / 129071f7...). The binary no longer contains "Use HP 15C Fonts…" / "Forget HP 15C Fonts".
  iOS simulator build (generic/platform=iOS Simulator) succeeded; the fonts are in that bundle too.
* Tests (`-scheme VoyagerCalcTests`, firmware folder ~/Firmware): **114 executed, 0 failures, 0 skipped** (108 in 0.6.6; 6 new in Release067Tests;
  FontPDFTests no longer skip). Core tests on the box: test_firmware 91 / 0, test_inspect 4188 / 0, test_pool15 1385 / 0 (core unchanged since 0.6.6).
* Old builds: VoyagerCalc-0.6.5.app and VoyagerCalc-0.6.5-nosandbox.app moved to `build/old builds/` as `_old` (not running). 0.6.6 builds left in `build/`;
  VoyagerCalc-0.6.6-nosandbox.app was running (pid 93752): left in place, not touched.
* Pictures written by the tests: ~/Developer/VoyagerCalc/screens/0.6.7/ (titlebar-*, mac-financepac-doc-bundled-fonts-0.6.7.pdf) and copied to the box.
  Three of my own experiment pictures from the title bar mode comparison (titlebar-darkBand-*, titlebar-off-*, titlebar-solidTitlebar-* in that folder on the Mac)
  were removed from the Mac's screens/0.6.7 folder to avoid confusion with the final ones; copies of three are on the box.
