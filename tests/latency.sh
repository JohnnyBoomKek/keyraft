#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
if [[ "${1:-}" != --offline ]]; then
  : "${KEYRAFT_PEER:?Choose a paired test receiver}"
fi
mkdir -p build
rustc -O --crate-type staticlib mac/sender.rs -o build/latency.a
clang -Wall -fobjc-arc tests/Latency.m mac/Bridge.m mac/HID.m build/latency.a -framework Carbon -framework AppKit -framework Foundation -framework IOBluetooth -framework Security -framework CoreFoundation -o build/latency
build/latency "$@"
