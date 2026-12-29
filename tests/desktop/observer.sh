test "$(cat /sys/class/dmi/id/product_name)" = "KeyRaft desktop test" || exit 1
exec >"$HOME/window.log" 2>&1
for i in $(seq 1 20); do
    xdpyinfo >/dev/null 2>&1 && break
    sleep 1
done
export GDK_BACKEND=x11
openbox &
sleep 1
python3 -u /run/trial/window.py observer
echo $? >"$HOME/status"
wait
