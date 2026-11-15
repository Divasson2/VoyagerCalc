# 0.6.9 (2026-10-16): Jose's 0.6.9 feedback (memory file ending, clear-all, window, 12C branch 00, ON / OFF + Esc, dust sample)

Source: /workspace/dist/VoyagerCalc-0.6.9-src.tar.gz (includes the docs), built the way 0.6.8 was (docs/BUILD-0.6.8.md, MAC-BUILD-STEPS.md). Plan: docs/FEEDBACK-0.6.9-PLAN.md.
**No HP firmware is in the repository, the tests, the tarball or any bundle.** MARKETING_VERSION 0.6.9 (genproj.py regenerated the project; project.yml matches).

## What changed
1. **Memory file ending.** Saved memory files default to `.bin12c` / `.bin15c` / `.bin16c` (by model) and backups the same. The ending is only a default:
   saving uses a direct NSSavePanel (SwiftUI's exporter forces one type), so any ending typed is kept; the ending typed last is offered next time.
   Opening looks at the CONTENT, never at the ending: any 2048-byte file opens; the old `.12c .15c .16c .12cmem .15cmem .16cmem` are still read (also for finding the
   notes sidecar). A text program (Manz simulator format, BOM or mostly printable with `{`/`#`/line breaks; even exactly 2048 bytes) gets its own message.
   Info.plist (macOS and iOS): the exported types now declare only `bin12c/bin15c/bin16c`, so Finder no longer claims Manz's `.12c/.15c/.16c` text files.
   New code: `Models/MemoryFileNames.swift`.
2. **Reset or firmware change clears EVERYTHING**: comments, orphans, title, author, description, label/register/flag notes, the stored copy (UserDefaults `programDoc.<id>`),
   the sidecar link and the remembered memory file name. Triggers: Reset Calculator, the memory-reset confirmation, a model switch (it clears the memory), choosing another firmware.
   ON + − pressed as two separate clicks is not detected.
3. **Window**: no more bounce. A delegate proxy (`WindowShapeDelegate`, `Views/WindowFit.swift`) enforces the aspect ratio on live resize / zoom and an idempotent snap repairs
   stale frames; the flyout is a fixed 320 pt column (`inspectorColumnWidth(320)`), the window and the flyout change in the same step (`windowFitHook` in `showInspector.willSet`,
   single transaction). Pillarbox is gone by construction (content width = height × aspect + 320 when the flyout is open).
4. **12C**: branch target `00` (line 00) is always defined (PDF and text); the 12C text export always has the BRANCH TARGETS section ("No GTO in this program." when there is none),
   before the LISTING as in the PDF; an empty 12C program no longer shows "not defined".
5. **ON / OFF**: the Calculator menu item (Mac menu bar and the corner menu) is labelled `ON / OFF` with a REAL `.keyboardShortcut(.escape, modifiers: [])`, so macOS shows Esc at the
   right like ⌘C. Esc fires ONCE: the key event is consumed first by the HardwareKeyboard key router (it holds ON while Esc is down); when the menu action is started by a
   key event (a sheet or text field lets Esc through) `powerMenuAction(fromKeyboard:)` ignores it; a click on the menu item toggles. Test: `Release069Tests` (power count).
   Linux: the menu text is `ON / OFF<tab>Esc` (shows Esc at the right, nothing bound; the face widget's key path is the single handler).
6. **Dust** (not applied): `art/tools/dust_clean.py` (isolated-ring test, cluster filter, Telea inpaint). 12C before/after/diff strip:
   `screens/0.6.9-dust-sample/face_12c_nolcd_strip.png` (26 specks; detections / clean / mask next to it, README there). **Not applied to any shipped face**; 15C/16C untouched.
   It is applied only after Jose approves.

## Tests
`-scheme VoyagerCalcTests`: **135 executed, 0 failures** (0.6.8: 114; +21 in `Release069Tests`: endings and defaults, content classification and the text message, sidecar candidates,
clear-all (reset / memory reset / firmware change / model switch), 12C target 00 and BRANCH TARGETS, ON / OFF Esc single-fire logic, window shape maths).
Run 1 had one failure (a text program whose header contains "·" was classed as a wrong-size file); fixed (control-byte test instead of an ASCII-only ratio), rerun clean.

## Mac (2026-10-16, one command at a time, DEVELOPER_DIR set, no installs, no signing changes, no GUI launched)
* Interim source pack sha256 33b6ce9acdb56b9efea3dd01fc67feb38e309e9ae191de1c70110827d27138b9 (~/Developer/VoyagerCalc-0.6.9-pre.tar.gz, unpacked over ~/Developer/VoyagerCalc with
  `--strip-components=1`); afterwards three source files were copied over it (WindowFit.swift: removed a no-effect `@preconcurrency`; MemoryFileNames.swift: the classifier fix;
  AppModel.swift: non-macOS stub of `menuActionIsFromKeyboard` that the iOS build needed). The final tarball contains those files and this document.
* Debug builds, ad-hoc signed: `build/VoyagerCalc-0.6.9.app` (sandbox + USB + get-task-allow) and `build/VoyagerCalc-0.6.9-nosandbox.app` (USB + get-task-allow), version 0.6.9,
  `codesign --verify --deep --strict` passes, both touched. Executables: sandbox sha256 897d4935a8c25722fb0dca2d85c44a5588b0127da48313f10f7d0f5e896dfa6c, nosandbox
  43c9a269e84d51b173fb90c8acb5d68af07eb17a286c85e9af7d0fde9636d7cd. Fonts inside are byte-identical to 0.6.8 (Display 7ee8eb67…f674, Keys 129071f7…b656).
  Info.plist declares only bin12c/bin15c/bin16c. iOS simulator build (generic/platform=iOS Simulator) succeeded.
* Old builds: VoyagerCalc-0.6.7.app and VoyagerCalc-0.6.7-nosandbox.app moved to `build/old builds/` as `_old` (not running; nothing was killed). 0.6.8 builds left in `build/`.

## Unverified (no GUI was launched)
* Window behaviour (snap, flyout, no bounce, the exact SwiftUI divider offset, the proxy surviving SwiftUI delegate resets) and the look of the Esc shortcut in the menu.
* NSSavePanel in the sandbox (typed ending kept), Finder / Launch Services cache effects after the Info.plist change (a restart of Finder or `lsregister` may be needed).
* Esc single-fire in a running app (logic tested, not clicked).
* The dust cleaning of the real faces (not applied).

## VoyagerInterface and Linux
See docs/STATUS-0.6.9.md and linux/STATUS.md. VoyagerInterface Linux (voyagerinterface.py: suggested ending by a model selector, since the calculator does not report its model) and Mac
(ContentView.swift) were changed on the box; the Mac VoyagerInterface build and the Linux VoyagerCalc test3 tarballs follow the Mac delivery.

## Addendum (after delivery, 2026-10-16; the delivered tarball and the delivered .apps do NOT contain this)
* **Linux test3** (`VoyagerCalc-0.7.0-linux-{arm64,x86_64}-test3.tar.gz`, in ~/Downloads on the Mac; md5 arm64 f85e826e0f8cf2e641be13043d2d271a, x86_64 cc0ce8feeb3c52b7af23b3a6ea9b2d58):
  mirrors items 1, 2, 4, 5 (menu text `ON / OFF<tab>Esc`, nothing bound). QtTests pass (x86_64 8/8 suites; arm64 under qemu: analysis, app, usb, machine, pdf). Real desktop / calculator untested.
* **VoyagerInterface**: Linux `VoyagerInterface-Linux-0.1.2.zip` (md5 be631c439c98bcdd64e65670e5ed6985; 19 unit tests; model selector sets the suggested ending); Mac `~/test/VoyagerInterface-0.6.9.app`
  (Release, ad-hoc signed; built from ~/Developer/VoyagerInterface-0.6.9). The old project did not build with Xcode 27: `IOHIDDeviceSetReport(..., &length)` became `..., length)` (3 lines in HIDManager.swift; same value
  is passed) and the four memory-viewer files were added to the Xcode target (they were in the folder but not in the project). Originals: /workspace/voyager-src/HIDManager.swift.before-0.6.9, project.pbxproj.before-0.6.9. Not run (no GUI, no calculator).
* **12C dust applied to the source** (Jose approved, 12C only): `art/faces/face_12c_nolcd.png` and `app/Resources/Faces/face_12c_nolcd.png` (the same file Mac and Linux bundle) now have 26 isolated specks inpainted
  (1157 pixels changed, all inside the mask, alpha identical). Original kept as `art/faces/face_12c_nolcd_old4.png`. `art/tools/make_faces.py` repeats the step for the 12C so a regeneration keeps it. 15C/16C untouched.
  Before/after of the real files: `screens/0.6.9-dust-sample/applied_12c_strip.png`. It ships with the next build (0.6.10, Mac pair + Linux test4) only when Jose says so.
