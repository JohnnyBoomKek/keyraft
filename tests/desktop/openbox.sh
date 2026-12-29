test "$(cat /sys/class/dmi/id/product_name)" = "KeyRaft desktop test" || exit 1
openbox &
sleep 1
bash /run/trial/window.sh
wait
