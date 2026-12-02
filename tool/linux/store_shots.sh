#!/usr/bin/env bash
# Screenshots fuer den Snap Store vom echten Linux-Programm (.deb in einem
# Wegwerf-Container ubuntu:24.04, Xvfb 1600x1000, mit Fenstermanager-loser
# Flaeche). Nur erfundene Beispiel-Maps aus test/store/store_maps_test.dart
# (Sommerfest, Radtour) - nie echte Packlisten.
#
#   docker run --rm -v <pakete>:/pkg:ro -v <maps>:/maps:ro -v <out>:/out ubuntu:24.04 \
#     bash /src/tool/linux/store_shots.sh /pkg/areole_<v>_amd64.deb
set -uo pipefail
DEB=${1:?Pfad zum .deb}
OUT=${OUT:-/out}
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq >/dev/null
apt-get install -y -qq "$DEB" xvfb xdotool imagemagick dbus-x11 >/dev/null 2>&1 || { echo "Installation fehlgeschlagen"; exit 1; }
export DISPLAY=:97 HOME=/root XDG_RUNTIME_DIR=/tmp/xdg
mkdir -p "$XDG_RUNTIME_DIR" "$OUT" /work ~/.config/areole && chmod 700 "$XDG_RUNTIME_DIR"
printf '[window]\nwidth=1600\nheight=1000\nmaximized=false\n' > ~/.config/areole/window.ini
Xvfb :97 -screen 0 1600x1000x24 -nolisten tcp >/dev/null 2>&1 &
sleep 1
eval "$(dbus-launch --sh-syntax)"
cp /maps/*.mmap /work/

start() {
  pkill -f /usr/lib/areole/areole 2>/dev/null; sleep 1
  areole "$@" >/tmp/areole.log 2>&1 &
  sleep 10
  xdotool mousemove 1200 850 click 1; sleep 1
}
shot() { import -window root "$OUT/$1.png"; echo "$OUT/$1.png"; }

start "/work/Sommerfest 2027.mmap"
shot 01_map
start "/work/Sommerfest Planung.mmap"
xdotool key ctrl+shift+g; sleep 3
shot 02_gantt
start "/work/Radtour Ostsee.mmap"
xdotool key ctrl+shift+o; sleep 3
shot 03_gliederung
pkill -f /usr/lib/areole/areole
