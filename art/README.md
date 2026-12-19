# Photo faces

The app's default calculator faces come from the product photos on thecalculatorstore.com.
Sources, sizes and checksums are in `SOURCES.md`.

**The HP logo is still on all three faces. It must be replaced or removed before any App
Store submission.**

| Path | What |
|---|---|
| `originals/` | the downloaded photos, untouched |
| `faces/face_<m>.png` | the straight-on face, cropped to the body, transparent outside its rounded corners, 2000 px wide. Reference only, not shipped. |
| `faces/face_<m>_nolcd.png` | the same face with the LCD glass emptied (the segments are painted out with a smooth fit of the glass's own shading). This is what the app ships (`app/Resources/Faces/`), and it draws the live display over the glass. |
| `faces/geometry.json` | everything measured: corners found in the original, keystone / rotation, LCD window and all 39 key caps in pixels and as fractions |
| `tools/` | the pipeline (Python 3 + opencv-python-headless + numpy + pillow) |
| `work/` | intermediate rectified images |

Sizes: 12C 2000 x 1218, 15C CE 2000 x 1240, 16C CE 2000 x 1233. These are upscaled about 2.1x
(12C, 15C) and 2.5x (16C) from the calculator's size in the photo (969 / 965 / 815 px wide), so
on Retina they look smooth but not sharper than the photo itself. Sharper faces need larger
originals: 3000 px across the calculator would be ideal.

## Pipeline (`python3 art/tools/make_faces.py`)

1. **rectify.py**: separates the body from the backdrop, fits straight lines to its four edges
   (the top edge from the black side rails only, because the metal panel is nearly backdrop
   white), intersects them and warps that quadrilateral to a rectangle. 12C: fixes a 1 %
   keystone (top 964 px, bottom 975 px). 15C / 16C: rotation under 0.05°.
2. **measure.py**: key caps are lighter than the black keyboard plate. The script thresholds at
   17 levels and keeps the blobs of key size (plus the tall ENTER). It snaps them to the
   4 x 10 grid, takes medians per row and column, and gives all caps the median size. Keys that
   no threshold separated cleanly (12C: n, i, yˣ) come from their row and column. The LCD
   window is found automatically and then checked by hand from edge profiles
   (`tools/lcd_windows.json`): the glass inside the bevel / frame.
3. **make_faces.py**: writes the faces, the empty-LCD faces, `geometry.json`, and
   `app/Sources/Models/PhotoFaceGeometry.swift`, and copies the empty-LCD faces into
   `app/Resources/Faces/`. Re-run `app/tools/genproj.py` if the set of face files changes.
4. **overlay.py**: draws the measured rectangles on a face, to check them.

The app's display over the photo uses the digit size and position measured on the real glass:
22 % to 61 % of the glass height, 11.2 cells across, with the last digit ending at 95 % of the
width (`LCDView` with `overPhoto`).

## 0.6.7: emblem panels of the other models, lighter

`icon/make_icon_square.py` paints the three per-face emblems (`icon/emblem-<m>-1024.png`): the face's own model panel lit,
the other two "greyed". In 0.6.5 the greyed panels were (70,70,70)..(60,60,60) with the dark lettering (34) on them, too hard to read. They are now
`LIFT` = 18 % of the way from that grey to the lit silver's mean tone, i.e. (96,96,96)..(88,88,88), still neutral grey (`DIM` in the script).
`make_icon_square.py --emblems-only` writes only the emblems (the app icon is unchanged). `tools/relight_emblem.py` paints the new emblems onto
the faces that already exist (only the badge square changes; the colour correction of `colour_faces.py` is not applied a second time) and copies
the empty-LCD faces to `app/Resources/Faces/`; previous faces are kept as `face_<m>[_nolcd]_oldN.png` in `art/faces`, previous emblems as
`icon/emblem-<m>-1024_old.png`. Before / after: `screens/0.6.7-emblem-before-after.png`.

## 0.7.2: 16C face from the high-resolution 16C CE photo

`tools/make_face_16c_hires.py` builds the 16C faces from `originals/hp16c_CE_front_hires_cmyk.jpg` (Jose, 25 Oct 2026; 5906 x 3937 CMYK,
the calculator 3207 x 1976 px, about 4x the old shop photo) instead of `hp16c_HP16c-front-web.jpg`. Steps: rectify (rotation -0.02°) to
2000 px wide and 1233 high like before, measure keys, paint the "Collector's Edition" script out (`TEXT_BOX`: per row a blend of the clean
silver either side plus the fine brushed texture of the same rows, feathered), white-balance on the bare silver under the LCD (the photo is
blue), level map to the 15C master (`colour_faces.make_map`), 16C emblem on the badge, LCD glass flat #898989, rounded corners.
Writes `faces/face_16c[_nolcd].png`, the 16C entry of `geometry.json` and `PhotoFaceGeometry.swift`, and copies the empty-LCD face to
`app/Resources/Faces/`. Previous files: `face_16c_nolcd_old7.png`, `face_16c_old5.png`, `geometry_old2.json`.
