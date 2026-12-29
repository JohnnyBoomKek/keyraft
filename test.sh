#!/bin/bash
set -eu
cd "$(dirname "$0")"
case "$(uname -s)" in
 Darwin)
   ./build.sh
   bash tests/latency.sh --offline
   views=()
   for file in mac/*.swift; do
     if [[ "$file" != mac/main.swift ]]; then views+=("$file"); fi
   done
   swiftc -target "$(uname -m)-apple-macosx14.0" -swift-version 5 \
     -import-objc-header mac/Bridge.h "${views[@]}" tests/accessibility/main.swift \
     build/{Bridge.o,HID.o,libsender.a} -framework IOBluetooth -framework Carbon \
     -o build/accessibility-tests
   build/accessibility-tests
   rustc --test mac/sender.rs -o build/sender-tests
   build/sender-tests
   codesign --verify --strict build/KeyRaft.app
   build/KeyRaft.app/Contents/MacOS/KeyRaft --unit
   ;;
 Linux)
   cd linux
   cargo fmt --check
   cargo test --locked
   cargo clippy --locked -- -D warnings
   cargo build --release --locked
   ;;
 *) echo 'Choose macOS or Linux' >&2; exit 1 ;;
esac
