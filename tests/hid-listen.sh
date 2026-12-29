#!/bin/bash
# Separate, opt-in process. The signed app and its settings stay intact.
set -eu
cd "$(dirname "$0")/.."
: "${KEYRAFT_PEER:?Set KEYRAFT_PEER to the paired host Bluetooth address}"
app=build/HIDCheck.app
mkdir -p "$app/Contents/MacOS"
cp mac/Info.plist "$app/Contents/"
rustc -O --crate-type staticlib mac/sender.rs -o build/libhid-test.a
clang -O2 -Wall -Werror -fobjc-arc tests/HIDListen.m mac/HID.m build/libhid-test.a \
    -framework IOBluetooth -framework AppKit -framework ApplicationServices \
    -o "$app/Contents/MacOS/KeyRaft"
identity="${KEYRAFT_SIGN_IDENTITY:-}"
config="$HOME/Library/Application Support/KeyRaft/signing-identity"
if [[ -z "$identity" && -f "$config" ]]; then identity=$(cat "$config"); fi
codesign --force --sign "${identity:--}" "$app"
exec "$app/Contents/MacOS/KeyRaft"
