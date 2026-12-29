#!/bin/bash
set -euo pipefail
cd /trial
echo "$1" >mode
tar -cf /data.tar *.sh window.py mode
extra=()
case "$1" in
    seat0|seat1) extra=(-device virtio-gpu-pci,addr=08.0) ;;
    gnome|plasma|x11) ;;
    *) exit 2 ;;
esac
timeout 105 qemu-system-x86_64 -nodefaults -enable-kvm -cpu host -smp 2 -m 2600 \
    -smbios 'type=1,product=KeyRaft desktop test' \
    -machine q35 "${extra[@]}" -display none -device virtio-vga -nic none -serial stdio -monitor unix:/monitor,server=on,wait=off \
    -drive file=/guest.img,if=virtio,format=raw,snapshot=on \
    -drive file=/data.tar,if=virtio,format=raw,readonly=on \
    -kernel /boot/vmlinuz-* -initrd /boot/initrd.img-* \
    -append 'root=/dev/vda rw quiet console=tty0 console=ttyS0 systemd.show_status=false systemd.mask=serial-getty@ttyS0.service' -no-reboot |
    stdbuf -oL tr -d '\r' | tee /result | while IFS= read -r line; do
        echo "$line"
        if [[ "$line" == "Dismiss GNOME overview" ]]; then
            python3 -c 'import socket; s=socket.socket(socket.AF_UNIX); s.connect("/monitor"); s.recv(4096); s.sendall(b"sendkey esc\n"); s.recv(4096)'
        fi
    done
grep -qx 'EXIT 0' /result
grep -q '^test hardware::desktop_guest ... ok' /result
case "$1" in
    seat0|seat1)
        grep -qx 'OBSERVER 0' /result
        grep -qx 'Both seats active' /result ;;
    gnome) grep -qx 'Running gnome-shell' /result ;;
    plasma) grep -qx "Running kwin_wayland" /result && grep -qx "Running plasmashell" /result ;;
esac
