#!/usr/bin/env bash
# Starttest auf frischem Ubuntu (Wegwerf-Container ubuntu:24.04, ohne Toolchain):
# installiert das .deb wie ein Nutzer (erst dpkg -i, dann apt fuer die
# Abhaengigkeiten), startet Areole unter Xvfb mit echtem Datei-Portal und
# spielt "Map oeffnen -> neue Map anlegen -> speichern unter -> zweiter
# Programmstart" durch. Screenshots + Protokoll nach $OUT.
#
#   docker run --rm -v <pakete>:/pkg -v <out>:/out -v <repo>:/src:ro ubuntu:24.04 \
#     bash /src/tool/linux/smoke_test.sh /pkg/areole_<v>_amd64.deb
set -uo pipefail
DEB=${1:?Pfad zum .deb}
OUT=${OUT:-/out}
SAMPLE=${SAMPLE:-/src/test/planning/fixtures/abhaengigkeiten_ref17.mmap}
export DEBIAN_FRONTEND=noninteractive
mkdir -p "$OUT"
log() { echo "== $*" | tee -a "$OUT/smoke.log"; }
: > "$OUT/smoke.log"

log "dpkg -i $(basename "$DEB") (ohne Abhaengigkeiten, Fehler erwartet)"
apt-get update -qq >/dev/null
dpkg -i "$DEB" >>"$OUT/smoke.log" 2>&1 && log "dpkg -i: ok" || log "dpkg -i: Abhaengigkeiten fehlen (erwartet)"
log "apt-get install -f (Abhaengigkeiten nachziehen)"
apt-get install -y -f -qq >>"$OUT/smoke.log" 2>&1 || { log "FEHLER: apt-get -f"; exit 1; }
dpkg -s areole | grep -E '^(Status|Version):' | tee -a "$OUT/smoke.log"
log "Desktop-Integration"
ls /usr/share/applications/com.intsode.areole.desktop /usr/share/mime/packages/com.intsode.areole.xml | tee -a "$OUT/smoke.log"

log "Testumgebung: Xvfb, D-Bus, Datei-Portal (GTK)"
apt-get install -y -qq --no-install-recommends xvfb xauth xdotool imagemagick dbus dbus-x11 \
  xdg-desktop-portal xdg-desktop-portal-gtk unzip file xdg-utils at-spi2-core libglib2.0-bin >>"$OUT/smoke.log" 2>&1
MIME=$(gio info -a standard::content-type "$SAMPLE" 2>/dev/null | sed -n 's/.*standard::content-type: //p')
log "Dateityp von .mmap laut System: $MIME"
log "Standard-App fuer diesen Typ: $(xdg-mime query default "$MIME" 2>/dev/null)"
# Weitere Dateitypen (MIME-XML des Pakets): Typ laut System + "Oeffnen mit".
for f in /src/test/fixtures/areole/feldtest.areole /src/test/fixtures/xmind/xmind27_sommerfest_gespeichert.xmind \
         /src/test/fixtures/freeplane/freeplane_1_13.mm /src/test/fixtures/simplemind/gartenfest.smmx \
         /src/test/fixtures/canvas/obsidian_mindmap.canvas /src/test/fixtures/textformats/mermaid/doku_beispiel.mmd; do
  [ -f "$f" ] || continue
  t=$(gio info -a standard::content-type "$f" 2>/dev/null | sed -n 's/.*standard::content-type: //p')
  log "Dateityp $(basename "$f"): $t (Standard-App: $(xdg-mime query default "$t" 2>/dev/null))"
done
AREOLE_MIME=$(gio info -a standard::content-type /src/test/fixtures/areole/feldtest.areole 2>/dev/null | sed -n 's/.*standard::content-type: //p')
[ "$AREOLE_MIME" = application/vnd.intsode.areole+zip ] || log "FEHLER: .areole wird als '$AREOLE_MIME' erkannt"
# Auch ohne Endung am Inhalt (Magic "mimetype" ab Byte 30).
cp /src/test/fixtures/areole/feldtest.areole /tmp/ohne_endung
log "Dateityp .areole ohne Endung: $(gio info -a standard::content-type /tmp/ohne_endung 2>/dev/null | sed -n 's/.*standard::content-type: //p')"

export DISPLAY=:99 XDG_RUNTIME_DIR=/tmp/xdg HOME=/root
mkdir -p "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"
Xvfb :99 -screen 0 1440x900x24 -nolisten tcp >/dev/null 2>&1 &
sleep 1
eval "$(dbus-launch --sh-syntax)"
mkdir -p ~/.config/xdg-desktop-portal
printf '[preferred]\ndefault=gtk\n' > ~/.config/xdg-desktop-portal/portals.conf
/usr/libexec/xdg-desktop-portal-gtk >/tmp/xdp-gtk.log 2>&1 &
/usr/libexec/xdg-desktop-portal >/tmp/xdp.log 2>&1 &
sleep 2

shot() { import -window root "$OUT/$1.png"; log "Screenshot $1.png"; }
# Fenster suchen, hoechstens 30 s warten.
win() {
  local w i
  for i in $(seq 30); do
    w=$(xdotool search --onlyvisible --class "$1" 2>/dev/null | head -1)
    [ -n "$w" ] && { echo "$w"; return; }
    sleep 1
  done
}

mkdir -p /work && cp "$SAMPLE" /work/beispiel.mmap
log "Start: areole /work/beispiel.mmap"
areole /work/beispiel.mmap >/tmp/areole.log 2>&1 &
APP=$!
sleep 3
W=$(win com.intsode.areole)
[ -n "$W" ] || { log "FEHLER: kein Fenster"; cat /tmp/areole.log >>"$OUT/smoke.log"; shot 01_fehler; exit 1; }
log "Fenster: $W, Titel: $(xdotool getwindowname "$W")"
xdotool mousemove 720 450
shot 01_geoeffnet

log "Neue Map (Strg+N), Hauptthema und zwei Unterzweige"
# Ohne Fenstermanager folgt der Tastaturfokus dem Zeiger: in die Map klicken.
xdotool mousemove 600 650 click 1; sleep 1
xdotool key ctrl+n; sleep 3
typ() { xdotool type --delay 60 "$1"; sleep 0.5; xdotool key Return; sleep 1; }
typ 'Linux-Test'
xdotool key Tab; sleep 1.5; typ 'Ubuntu 24.04'
xdotool key Return; sleep 1.5; typ 'Snap und deb'
shot 02_neue_map

log "Speichern (Strg+S) -> Portal-Dialog"
xdotool key ctrl+s; sleep 4
shot 03_speichern_dialog
D=$(xdotool search --onlyvisible --name 'Map speichern unter' 2>/dev/null | head -1)
if [ -n "$D" ]; then
  xdotool windowfocus --sync "$D" 2>/dev/null
  xdotool key --window "$D" ctrl+a
  xdotool type --delay 30 '/work/linux_test.mmap'; xdotool key Return
  sleep 4
else
  log "FEHLER: kein Speichern-Dialog (Portal?)"; cat /tmp/xdp.log /tmp/xdp-gtk.log >>"$OUT/smoke.log"
fi
xdotool mousemove 720 450
shot 04_gespeichert
if [ -f /work/linux_test.mmap ]; then
  log "gespeichert: $(ls -l /work/linux_test.mmap)"
  unzip -l /work/linux_test.mmap | tee -a "$OUT/smoke.log"
  unzip -p /work/linux_test.mmap Document.xml | grep -o 'PlainText="[^"]*"' | tee -a "$OUT/smoke.log"
  ls -la /work | tee -a "$OUT/smoke.log"
else
  log "FEHLER: /work/linux_test.mmap fehlt"
fi

log "Zweiter Start mit Datei -> gleiches Fenster"
cp "$SAMPLE" /work/zweite.mmap
timeout 20 areole /work/zweite.mmap >/tmp/areole2.log 2>&1
log "zweiter Start beendet mit $? (0 = an laufende Instanz uebergeben)"
sleep 4
log "Fenster jetzt: $(xdotool search --onlyvisible --class com.intsode.areole | wc -l), Titel: $(xdotool getwindowname "$W")"
shot 05_zweite_datei

log "Fenstergroesse merken"
xdotool windowquit "$W" 2>/dev/null || xdotool windowclose "$W"; sleep 3
kill -TERM "$APP" 2>/dev/null
cat ~/.config/areole/window.ini 2>/dev/null | tee -a "$OUT/smoke.log"
log "Sicherungen: $(ls ~/.local/share/com.intsode.areole/backups 2>/dev/null | wc -l)"
log "Programm-Ausgabe:"; cat /tmp/areole.log >>"$OUT/smoke.log"
log "fertig"
