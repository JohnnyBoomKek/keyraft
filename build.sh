#!/bin/bash
set -eu
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
app=build/KeyRaft.app
mkdir -p "$app/Contents/"{MacOS,Resources}
rustc -O --crate-type staticlib mac/sender.rs -o build/libsender.a
for unit in Bridge HID; do
 clang -O2 -fobjc-arc -Wall -c mac/$unit.m -o build/$unit.o
done
swiftc -swift-version 5 -import-objc-header mac/Bridge.h mac/*.swift build/{Bridge.o,HID.o,libsender.a} -framework IOBluetooth -framework Carbon -o "$app/Contents/MacOS/KeyRaft"
cp mac/Info.plist "$app/Contents/"
cp mac/KeyRaft.icns "$app/Contents/Resources/" 2>/dev/null || true
codesign --force --sign - "$app"
