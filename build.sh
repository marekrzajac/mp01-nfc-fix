#!/bin/sh
# Builds the flashable Magisk zip into dist/.
set -e
cd "$(dirname "$0")"
VER=$(sed -n 's/^version=//p' module/module.prop)
mkdir -p dist
OUT="dist/mp01-nfc-fix-$VER.zip"
rm -f "$OUT"
(cd module && zip -qr "../$OUT" .)
echo "$OUT"
