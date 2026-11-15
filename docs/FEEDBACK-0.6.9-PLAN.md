# Forum feedback for 0.6.9 - investigation and plan

Status: **investigation only** (16 Oct 2026). Nothing in `app/` or `linux/` was changed, no build was made.
Only additions: this document, `art/tools/dust_clean.py` (new, MIT) and `screens/0.6.9-dust-sample/`.
Effort scale: XS < 1 h, S ~ half a day, M ~ 1-2 days. "Mac" = `app/Sources/...`; "Linux" = `linux/src/...`.
Items marked (checked) were reproduced or measured on the box; the window items (3, 4) are read from the code only,
because there is no GUI/Mac build in this task - their root causes are well-founded hypotheses.

| # | Item | Verdict | Effort | Risk |
|---|---|---|---|---|
| 1 | Memory extension `.bin12c/.bin15c/.bin16c`, editable | clear, needs 2 decisions | M | medium (UTI / Finder) |
| 2 | Clear orphaned notes on firmware switch / reset | bug confirmed in code | S | low |
| 3 | Bouncy window growth for Registers & Program | not intended; two animations fight | S | low-medium |
| 4 | Pillarbox after unchecking; enforce aspect ratio | root cause found; proper fix is a resize delegate | M | medium |
| 5 | HP-12C branch target 00 shown as "not defined" | bug confirmed (checked) | XS | low |
| 6 | Branch-targets section in the text export | partly there under another name (checked) | XS | low |
| 7 | Document Esc on the ON/OFF menu item | trivial | XS | low |
| 8 | Dust removal | assessed, tool + sample made | S (+S to apply) | low |
| - | Deferred: Preferences window, etc. | see the last section | S-M | low |

Suggested order: 5, 6, 7 (quick, tests) -> 2 -> 1 (with Preferences) -> 3+4 together -> 8.

------------------------------------------------------------------------------------------------

## 1. Memory-file extension `.bin12c` / `.bin15c` / `.bin16c` (editable)

**Why.** Other programs (Manz simulators, rejig, JRPN) use `.12c/.15c/.16c` for *text* programs. Ours is a 2048-byte binary
with the same names, and our Info.plists *export* those three extensions as our own UTTypes, so Finder offers VoyagerCalc for
Manz text files.

**Where it lives today (Mac).**
* `Models/CalculatorModel.swift:109` and `Model12C/15C/16C.swift`: `fileExtension` = "12c"/"15c"/"16c".
* `App/MemoryFile.swift`: `UTType.voyager12c/15c/16c` (`exportedAs: com.josegonzalezdivasson.voyagercalc.memory12c/15c/16c`),
  `memoryType(for:)`, `MemoryFile: FileDocument` (readable `[.voyager16c,.voyager15c,.voyager12c,.data]`).
* `Resources/macOS/Info.plist` (~l. 25-36) and `Resources/iOS/Info.plist` (~l. 40-51): `UTExportedTypeDeclarations` with
  extensions 16c/15c/12c/voyagerdoc.
* `App/AppModel.swift`: `saveMemory()` (`exportType = .memoryType(for: model)`, ~l. 557), `memoryPicked` (~l. 494: the 2048-byte
  check is already by *content*; the "was saved from a 15C" note uses the extension, l. 508-511), backup name
  `saveBackup` (~l. 715: `"12c"/"16c"/"15c"/"bin"`), `exportFinished`.
* `App/ProgramDocModel.swift` + `Core/ProgramDocument.swift`: sidecar = `<memory file name>.voyagerdoc`
  (`ProgramDocument.sidecarURL`), e.g. `FinancePac.15c.voyagerdoc`.
* `Views/MainViews.swift:108/118`: `fileImporter` / `fileExporter`.

**Fix.**
1. *New names.* `fileExtension` -> `bin12c/bin15c/bin16c` (the model stays in the name, as before). New exported UTTypes
   `...memory12c/15c/16c` keep their identifiers but declare the `bin12c/bin15c/bin16c` tags (so installed copies, saved
   state and iOS stay consistent) - alternatively new identifiers `...membin12c`; to decide with Jose, see Q1.
2. *Legacy names become read-only.* Declare `12c/15c/16c` (and `12cmem/15cmem/16cmem`, never shipped but cheap) as
   **imported** types (`UTImportedTypeDeclarations`, conforming to `public.data`) in a separate legacy UTI; do **not** list them
   in `CFBundleDocumentTypes` as Owner/Default (`LSHandlerRank = Alternate`), so Finder stops claiming Manz text files but
   File > Open and drag-and-drop still accept them. `readableContentTypes` = new + legacy + `.data` (already contains `.data`,
   so opening any 2048-byte file works today; keep that).
3. *Content sniffing* (as the 0.6.4 plan says, all by content, never by extension alone): in `memoryPicked`, size == 2048 and
   not text -> binary memory (any extension, also `.bin`); extension only drives the "saved from a 15C" note. Parse the
   model out of `bin12c/12c/12cmem/...` with one helper `MemoryFile.modelHint(forExtension:)` (used by the note, the sidecar
   lookup and the Linux port). A text file (BOM, or >= 99 % printable with `{` step lines) gets its own message
   ("looks like a text program; importing those comes later") instead of "must be exactly 2048 bytes".
4. *Editable.* The extension is a per-model preference (default `bin12c` etc., stored in UserDefaults; "Reset to default"
   button) shown in Preferences (see the deferred section: this is the first real reason to build Preferences).
   SwiftUI's `fileExporter` forces its content type's extension, so a user cannot type another one. On macOS the save goes through
   `NSSavePanel` directly (`allowedContentTypes = []`, `allowsOtherFileTypes = true`, `nameFieldStringValue =
   "HP-15C memory.bin15c"`, `canCreateDirectories`), works in the sandbox (powerbox). iOS keeps `fileExporter` with the
   default type (no editing there; the iOS Files share sheet lets the user rename). An empty or illegal preference falls back
   to the default (sanitise: letters/digits only, no dot, <= 12 chars).
5. *Sidecars.* `sidecarURL` stays "`<file name incl. extension>.voyagerdoc`". When opening `X.bin15c`, also look for
   `X.15c.voyagerdoc`, `X.15cmem.voyagerdoc` and `X.voyagerdoc` (legacy fallbacks); saving notes writes the new name only.
6. *Backups* use the new names (`HP-15C calculator 2026-.. .bin15c`); the Linux `saveBackup` likewise.
7. Tests: old names open (12c/15c/16c/12cmem/bin), text file gets the text message, UTType identifiers resolve, exporter name,
   preference sanitising, sidecar fallbacks, `memoryPicked` note for every extension.

**Linux port.** `Model.cpp:36` ext string ("12c") -> "bin12c"; `MainWindow.cpp:573-576` (open: extension check; keep
size == 2048 as the real test) and 658 (file dialog filter -> `*.bin12c *.bin15c *.bin16c *.12c *.15c *.16c *.12cmem ... *.bin`), 725
and 739/965 (save path suffix), `usb/CalculatorLink.cpp:113` backup ext. The desktop file / MIME XML in `packaging/`
(if a MIME type is registered): add `*.bin1?c`, drop `*.1?c`. Preference field in the Linux "Settings"/menu or a small
dialog. Also the two standalone helpers named in the 0.6.4 plan (VoyagerInterface Mac and Linux scripts: default name, filters,
`flag8_for_write`, `guess_model_from_name`) - they use the extension to decide the model: Jose to say if they are in scope (Q2).

**Risk (medium).** UTI changes are the usual Finder pain: LaunchServices caches declarations, so users with an installed
older build can see stale associations until `lsregister` or a reboot; the sandboxed *and* non-sandbox bundles must both be
checked on a clean macOS account. Changing the `exportedAs` extension list of an existing identifier is safe; re-using the same
identifier for new extensions is what keeps old saved bookmarks valid. NSSavePanel path needs a manual test in both
sandbox modes. Wrongly claiming a legacy file as text is avoided by content sniffing.
**Effort M** (Mac) + S (Linux).

------------------------------------------------------------------------------------------------

## 2. Orphaned notes survive a firmware switch / calculator reset

**Symptom.** Text export shows "COMMENTS NO LONGER MATCHING A STEP" even after every step is commented.

**Root cause (from the source).** Notes are stored per firmware id (`programDoc.<id16>` in UserDefaults) and live in
`AppModel.programDoc`. The comment list is *rematched* against the program whenever it changes
(`ProgramDocument.rematch`, ~l. 96-132): a comment whose keys/context no longer fit becomes `orphaned = true` and is kept
forever (it is only removable by "Remove Comments That No Longer Match" in Program Info, `ProgramInfoView` l. 91-103).
Three paths keep stale notes:
* `AppModel.attach()` (~l. 323-345) calls `loadStoredProgramDoc()`, and `loadStoredProgramDoc` only *replaces* `programDoc` when
  a stored document exists for the new firmware id (`ProgramDocModel`): switching firmware to one with nothing stored keeps the
  *previous firmware's* document, whose comments then all orphan against the new program.
* `resetCalculator()` (~l. 737: stop engine, `stateStore.clear()`, restart) and the `.memoryReset` chord in `confirm()` (~l. 450)
  wipe the calculator but never touch `programDoc`; after a reset every comment is orphaned, and orphans are not shown anywhere
  except in the exports.
* Orphans are never merged back: commenting every step of the new program adds *new* comments and leaves the old orphans in the
  list, so the export keeps its orphan section (this is exactly the forum report).

**Fix.**
1. A document belongs to one firmware: in `attach()`, if the firmware id changed (compare with the id stored in the document or
   the current id), set `programDoc = stored ?? ProgramDocument()` and `programDocURL = nil` (title/author too: they were typed for
   another firmware's program; Q3 asks whether to keep title/author).
2. `resetCalculator()` and the `.memoryReset` confirm path call `clearNotes()`-equivalent for *step comments and orphans*,
   with the existing confirmation text extended: "...also clears this program's notes" (the sheet already warns the memory
   goes away; one more sentence, no new dialog). Titles/descriptions are kept (Q3).
3. When a *new comment is added* (or a program is loaded) and an orphan has the same keys at that step, drop that orphan
   (`rematch` already pairs by key code + context; add "replace orphan on equal keys/step").
4. Exports: the orphan section gets one extra line "Remove them in Program Info > Remove Comments That No Longer Match";
   Program Info shows an orphan count badge so users notice them. (Optional XS.)
5. Tests (`ProgramDocTests`): firmware switch with/without stored doc, reset path, orphan replaced by equal comment, export has
   no orphan section after a reset.

**Linux.** `MainWindow.cpp` has the same structure: `clearNotes()` (l. 881), `storeNotes`, the firmware switch path
(`chooseFirmware`/attach) and `resetCalculator` (calc menu) - apply the same three rules; `ProgramDocument.cpp` rematch gets the
equal-key rule. **Risk low** (data-loss side: only notes of a program that is gone; the reset confirm already says so; make
"Clear notes on reset" the default but mention it). **Effort S.**

------------------------------------------------------------------------------------------------

## 3. "Registers & Program" window growth is bouncy

**Is the animation intended?** The intent (0.6.5, `WindowFit.swift`) is: the window grows by the flyout's width so the calculator
keeps its size, and shrinks back on close; `setFrame(..., animate: true)` was chosen to look smooth. The bounce is **not intended**.

**Root cause (code reading, to confirm with a screen recording).** Two independent animations run on the same change:
1. SwiftUI's `.inspector(isPresented:)` animates its own column in (and the calculator view, which is
   `aspectRatio(faceAspect, .fit)` in a flexible frame, is re-fitted each frame).
2. `WindowFitter.updateNSView` reacts to `showInspector` one run-loop later (`DispatchQueue.main.async`) and starts an AppKit
   window-frame animation (`setFrame(display:animate:true)`; AppKit's resize animation re-lays out the content at every step).
   So for ~0.25 s the content is laid out against a *moving* window and a *moving* inspector column: the aspect-fit face first
   shrinks (inspector takes room from the old width), then grows as the window catches up - the visible bounce / breathing.
   Closing has the mirror image, plus the 'last' / `added` bookkeeping that restores a *delta* from a frame read mid-animation.

**Fix (smooth, one animation).** Make exactly one thing animate and make the target exact:
* Turn SwiftUI's animation off for this toggle (`.transaction { $0.animation = nil }` on the inspector host, and set
  `showInspector` inside `withTransaction(Transaction(animation: nil))`) so the column appears at its final width at once.
* Compute the target frame *before* the state change and apply both together on the main thread, no `async` hop:
  `target = contentSize(height: h) ` where width = face-aspect width + (open ? 320 : 0) (see item 4 - the same function), then one
  `NSAnimationContext.runAnimationGroup { ctx in ctx.duration = 0.22; w.animator().setFrame(target, display: true) }`
  (or `setFrame(animate:)` after the transaction is disabled). If the content must not resize during the animation, lay the
  face out with a fixed size during the 0.22 s (`calculatorFixedWidth` state) and release it at the end.
* Fallback if a flicker remains: no animation at all (instant snap; tiny and robust). Offer a hidden default
  `reduceMotion` (honour `NSWorkspace.accessibilityDisplayShouldReduceMotion`, which should already mean "no animation").
* Tests: pure frame arithmetic stays in `WindowFit` (unit tests exist); add a snapshot of the target frames.

**Linux.** The Qt window grows by the inspector width without animation (QSplitter), so no equivalent bug; keep.
**Risk low-medium** (cannot be fully verified without watching it; plan a 20 s screen recording on Jose's Mac before/after).
**Effort S** (shared with item 4).

------------------------------------------------------------------------------------------------

## 4. Unchecking failed once to shrink, leaving pillar-boxing - enforce the aspect ratio

**Root cause (code reading).** `WindowFit` is *delta based*: on open it remembers `added`, on close it subtracts it, and it
skips the work when `isZoomed`, full screen, or when `added == 0` (`guard ... else { c.added = 0; return }` and `else if c.added > 0`).
Any sequence that desynchronises `added` - toggling while the window is zoomed or while the previous animation still runs
(`w.frame` read mid-animation), toggling twice quickly, the user resizing the window by hand with the flyout open, the window
moving to a smaller screen (grow clamped to the screen -> `added < 320`), or the flyout opened at launch (the state at launch is
deliberately left alone, `c.last == nil`) - makes close shrink by too little or nothing. Because the calculator is `aspectRatio(.fit)`
inside a flexible frame centred on the dark background, extra width shows up as black pillars.

**Fix: make pillar/letterboxing impossible instead of repairing it afterwards.**
* The invariant: `content width = faceAspect * calculator height + (inspector shown ? inspectorWidth : 0)`.
* Fix the inspector column width (`inspectorColumnWidth(min: 320, ideal: 320, max: 320)`; otherwise the splitter drag recreates
  pillars) - or allow 260-520 and include the current column width in the invariant (needs a width read from SwiftUI via a
  preference key; more code, Q4 asks if the draggable divider matters).
* Enforce it with an `NSWindowDelegate.windowWillResize(_:to:)` that returns the corrected size (live resize + programmatic),
  installed by `WindowChromeSetter`-style tracker. SwiftUI owns the window delegate, so use a *forwarding proxy* delegate
  (`NSObject` that implements `windowWillResize` and forwards everything else to the previous delegate via
  `forwardingTarget(for:)`). With the flyout closed a plain `w.contentAspectRatio = faceSize` is enough and has no proxy risk;
  the proxy is only needed for the flyout-open case (`contentAspectRatio` cannot express "aspect + 320 pt").
* Replace the delta logic in `WindowFitter` by "snap to the invariant": on any toggle, on `didBecomeKey`, after
  `didExitFullScreen`, on screen change and once at launch (a restored frame from autosave may be wrong), compute the target
  frame from the current height and apply it. Idempotent -> no state to desynchronise (`added`, `last` disappear).
* Full screen: the window cannot follow the ratio; the surround is the same dark colour (`0x1C1714`), so a letterbox is not
  visible there (already true). Zoom (green button): `windowWillUseStandardFrame` returns the aspect-correct frame for the screen.
* Minimum size: `minSize` in terms of the invariant (480 x 300 today ignores the aspect).
* Tests: pure function `WindowFit.target(heightOfCalc:aspect:inspector:)` and `fit(proposed:)`, property test "any proposed size ->
  ratio holds", a render test of the never-shown NSWindow as in `Release067Tests`.

**Linux.** Qt: `CalculatorWidget` (l. 53) already letterboxes inside its widget; to honour "no boxing" use a
`heightForWidth` on the central widget or a `resizeEvent` that adjusts the main window to the invariant (Qt cannot constrain
live resizing portably on Wayland; keep the dark surround there). Optional later. **Risk medium** (proxy delegate vs SwiftUI,
autosaved frames, multi-screen). **Effort M** (with item 3).

------------------------------------------------------------------------------------------------

## 5. HP-12C PDF: branch target 00 shows as undefined

**Root cause (checked).** `ProgramAnalysis.swift` (~l. 81-90): on the 12C, `GTO nn` sets `defined = [n]` only when
`n >= 1 && n <= lines.count`; `GTO 00` is therefore "not defined", rendered in red (`orphanInk`) in the PDF and as
"not defined" in the text. Reproduced on the box with the Linux port (same logic): even an *empty* 12C program (8 steps, every step
`g GTO 00`) prints `line 00 | not defined | called from 01..08 (GTO)`.

**Fix.** In `ProgramAnalysis` treat target `0` on the 12C as always defined (`defined = [0]`); in `labelRows`
(`ProgramDocument.swift` ~l. 251) show the 12C name as "00" (and `defined` = "program start (always)"); the PDF uses normal ink,
not `orphanInk`. A target above the last used step stays "not defined" but reads "beyond the last step" (12C has no error there
only if the memory is that long; keep the red). 12C only: the 15C/16C `GTO 00`-style cases are labels and unaffected.
Tests: 12C program with `GTO 00` (text + PDF row model), `GTO 05` with 3 steps. **Linux:** same two functions in
`ProgramAnalysis.cpp` / `ProgramDocument.cpp`/`PdfExport.cpp` (fixture test `tst_pdf` gets a 12C case; the tool I used for the
check is in /tmp only - turn it into a test). **Risk low. Effort XS.**

------------------------------------------------------------------------------------------------

## 6. Text export should include the branch targets section

**Finding (checked).** The text export already has the data, but under the wrong name: `ProgramDocument.plainText()`
(~l. 303) writes the section `LABELS` / table `Label | Defined | Called from | Notes` for every model, while the 12C PDF
(`ProgramDocumentPDF.labels()`, ~l. 275) calls it "Branch targets". For a 12C program the text therefore has a "LABELS" table
listing "line 00 / line 03..." which does not read as branch targets; and if a program has no GTO the section is absent.
(If Jose's forum user saw nothing at all, it would be a program without any GTO; Q5.)

**Fix.** Same heading logic in both exporters: for the 12C: `BRANCH TARGETS`, columns `Target | Defined | Called from | Notes`
(row names "00", "03" instead of "line 00"); 15C/16C keep `LABELS`. Always print the section on the 12C, with "(no GTO in
this program)" when empty, so the section is never mysteriously missing. Share one `labelSectionTitle` / header constants between
`plainText` and the PDF so they cannot drift. Test: text and PDF row model are equal. **Linux:** `ProgramDocument.cpp`
plainText + `PdfExport.cpp labels()`. **Risk low. Effort XS** (do together with 5).

------------------------------------------------------------------------------------------------

## 7. Calculator menu "ON / OFF" should document Esc

**Finding.** The ON key's PC shortcut is Esc (`Model15C.swift:45`, `KeySpec(30,"ON", keys:[.special(.escape)])`;
`HardwareKeyboard.swift` keyCode 53 -> `.escape`). The menu item (`VoyagerCalcApp.swift:86`, corner menu `MainViews.swift:235`) shows no hint.

**Fix.** Label the item "ON / OFF (Esc)" in the menu bar and the corner menu. Do **not** add `.keyboardShortcut(.escape, modifiers: [])`:
the key router already handles Esc, so the menu equivalent could fire twice (toggle power twice = nothing), and Esc is
also how sheets/pickers/menus close. Same text in the Linux Calculator menu (`MainWindow.cpp:248`) and in the Help/README key list.
**Risk low. Effort XS.**

------------------------------------------------------------------------------------------------

## 8. Dust specks on the face photos

**Assessment (checked, `art/faces/face_*_nolcd.png`, 2000 px, upscaled ~2.1-2.5x from product photos).**
* Dust shows as light/dark dots of 2-12 px on the black plate and key shoulders; the **12C face has the most (about 26 isolated
  specks, e.g. around the 6, 1, + keys), the 15C only 3, the 16C 2**. The tool misses nothing obvious but also deliberately
  skips anything near legends, key edges and the textured side rails.
* Other visible flaws that are *not* dust and need a different cure: JPEG blocking/blotches on the silver panel (8x8 blocks, upscaled),
  a dotted horizontal line under the emblem on the 15C, the leather-look side rails (genuine texture).
* Full-image "denoise" would blur the legends: rejected. Hand retouching 3 x ~10 specks is possible but not repeatable.

**Approach (automatic, repeatable, in the face pipeline).** `art/tools/dust_clean.py` (new):
1. residual = luminance - median9(luminance) -> small blobs the median removes;
2. protect: structure (Gaussian-6 gradient, dilated 13 px), texture (local mean |residual| > 3), alpha < 255, LCD window and emblem;
3. keep blobs 2-80 px (bbox <= 16) with |residual| > 6 whose surrounding ring (4-9 px) is quiet (std <= 3): isolated speck;
4. drop specks with 2+ neighbours within 40 px (texture, not dust);
5. grow 2 px and `cv2.inpaint(TELEA, r = 3)` on colour; alpha untouched.
It runs as an optional step of `make_faces.py` before the LCD-clearing step; thresholds in the script header; a `_detections.png`
and `_zoom.png` (before / after / difference x8) are written for review, and a face is only replaced after Jose looks at them.

**Sample (15C only):** `screens/0.6.9-dust-sample/` - clean face, detections overview, zoom strips, mask, JSON report.
Shipped faces unchanged. 3 specks were found on the 15C, so the sample is subtle by nature; the same tool on the 12C gives
a much more visible result (not written to the sample folder, as asked; say the word and I add a 12C strip).

**Better fix in the long run:** a new, larger, cleaner source photo (the README already says 3000 px across would be ideal);
dust removal then becomes unnecessary. **Risk low** (never touches legends; inpaint radius 3; review step). **Effort S**
to run on all faces and regenerate/bundle (+ a visual check at 1x/2x on a Mac, because the faces are shipped assets
that need an app build).

------------------------------------------------------------------------------------------------

## Deferred items from earlier rounds (brief)

| From | Item | Plan |
|---|---|---|
| 0.6.4 plan 3f / BUILD-0.6.5 (f) | **Preferences window** (`Settings` scene, Cmd-,) | Tabs **General** (Face, Keyboard skin, Turbo default), **Documents** (PDF paper, PDF fonts, *memory-file extension from item 1*, text-export encoding UTF-8/UTF-16), **Calculator**. Move the views, not the model (`AppModel` already holds `paper`, `faceStyle`, `skin`). The PDF-fonts picker needs its own `fileImporter` inside the Settings view (the main window's importer is not reachable) - that was why it was postponed. iOS: same view in a sheet. Effort S-M, risk low-medium (no GUI test here). Linux: a Settings dialog (QDialog) with the same fields. |
| 0.6.4 plan section 2 (0.7) | Manz text export/import for `.15c`, encoding switch | Unchanged: goes with 0.7. Item 1 of this plan frees `.15c` for it. |
| BUILD-0.6.5 | Legend contrast on the dark-appearance pointer band (4.5/4.2, 3.0/2.8 on the running band) | Raise the legend colours to >= 4.5:1 and extend the contrast test. XS. |
| 0.6.4 plan | Run HP's stock 12C firmware | Later / optional, unchanged. |

------------------------------------------------------------------------------------------------

## Questions for Jose

1. **Extension naming.** `.bin12c/.bin15c/.bin16c` are the new defaults. The 0.6.4 plan said `.12cmem/.15cmem/.16cmem` (never shipped).
   OK to read `.12c/.15c/.16c` (shipped) and `.12cmem...` (never shipped) as legacy, and write only `.binNNc`? Keep the UTType
   identifiers (`...memory15c`) or create new ones?
2. Do the **Mac VoyagerInterface and the Linux VoyagerInterface tool** (separate small apps) get the same rename in this round?
3. After a reset / firmware switch, should the **title, author and description** of the notes be kept (my proposal) or cleared with the comments?
4. Is the **draggable divider** of the Registers & Program column important? A fixed 320 pt column makes the aspect lock
   exact and simple; a draggable one costs extra code.
5. Item 6: did the forum user's *text* export lack the section completely (no GTO in the program) or just the "Branch targets" name?
6. Item 8: OK to apply dust removal to the 12C face (the one with real dust) once you have looked at a 12C strip?
