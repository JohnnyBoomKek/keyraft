#!/bin/bash
# Inside the offline guest only, create an independent seat and X server.
set -eu
test "$(cat /sys/class/dmi/id/product_name)" = "KeyRaft desktop test"
useradd -m -s /bin/bash observer
chmod 711 /home/{tester,observer}
cat >/etc/udev/rules.d/72-seat-test.rules <<'EOF'
SUBSYSTEM=="drm", KERNEL=="card[0-9]*", KERNELS=="0000:00:08.0", ENV{ID_SEAT}="seat1", TAG+="seat", TAG+="master-of-seat"
EOF
if grep -qx seat1 /run/trial/mode; then
    echo 'SUBSYSTEM=="input", ATTRS{name}=="KeyRaft *", ENV{ID_SEAT}="seat1", TAG+="seat"' >>/etc/udev/rules.d/72-seat-test.rules
fi
udevadm control --reload
udevadm trigger --subsystem-match=drm
udevadm settle
auth=/home/observer/.Xauthority
runuser -u observer -- xauth -f "$auth" add :1 . "$(mcookie)"
systemd-run --unit=second-x /usr/lib/xorg/Xorg :1 -seat seat1 -sharevts -novtswitch -nolisten tcp -auth "$auth"
systemd-run --unit=second-client --uid=observer -E HOME=/home/observer -E DISPLAY=:1 -E XAUTHORITY="$auth" /bin/bash /run/trial/observer.sh
