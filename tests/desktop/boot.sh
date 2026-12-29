set -eu
test "$(cat /sys/class/dmi/id/product_name)" = 'KeyRaft desktop test'
case "$(cat /run/trial/mode)" in
  gnome|plasma) echo XDG_SESSION_TYPE=wayland >/etc/environment ;;
  *) echo XDG_SESSION_TYPE=x11 >/etc/environment ;;
esac
echo LANG=C.UTF-8 >/etc/default/locale
useradd -u 1000 -m -s /bin/bash tester
echo '[[ $- == *i* ]] && exec bash /run/trial/session.sh >"$HOME/session.log" 2>&1' >/home/tester/.bash_profile
mkdir -p /home/tester/.config/autostart
cat >/home/tester/.config/autostart/check.desktop <<'EOF'
[Desktop Entry]
Name=Check
Type=Application
Exec=/bin/bash /run/trial/window.sh
EOF
chown -R tester:tester /home/tester/.config
if grep -q seat /run/trial/mode; then
  bash /run/trial/seat.sh
fi
systemd-run --unit=report /bin/bash /run/trial/report.sh
