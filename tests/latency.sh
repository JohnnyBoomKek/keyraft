#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
: "${KEYRAFT_PEER:?Choose a paired test receiver}"
mkdir -p build
rustc -O --crate-type staticlib mac/sender.rs -o build/latency.a
clang -Wall -fobjc-arc tests/Latency.m build/latency.a -framework AppKit -framework Foundation -framework IOBluetooth -framework Security -framework CoreFoundation -o build/latency
build/latency
