#!/bin/bash
set -eu
build/KeyRaft.app/Contents/MacOS/KeyRaft --screens
for prefix in build/{Welcome,Devices,Receiver,Display,Settings,Controls,Long} docs/images/desk; do
  for theme in light dark; do
    test -s "$prefix-$theme.png"
    sips -g pixelWidth "$prefix-$theme.png" | grep -Eq 'pixelWidth: [1-9]'
  done
  ! cmp -s "$prefix-light.png" "$prefix-dark.png" || exit 1
done
