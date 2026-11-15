# 0.6.8 (2026-10-15): credit text only (key-cap font by Eric Rechlin, display font by Torsten Manz)

Source: /workspace/dist/VoyagerCalc-0.6.8-src.tar.gz, built the way 0.6.7 was (see docs/BUILD-0.6.7.md). This tarball includes the docs.
**No HP firmware is in the repository, the tests, the tarball or any bundle.** MARKETING_VERSION 0.6.8 (genproj.py regenerated the project; project.yml matches).

## What changed (text only; no code logic, no assets)
Jose confirmed that the key-cap font (HP15CSimulatorKeys.ttf) was designed by **Eric Rechlin** and the display font (HP15CSimulatorDisplay.ttf) by **Torsten Manz**.
* `DocFontStore.credit` (shown in About): "Documentation PDF fonts, included with the app: key-cap font by Eric Rechlin; seven-segment display font by Torsten Manz
  (HP15C Simulator Font © 2005 Torsten Manz, Freeware). The font files are renamed copies (name table only) that keep their copyright notices."
  Manz's freeware copyright notice is kept. The 0.6.7 wording that credited both fonts' glyphs to Manz is gone.
* README.md (Fonts credit), art/fonts/README.md (credit line at the top, table rows, licence notice), comments in DocFontStore.swift, HP15CKeyGlyphs.swift, FontPDFTests.swift.
* Nothing says or implies that the key-cap font is HP's. The key-font row in art/fonts/README.md states the factual metadata only: the font file's own copyright field
  (name ID 0) still contains the text "HP Inc" from the original file, which is left untouched, and per Jose the font is Rechlin's design, not an HP font.
  The wording "HP 15C Simulator fonts" / "HP 15C key and display fonts" remains where it names the calculator model the fonts imitate (and the family names HP15C Simulator
  Display / Keys); those are the fonts' own names and were not changed.
* **The font files are not modified**: md5 of art/fonts/HP15CSimulator*.ttf and app/Resources/Fonts/*.ttf is identical to 0.6.7
  (and the sha256 inside both .apps is checked below).
* Credit test: Release067Tests.testFontCreditNamesRechlinAndManz (key-cap font by Eric Rechlin; display font by Torsten Manz with "© 2005 Torsten Manz, Freeware"; no "HP Inc").

## Mac (2026-10-15, one command at a time, DEVELOPER_DIR set, no installs, no signing changes, no GUI launched)
* The builds were made from an interim source pack (sha256 c8b1ebd3dd24e8c74a1964652e083ddf92f88844dcca22900e3dcb8e22d530ac, ~/Developer/VoyagerCalc-0.6.8-pre.tar.gz, unpacked over
  ~/Developer/VoyagerCalc with `--strip-components=1`). The final tarball /workspace/dist/VoyagerCalc-0.6.8-src.tar.gz was made afterwards and differs from it only in
  this Mac section of docs/BUILD-0.6.8.md (so that the tarball carries the finished docs); all source files are identical.
* Debug builds, ad-hoc signed: `build/VoyagerCalc-0.6.8.app` (sandbox + USB) and `build/VoyagerCalc-0.6.8-nosandbox.app` (USB only); version 0.6.8, `codesign --verify --deep --strict` passes,
  both touched. The fonts inside Contents/Resources are byte-identical to 0.6.7 (sha256 7ee8eb67a21f9166dbe3988aae76538e007e2c32fbd5b3a896043968d8fef674 Display,
  129071f79ef68efa76521bd795336b43980d9ef6b26eaefac8c7ff6d8729b656 Keys). iOS simulator build succeeded.
* Tests (`-scheme VoyagerCalcTests`): **114 executed, 0 failures, 0 skipped** (same count as 0.6.7; the credit test was replaced, not added).
* Old builds: VoyagerCalc-0.6.6.app and VoyagerCalc-0.6.6-nosandbox.app moved to `build/old builds/` as `_old` (not running). 0.6.7 builds left in `build/`;
  VoyagerCalc-0.6.7-nosandbox.app was running (pid 97473): left in place, not touched.
