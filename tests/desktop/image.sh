#!/bin/bash
# Run inside the disposable build container only.
set -euo pipefail
test -f /.dockerenv && test -x /probe
cd /
mkdir -p /setup/{dev,proc,sys,run,mnt,root,tmp,media,srv,opt,etc}
chmod 1777 /setup/tmp
echo keyraft-guest >/setup/etc/hostname
echo '127.0.0.1 localhost keyraft-guest' >/setup/etc/hosts
: >/setup/etc/machine-id
echo '/dev/vda / ext4 defaults 0 1' >/setup/etc/fstab
echo 'KERNEL=="uinput", OWNER="1000", MODE="0600"' >etc/udev/rules.d/99-keyraft.rules
echo uinput >etc/modules-load.d/keyraft.conf
mkdir -p etc/systemd/system/getty@tty1.service.d etc/systemd/system/getty.target.wants
cat >etc/systemd/system/getty@tty1.service.d/test.conf <<'EOF'
[Unit]
Requires=guest.service
After=guest.service
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin tester --noclear %I linux
Restart=no
EOF
cat >etc/systemd/system/guest.service <<'EOF'
[Unit]
After=systemd-logind.service dev-vdb.device
Requires=dev-vdb.device
[Service]
Type=oneshot
ExecStart=/bin/bash -c 'mkdir /run/trial && tar -xf /dev/vdb -C /run/trial && bash /run/trial/boot.sh'
RemainAfterExit=yes
EOF
ln -sf /lib/systemd/system/multi-user.target etc/systemd/system/default.target
ln -sf /lib/systemd/system/getty@.service etc/systemd/system/getty.target.wants/getty@tty1.service
truncate -s 5G /guest.img
# Stream a complete guest filesystem into the image. Avoid duplicating
# the many small files in the build container's writable layer.
tar --anchored --exclude=usr/local --exclude=var/cache/apt --exclude=var/lib/apt \
    --exclude=etc/hosts --exclude=etc/resolv.conf --exclude=etc/hostname \
    --exclude=etc/machine-id --exclude=etc/fstab \
    -cf - bin sbin lib lib64 usr etc var home probe \
    -C /setup dev proc sys run mnt root tmp media srv opt ./etc/{hostname,hosts,machine-id,fstab} |
    mkfs.ext4 -N 450000 -q -F -d - /guest.img
