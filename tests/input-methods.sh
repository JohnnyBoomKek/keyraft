#!/bin/bash
# Run in a private bus and temporary home. Never change a desktop user's input method.
set -eu
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
env -i HOME="$temp" XDG_RUNTIME_DIR="$temp" PATH=/usr/bin:/bin LANG=en_US.UTF-8 dbus-run-session -- bash -se <<'SESSION'
mkdir -p "$HOME/.config/fcitx5"
cat > "$HOME/.config/fcitx5/profile" <<'PROFILE'
[Groups/0]
Name=Fixture
Default Layout=us
DefaultIM=keyboard-de

[Groups/0/Items/0]
Name=keyboard-us
Layout=

[Groups/0/Items/1]
Name=keyboard-de
Layout=

[Groups/0/Items/2]
Name=keyboard-jp
Layout=

[GroupOrder]
0=Fixture
PROFILE
fcitx5 -D -k --disable=all --enable=keyboard,dbus,dbusfrontend --verbose '*=1' &
pid=$!
trap 'fcitx5-remote -e || true; wait "$pid" || true' EXIT
for i in {1..50}; do
  if fcitx5-remote --check >/dev/null; then break; fi
  sleep 0.1
done
python3 - <<'PYTHON'
import dbus
import subprocess
bus = dbus.SessionBus()
def interface(path, role):
    return dbus.Interface(bus.get_object("org.fcitx.Fcitx5", path), "org.fcitx.Fcitx." + role)
im = interface("/org/freedesktop/portal/inputmethod", "InputMethod1")
path, _ = im.CreateInputContext([("program", "keyraft-test")])
context = interface(path, "InputContext1")
context.FocusIn()
for layout in ("de", "jp", "us"):
    name = "keyboard-" + layout
    subprocess.run(["fcitx5-remote", "-s", name], check=True)
    selected = subprocess.check_output(["fcitx5-remote", "-n"], text=True).strip()
    assert selected == name, (name, selected)
    print("Selected", selected)
context.FocusOut()
context.DestroyIC()
PYTHON
SESSION
