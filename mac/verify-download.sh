#!/bin/bash
# Validate the exact archive a tester received. Never install or run its code.
set -euo pipefail
if [[ $# != 3 || ! "$2" =~ ^[[:xdigit:]]{64}$ || ! "$3" =~ ^[[:xdigit:]]{40}$ ]]; then
  echo "Usage: bash mac/verify-download.sh ARCHIVE.zip EXPECTED_SHA256 DEVELOPER_ID_FINGERPRINT" >&2
  exit 2
fi
archive=$1
actual=$(shasum -a 256 <"$archive" | awk '{print $1}')
if [[ "$actual" != "$(tr 'A-F' 'a-f' <<<"$2")" ]]; then
  echo "Archive checksum mismatch" >&2
  exit 1
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
ditto -x -k "$archive" "$work"
app="$work/KeyRaft.app"
id=io.github.johnnyboomkek.keyraft
[[ -d "$app" && ! -L "$app" ]]
[[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" == "$id" ]]
for arch in arm64 x86_64; do
  xcrun lipo "$app/Contents/MacOS/KeyRaft" -verify_arch "$arch"
done
codesign --verify --all-architectures --strict "$app"
requirement="anchor apple generic and identifier \"$id\" and certificate leaf = H\"$3\""
if ! codesign --verify --all-architectures --strict -R="$requirement" "$app"; then
  echo "The app does not match the expected Apple signing identity." >&2
  exit 1
fi
xcrun stapler validate "$app"
syspolicy_check distribution "$app"
echo "Verified KeyRaft $(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist") for both Mac architectures."
