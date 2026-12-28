#!/bin/bash
set -eu
cd "$(dirname "$0")"
build/KeyRaft.app/Contents/MacOS/KeyRaft --art
mkdir -p build/KeyRaft.iconset
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" build/icon.png --out "build/KeyRaft.iconset/icon_${size}x${size}.png" >/dev/null
  sips -z "$((size*2))" "$((size*2))" build/icon.png --out "build/KeyRaft.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns build/KeyRaft.iconset -o mac/KeyRaft.icns
