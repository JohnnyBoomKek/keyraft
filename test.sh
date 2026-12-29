#!/bin/bash
set -eu
cd "$(dirname "$0")"
case "$(uname -s)" in
 Darwin)
   ./build.sh
   bash tests/latency.sh --offline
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
