test "$(cat /sys/class/dmi/id/product_name)" = "KeyRaft desktop test" || exit 1
set -eux
mode=$(cat /run/trial/mode)
id
loginctl session-status || true
export LANG=C.UTF-8
export XDG_SESSION_TYPE=wayland
case "$mode" in
gnome)
  export XDG_CURRENT_DESKTOP=GNOME
  gsettings set org.gnome.shell welcome-dialog-last-shown-version 48.7
  exec gnome-session -l --session=gnome ;;
plasma)
  export XDG_CURRENT_DESKTOP=KDE
  exec startplasma-wayland ;;
x11|seat0|seat1)
  export XDG_SESSION_TYPE=x11
  exec startx /bin/bash /run/trial/openbox.sh -- :0 vt1 -keeptty -nolisten tcp ;;
esac
