#!/bin/bash
set -eu
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
export HOME="$sandbox/home" PATH="$sandbox:$PATH"
mkdir "$HOME"
cp linux/Install-KeyRaft linux/keyraft.service "$sandbox"
cd "$sandbox"
printf '#!/bin/bash\nexit 0\n' > keyraft
printf '#!/bin/bash\necho "Device 02:11:22:33:44:55 My computer"\n' > bluetoothctl
printf '#!/bin/bash\necho "$*" >> "$HOME/service-calls"\n' > systemctl
cat > zenity <<'MOCK'
#!/bin/bash
if [[ $1 == --list ]]; then echo 02:11:22:33:44:55; fi
if [[ $1 == --question && -n ${CANCEL:-} ]]; then exit 1; fi
exit 0
MOCK
printf '#!/bin/bash\ntouch "$HOME/shown"\n' > Show-KeyRaft
chmod +x keyraft bluetoothctl systemctl zenity Show-KeyRaft
CANCEL=1 ./Install-KeyRaft
test ! -f "$HOME/.local/bin/keyraft"
test ! -f "$HOME/shown"
./Install-KeyRaft
test -x "$HOME/.local/bin/keyraft"
test -f "$HOME/shown"
grep -q '^KEYRAFT_MAC=02:11:22:33:44:55$' "$HOME/.config/keyraft/receiver.env"
grep -q 'restart keyraft.service' "$HOME/service-calls"
./Install-KeyRaft
cmp keyraft "$HOME/.config/keyraft/previous-receiver"
echo "Isolated install, cancel and backup passed"
