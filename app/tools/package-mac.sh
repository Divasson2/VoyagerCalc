#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 José González Divassón
#
# Makes the Mac release files from a signed (and normally notarized + stapled) VoyagerCalc.app:
#   VoyagerCalc-<version>-macOS.zip   VoyagerCalc.app + "VoyagerCalc User Manual.pdf" + tools/ (16C memory converter)
#   VoyagerCalc-<version>-macOS.dmg   the same + an Applications link
# It does not build, sign, notarize or upload anything. Notarize/staple the DMG separately if wanted.
#
# usage: app/tools/package-mac.sh <path/to/VoyagerCalc.app> <version> <out-dir>
# The manual is docs/VoyagerCalc-User-Manual.pdf (rebuild with docs/manual/build.py).
set -euo pipefail
APP=${1:?app path}; VER=${2:?version}; OUT=${3:?out dir}
HERE=$(cd "$(dirname "$0")" && pwd); ROOT=$(cd "$HERE/../.." && pwd)
GUIDE="$ROOT/docs/VoyagerCalc-User-Manual.pdf"
[ -d "$APP" ] || { echo "no app at $APP" >&2; exit 1; }
[ -f "$GUIDE" ] || { echo "missing $GUIDE: run docs/manual/build.py first" >&2; exit 1; }
codesign --verify --deep --strict "$APP"
# safety: never firmware, ROMs or signing material
if find "$APP" \( -iname '*.bin' -o -iname '*.p12' -o -iname '*.cer' -o -iname '*.mobileprovision' -o -iname '*.pem' \) | grep -q .; then
  echo "refusing: firmware/ROM or signing file inside the app" >&2; exit 1; fi
mkdir -p "$OUT"
STAGE=$(mktemp -d "$OUT/.stage.XXXX"); trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/VoyagerCalc.app"
cp "$GUIDE" "$STAGE/VoyagerCalc User Manual.pdf"
# 0.7.7: converter for old (176-slot) HP-16C memory files, a plain Python 3.8+ script (not inside the app)
mkdir "$STAGE/tools"
cp "$ROOT/tools/convert_16c_memory.py" "$ROOT/tools/README.md" "$STAGE/tools/"; chmod 755 "$STAGE/tools/convert_16c_memory.py"
ZIP="$OUT/VoyagerCalc-$VER-macOS.zip"; DMG="$OUT/VoyagerCalc-$VER-macOS.dmg"
rm -f "$ZIP" "$DMG"
( cd "$STAGE" && ditto -c -k --sequesterRsrc --keepParent VoyagerCalc.app "$ZIP.tmp" ) # app first
( cd "$STAGE" && zip -q -r "$ZIP.tmp" "VoyagerCalc User Manual.pdf" tools ) && mv "$ZIP.tmp" "$ZIP"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "VoyagerCalc $VER" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG"
IDENTITY=${VC_SIGN_IDENTITY:-"Developer ID Application: The Calculator Store SLNE (XZKHVBD7Q9)"}
codesign --sign "$IDENTITY" --timestamp "$DMG" && codesign --verify "$DMG" || echo "note: DMG left unsigned (identity $IDENTITY not usable)"
ls -l "$ZIP" "$DMG"; shasum -a 256 "$ZIP" "$DMG"
