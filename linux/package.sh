#!/bin/bash
set -eu
cd "$(dirname "$0")"
cargo build --locked --release
cd target
label="KeyRaft-$(uname -m)"
mkdir -p "$label"
install -m755 release/keyraft ../Install-KeyRaft ../Show-KeyRaft "$label/"
install -m644 ../keyraft.service "$label/"
tar -czf "$label.tar.gz" "$label"
sha256sum "$label.tar.gz" > "$label.tar.gz.sha256"
sha256sum --check "$label.tar.gz.sha256"
