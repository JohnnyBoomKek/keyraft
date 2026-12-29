set -eu
test -f /.dockerenv
export DEBIAN_FRONTEND=noninteractive
apt-get -o Acquire::Retries=2 update > /apt.log
apt-get -y -o Acquire::Retries=2 --no-install-recommends install \
    linux-image-amd64 qemu-system-x86 qemu-system-gui \
    gnome-shell gnome-session plasma-workspace plasma-desktop kwin-wayland xserver-xorg xinit openbox \
    python3-gi gir1.2-gtk-3.0 dbus-user-session systemd-sysv udev libpam-systemd libgl1-mesa-dri \
    xauth kbd x11-utils xinput libinput-tools initramfs-tools e2fsprogs systemd-timesyncd >>/apt.log 2>&1 || { tail -12 /apt.log; exit 1; }
tail -5 /apt.log
