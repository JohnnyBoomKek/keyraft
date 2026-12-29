test "$(cat /sys/class/dmi/id/product_name)" = "KeyRaft desktop test" || exit 1
exec >"$HOME/window.log" 2>&1
echo "$XDG_SESSION_TYPE $XDG_CURRENT_DESKTOP"
sleep 4
python3 -u /run/trial/window.py
echo $? >"$HOME/status"
