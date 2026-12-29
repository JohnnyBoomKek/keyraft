#!/bin/bash
set -eu
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
arch="${KEYRAFT_ARCH:-$(uname -m)}"
case "$arch" in
  arm64) rust_target=aarch64-apple-darwin ;;
  x86_64) rust_target=x86_64-apple-darwin ;;
  *) echo "Unsupported Mac architecture: $arch" >&2; exit 1 ;;
esac
target="$arch-apple-macosx$MACOSX_DEPLOYMENT_TARGET"
app=build/KeyRaft.app
# Keep the same signing identity across local rebuilds. A configured signer
# must work or the build fails before replacing the existing executable.
config="$HOME/Library/Application Support/KeyRaft/signing-identity"
identity="${KEYRAFT_SIGN_IDENTITY:-}"
if [[ -z "$identity" && -f "$config" ]]; then
  identity="$(cat "$config")"
  if [[ -z "$identity" || "$identity" == "-" ]]; then
    echo "Missing signing identity in $config" >&2
    exit 1
  fi
fi
if [[ -z "$identity" ]]; then
  identity=-
  echo "Ad hoc build. Accessibility access may reset on rebuild. See docs/setup.md." >&2
elif [[ "$identity" != "-" ]]; then
  # Check all identities, including local self-signed certificates.
  if ! security find-identity -p codesigning | grep -Fi -- "$identity" >/dev/null; then
    echo "Configured signing identity unavailable. Check your login keychain." >&2
    exit 1
  fi
fi
mkdir -p "$app/Contents/"{MacOS,Resources}
"${RUSTC:-rustc}" --target "$rust_target" -O --crate-type staticlib mac/sender.rs -o build/libsender.a
for unit in Bridge HID; do
 clang -target "$target" -O2 -fobjc-arc -Wall -c mac/$unit.m -o build/$unit.o
done
swiftc -target "$target" -swift-version 5 -import-objc-header mac/Bridge.h mac/*.swift build/{Bridge.o,HID.o,libsender.a} -framework IOBluetooth -framework Carbon -o "$app/Contents/MacOS/KeyRaft"
cp mac/Info.plist "$app/Contents/"
cp mac/KeyRaft.icns "$app/Contents/Resources/" 2>/dev/null || true
codesign --force --sign "$identity" "$app"
codesign --verify --strict "$app"
