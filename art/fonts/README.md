# HP 15C Simulator fonts for the documentation PDF — bundled with the app since 0.6.7

Credit: **key-cap font by Eric Rechlin; seven-segment display font by Torsten Manz** (HP15C Simulator Font © 2005 Torsten Manz, Freeware).

| File | What it is | Embedded name / licence |
|---|---|---|
| HP15CSimulatorDisplay.ttf | Seven-segment LCD font: renamed copy of the 2005 font "HP15C Simulator Font © 2005 Torsten Manz, Freeware" (family "HP15C Simulator Display") | name table only changed; the copyright field is kept. OS/2 fsType 4 = preview & print embedding |
| HP15CSimulatorKeys.ttf | Key-cap font by Eric Rechlin (v2.0, Dec 2022; the original file was called HP_15c_v2.0.ttf, the font the key-map .docx uses); renamed copy (family "HP15C Simulator Keys") | name table only changed; the other metadata is kept as it was (its copyright field, name ID 0, still contains the text "HP Inc" from the original file; per Jose the font is Eric Rechlin's design, not an HP font). OS/2 fsType 8 = editable embedding |
| rename_fonts.py | makes the renamed copies with fontTools (from the original files, which are not in the source package) | |

**Credit / licence notice (keep it with the fonts).** The key-cap font was designed by Eric Rechlin and the
seven-segment display font by Torsten Manz (display font: "HP15C Simulator Font © 2005 Torsten Manz, Freeware";
Manz's freeware copyright is kept). Jose González Divassón confirmed on 2026-10-15 that these two fonts may be
redistributed with VoyagerCalc, and (2026-10-15, later) who designed each. The font files are not modified
beyond the renaming (name table only; copyright fields untouched). The credit is in the app's About window
(`DocFontStore.credit`), in the top-level `README.md` and here. Do not remove it, and do not change the glyphs.

The two files are copied to `app/Resources/Fonts/` (a resource of the macOS and iOS targets and of the test target;
they land in `VoyagerCalc.app/Contents/Resources` on the Mac and in the app bundle's top folder on iOS). The app reads
them by file from the bundle (`DocFontStore`), never by family name (the two originals are both called "HP15C Simulator Font"),
and the documentation PDF always uses them: the PDF embeds subsets only (Type0 / CIDFontType2 with ToUnicode, text stays searchable).
They are not installed on the system.

Before 0.6.7 the fonts were not part of the app (no redistribution licence was known): they were read from the
user's own copy (~/Firmware/Fonts or File ▸ Use HP 15C Fonts…). That choice, the menu items and the bookmark / folder
logic are gone.

Kept only in Jose's working copy of the repository (left out of the source tarball): the unrenamed originals
`orig-HP15C-Simulator-Font-2005.ttf`, `orig-HP15C-Simulator-Font-2017.ttf` (newer LCD font, not used),
`orig-HP_15c_v2.0.ttf`, the key-map `keymap.docx` and the glyph / grid pictures.

**HP firmware is never part of the app, the repository or any tarball.**
