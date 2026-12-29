#!/bin/bash
# Exercise the packaged preview and make sure it cannot pass release validation.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(plutil -extract CFBundleShortVersionString raw mac/Info.plist)
zip="KeyRaft-$version-universal-local-only.zip"
archive="build/packages/$zip"
digest=$(awk 'NR==1 {print $1}' "$archive.sha256")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
reject() {
  local fingerprint=1111111111111111111111111111111111111111
  if bash mac/verify-download.sh "$1" "$digest" "$fingerprint" >"$work/result" 2>&1; then
    echo "Invalid release accepted" >&2
    exit 1
  fi
  grep -F "$2" "$work/result" || { cat "$work/result"; exit 1; }
}
cp "$archive" "$work/damaged.zip"
printf 'broken' >>"$work/damaged.zip"
reject "$work/damaged.zip" "Archive checksum mismatch"
reject "$archive" "does not match the expected Apple signing identity"
if [[ "${1:-}" == --launch ]]; then
  [[ "${RUNNER_ENVIRONMENT:-}" == github-hosted && "${RUNNER_OS:-}" == macOS ]]
  ditto -x -k "$archive" "$work/First Install"
  swift tests/FirstLaunch.swift "$work/First Install/KeyRaft.app"
fi
