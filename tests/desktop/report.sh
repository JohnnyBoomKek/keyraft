test "$(cat /sys/class/dmi/id/product_name)" = "KeyRaft desktop test" || exit 1
exec >/dev/ttyS0 2>&1
echo "Trial $(cat /run/trial/mode)"
for i in $(seq 1 65); do
    if grep -qx gnome /run/trial/mode && [ -f /home/tester/window.log ] &&
       grep -q 'focused False' /home/tester/window.log && ! test -e /run/focus; then
        touch /run/focus
        echo 'Dismiss GNOME overview'
    fi
    if test -f /home/tester/status; then
        if ! test -d /home/observer || test -f /home/observer/status; then break; fi
    fi
    if [ "$i" -gt 8 ] && ! pgrep -u tester -f 'gnome-session|startplasma|startx|xinit|gnome-shell|org.gnome.Shell@wayland|kwin_wayland|Xorg' >/dev/null; then break; fi
    sleep 1
done
loginctl list-sessions
if ! grep -qx 0 /home/tester/status; then
    journalctl -b _UID=1000 --no-pager | grep -iE 'gnome-shell|org.gnome.Shell@wayland|kwin|plasmashell|error|failed|permission' | tail -60
fi
for process in gnome-shell kwin_wayland plasmashell Xorg; do
    if pgrep -x "$process" >/dev/null; then echo "Running $process"; fi
done
ls -l /dev/uinput
tail -30 /home/tester/session.log
cat /home/tester/window.log
journalctl -b -p err --no-pager | tail -15
if test -d /home/observer; then
    loginctl list-seats
    if loginctl show-seat seat0 >/dev/null && loginctl show-seat seat1 >/dev/null; then
        echo "Both seats active"
    fi
    cat /home/observer/window.log
    tail -10 /var/log/Xorg.1.log
    echo "OBSERVER $(cat /home/observer/status)"
fi
echo "EXIT $(cat /home/tester/status)"
systemctl poweroff
