#!/bin/bash
# Build away from the installed app and the normal development build.
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-}" in
  --preview) mode=preview ;;
  --notarize) mode=notarize ;;
  *) echo "Usage: bash mac/package.sh --preview | --notarize" >&2; exit 2 ;;
esac
if [[ "$mode" == notarize ]]; then
  : "${KEYRAFT_DEVELOPER_ID:?Provide the Developer ID Application identity SHA-1}"
  : "${KEYRAFT_NOTARY_PROFILE:?Provide a notarytool keychain profile name}"
  identities=$(security find-identity -v -p codesigning)
  if [[ ! "$KEYRAFT_DEVELOPER_ID" =~ ^[[:xdigit:]]{40}$ ]] ||
      ! grep -iF "$KEYRAFT_DEVELOPER_ID \"Developer ID Application:" <<<"$identities" >/dev/null; then
    echo "A valid Developer ID Application identity is required." >&2
    exit 1
  fi
  xcrun --find notarytool >/dev/null
  xcrun --find stapler >/dev/null
  if [[ -n "$(git status --porcelain -- mac build.sh test.sh)" ]]; then
    echo "Commit the release sources before notarization." >&2
    exit 1
  fi
fi
mkdir -p build
stage=$(mktemp -d "$PWD/build/keyraft-package.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/src/mac"
if [[ "$mode" == notarize ]]; then
  git archive HEAD -- mac build.sh | tar -xf - -C "$stage/src"
else
  cp build.sh "$stage/src/"
  cp mac/*.{swift,h,m,rs,icns,plist} "$stage/src/mac/"
fi
export KEYRAFT_SIGN_IDENTITY=-
RUSTC=$(rustup which rustc)
export RUSTC
for arch in arm64 x86_64; do
  KEYRAFT_ARCH="$arch" bash "$stage/src/build.sh"
  cp "$stage/src/build/KeyRaft.app/Contents/MacOS/KeyRaft" "$stage/$arch"
done
app="$stage/KeyRaft.app"
mv "$stage/src/build/KeyRaft.app" "$app"
bin="$app/Contents/MacOS/KeyRaft"
xcrun lipo -create "$stage/arm64" "$stage/x86_64" -output "$bin"
verify_slices() {
  xcrun lipo "$1" -verify_arch arm64
  xcrun lipo "$1" -verify_arch x86_64
}
verify_slices "$bin"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
name="KeyRaft-$version-universal"
if [[ "$mode" == preview ]]; then
  name="$name-local-only"
  codesign --force --options runtime --sign - "$app"
else
  codesign --force --options runtime --timestamp --sign "$KEYRAFT_DEVELOPER_ID" "$app"
fi
codesign --verify --all-architectures --strict "$app"
"$bin" --unit
if [[ "$mode" == notarize ]]; then
  # Apple accepts a ZIP for submission. Staple the app and rebuild the ZIP.
  ditto -c -k --keepParent "$app" "$stage/submission.zip"
  xcrun notarytool submit "$stage/submission.zip" --wait --output-format json \
    --keychain-profile "$KEYRAFT_NOTARY_PROFILE" >"$stage/status.json" || {
      cat "$stage/status.json" >&2
      exit 1
    }
  cat "$stage/status.json"
  [[ "$(plutil -extract status raw "$stage/status.json")" == Accepted ]]
  xcrun stapler staple "$app"
fi
archive="$name.zip"
ditto -c -k --keepParent "$app" "$stage/$archive"
(cd "$stage" && shasum -a 256 "$archive" >"$archive.sha256")
if [[ "$mode" == notarize ]]; then
  digest=$(awk '{print $1}' "$stage/$archive.sha256")
  bash "$stage/src/mac/verify-download.sh" "$stage/$archive" "$digest" "$KEYRAFT_DEVELOPER_ID"
else
  ditto -x -k "$stage/$archive" "$stage/unpacked"
  copy="$stage/unpacked/KeyRaft.app"
  codesign --verify --all-architectures --strict "$copy"
  verify_slices "$copy/Contents/MacOS/KeyRaft"
  echo "Local preview only. Do not distribute this archive."
fi
mkdir -p build/packages
mv "$stage/$archive" "$stage/$archive.sha256" build/packages/
(cd build/packages && shasum -a 256 -c "$archive.sha256")
