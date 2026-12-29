#!/bin/bash
# Build and run everything in a disposable container. The QEMU guest has
# neither a network interface nor access to host input or display sockets.
set -euo pipefail
cd "$(dirname "$0")/.."
test -c /dev/kvm || { echo 'Requires KVM on x86-64 Linux.' >&2; exit 1; }
test "$(uname -m)" = x86_64
tar -cf - linux/{src,Cargo.toml,Cargo.lock} tests/desktop |
  docker run --rm -i --device /dev/kvm --memory 4g --cpus 3 rust:1.100 bash -ec '
    mkdir /work && cd /work
    tar xf -
    mv tests/desktop /trial
    cd linux
    cargo test --locked --no-run --message-format=json > /build.json
    python3 -c "import json,shutil; shutil.copy(next(row[\"executable\"] for row in map(json.loads,open(\"/build.json\")) if row.get(\"executable\")),\"/probe\")"
    bash /trial/packages.sh
    bash /trial/image.sh
    for mode in gnome plasma x11 seat0 seat1; do
      bash /trial/run.sh "$mode"
    done
  '
