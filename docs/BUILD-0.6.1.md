# 0.6.1: ENTER hover hint, "Collector's Edition" removed from the 15C / 16C faces

Built as BUILD-0.5.5.md (one command at a time, DEVELOPER_DIR prefix), but -configuration Release.

## Changes
- ENTER hover hint: on the photo faces the hint font was scaled from the key's own cap height, and the
  tall ENTER cap is about twice as high, so its hint was twice the size; it also read "⏎ Return =".
  Now PhotoKeyArea takes its font scale from a one-row key (code 24) for ENTER, and the hint text uses
  KeySpec.shortcutHint (KeyShortcut.hintLabel: Return -> "⏎"), so ENTER shows "⏎ =" at the same size and
  style as the other keys. The tooltip (.help) still says "keyboard: ⏎ Return or =". Drawn faces (KeyView)
  already used a uniform unit; they use shortcutHint too.
- Faces: the "Collector's Edition" script on the 15C and 16C panels is painted out (art/tools/remove_ce_label.py:
  box x 1455-1900, y 250-326; vertical blend of the panel tone above/below plus the brushed texture of the
  same rows left of the label, 12 px feathered edges). Applied to art/faces/face_{15c,16c}{,_nolcd}.png and
  app/Resources/Faces/face_{15c,16c}_nolcd.png. Originals kept as art/faces/*_old2.png (_old was taken).
  The 12C face has no such label: unchanged.
- Before/after crops: screens/face-{15c,16c}-ce-label-{before,after}.png.
- MARKETING_VERSION 0.6.1 (genproj.py, project.pbxproj).

## Result (2026-10-14 10:25 CEST)
- Mac tests: 79 executed, 0 failures (TEST SUCCEEDED). Box swift test not run (no Swift toolchain on the box).
- Release builds (DerivedData app/build/dd-rel and app/build/dd-rel-nosandbox), ad-hoc signatures verify, both 0.6.1, touched:
  build/VoyagerCalc-0.6.1.app (app-sandbox + device.usb) and build/VoyagerCalc-0.6.1-nosandbox.app (device.usb).
  Bundled face_15c/16c_nolcd.png md5 match the edited faces.
- build/VoyagerCalc.app (0.6.0) was running (pid 66540): left in place, not killed, not renamed; so the new
  sandboxed build is VoyagerCalc-0.6.1.app instead of VoyagerCalc.app.
- Renamed: VoyagerCalc-0.6.0-nosandbox.app -> VoyagerCalc-0.6.0-nosandbox_old.app.
- Open: ENTER hint not checked visually in a running app (no GUI launches).
