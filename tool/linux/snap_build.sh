#!/usr/bin/env bash
# Baut den Snap im Container (laeuft auf dem Build-Server-Host, nutzt nur Docker).
#   bash tool/linux/snap_build.sh <arbeitsordner> <build-image>
# Ergebnis: <arbeitsordner>/src/build/linux/packages/areole_<v>_amd64.snap
#           <arbeitsordner>/src/build/linux/packages/snap-review.txt
set -euo pipefail
WORK=${1:?arbeitsordner}; BASE=${2:?image}
SRC=$WORK/src; SNAPSRC=$WORK/snapsrc; OUT=$SRC/build/linux/packages
IMG=areole-snap-build:latest
NAME=areole-snap

docker build -q -t $IMG --build-arg BASE=$BASE -f $SRC/tool/linux/Dockerfile.snap $SRC/tool/linux >/dev/null
# Sauberer Quellstand ohne Build-Reste (snapcraft kopiert das ganze Projekt).
rm -rf $SNAPSRC && mkdir -p $SNAPSRC
tar -C $SRC --exclude=./build --exclude=./.dart_tool -cf - . | tar -C $SNAPSRC -xf -
docker rm -f $NAME >/dev/null 2>&1 || true
# AppArmor fuer snapd/snap-confine im Container als "aus" melden (sonst bricht
# snap-confine ab bzw. snapd wuerde Profile in den Host-Kernel laden).
printf 'N\n' > $WORK/apparmor_enabled
docker run -d --name $NAME --privileged --cgroupns=private \
  --tmpfs /run --tmpfs /run/lock --tmpfs /tmp:exec \
  -v $WORK/apparmor_enabled:/sys/module/apparmor/parameters/enabled:ro \
  -v $SNAPSRC:/project -v areole-pub-cache:/root/.pub-cache $IMG >/dev/null
# Beim Ende: Snaps aushaengen (gibt die Loop-Geraete frei), Container weg.
cleanup() {
  docker exec $NAME bash -c 'systemctl stop snapd.service snapd.socket 2>/dev/null;
    grep " /snap/" /proc/mounts | cut -d" " -f2 | sort -r | xargs -r -n1 umount -l' >/dev/null 2>&1 || true
  docker rm -f $NAME >/dev/null 2>&1 || true
}
trap cleanup EXIT
x() { docker exec -e LANG=C.UTF-8 $NAME bash -lc "$*"; }
for i in $(seq 60); do x 'systemctl is-active snapd.socket' >/dev/null 2>&1 && break; sleep 2; done
# Snaps per Loop-Geraet statt snapfuse einhaengen: Geraeteknoten anlegen, die
# Docker nicht mitbringt, und /dev/fuse im Container verbergen.
x 'for i in $(seq 0 63); do [ -e /dev/loop$i ] || mknod /dev/loop$i b 7 $i; done; rm -f /dev/fuse'
x 'systemctl start snapd.service; snap wait system seed.loaded'
# Der Host hat AppArmor-Profile fuer snap-confine seiner snapd-Revisionen
# (Pfad-Bindung greift auch im Container und verbietet dort snap-update-ns).
# Deshalb im Container eine snapd-Revision nehmen, die der Host nicht hat.
host_revs=" $(ls /snap/snapd 2>/dev/null | tr '\n' ' ') "
chan=''
for c in latest/candidate latest/beta latest/edge latest/stable; do
  rev=$(x "snap info snapd | sed -n 's|^  $c: .*(\([0-9]*\)).*|\1|p'" | head -1)
  if [ -n "$rev" ] && [[ "$host_revs" != *" $rev "* ]]; then chan=$c; break; fi
done
[ -n "$chan" ] || { echo "Keine snapd-Revision ohne Host-Profil gefunden (Host: $host_revs)."; exit 1; }
echo "snapd im Container: $chan (Revision $rev, Host: $host_revs)"
x "snap install snapd --channel=$chan >/dev/null 2>&1 || snap refresh snapd --channel=$chan; sleep 3; snap version | head -2"
x 'snap install snapcraft --classic && snap install review-tools'
x 'cd /project && export PATH=/snap/bin:$PATH && snapcraft pack --destructive-mode --verbosity=brief' 2>&1 | tee $WORK/snap.log | tail -25
snap=$(ls $SNAPSRC/*.snap | head -1)
mkdir -p $OUT && rm -f $OUT/*.snap && cp $snap $OUT/
# review-tools ist selbst ein strikter Snap und sieht nur das Home-Verzeichnis.
x "cp /project/$(basename $snap) /root/ && cd /root && /snap/bin/review-tools.snap-review $(basename $snap)" > $OUT/snap-review.txt 2>&1 || true
cat $OUT/snap-review.txt
x "unsquashfs -ll /project/$(basename $snap) | grep -E 'meta/|usr/share/(applications|metainfo)' " || true
x "unsquashfs -p 1 -cat /project/$(basename $snap) meta/snap.yaml 2>/dev/null || unsquashfs -d /tmp/sq /project/$(basename $snap) meta/snap.yaml >/dev/null && cat /tmp/sq/meta/snap.yaml" || true
# Starttest des Snaps (im Container ohne AppArmor: prueft Paket, Starter,
# gnome-Laufzeit und Grafik, nicht die Sandbox-Regeln).
x "snap install --dangerous /project/$(basename $snap) && snap connections areole | head -20" || true
x 'export DISPLAY=:98; (Xvfb :98 -screen 0 1440x900x24 -nolisten tcp >/dev/null 2>&1 &); sleep 1;
   eval "$(dbus-launch --sh-syntax)"; mkdir -p /root/test && cp /project/test/planning/fixtures/abhaengigkeiten_ref17.mmap /root/test/beispiel.mmap;
   (/snap/bin/areole /root/test/beispiel.mmap > /tmp/snap_run.log 2>&1 &); sleep 20;
   import -window root /root/snap_start.png; xdotool search --onlyvisible --class com.intsode.areole getwindowname %@ 2>/dev/null; tail -5 /tmp/snap_run.log' || true
docker cp $NAME:/root/snap_start.png $OUT/snap_start.png 2>/dev/null || true
ls -la $OUT
