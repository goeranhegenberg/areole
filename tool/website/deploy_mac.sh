#!/usr/bin/env bash
# macOS-Gegenstück zu deploy_website.ps1 -LinuxOnly (läuft auf dem Mac):
#
#   tool/website/deploy_mac.sh [--site-only] [--skip-upload]
#
# 1. lädt build/macos/packages/Areole-<v>-macos.dmg (von tool/macos/package.sh)
#    nach <RemoteDir>/downloads – dort wird nichts gelöscht, vorher/nachher wird
#    geprüft, dass alle Downloads noch da sind (--site-only: kein Upload),
# 2. baut die Projektseite wie deploy_website.ps1 -SiteOnly neu (Versionen und
#    Größen der Downloads vom Server) und tauscht sie atomar aus; /app/ und
#    /downloads/ bleiben (Hardlinks).
#
# Ziel aus $AREOLE_SERVER (user@host, steht nicht im Repo), RemoteDir
# $AREOLE_REMOTE_DIR (Standard /var/www/areole). Abzeichen: $AREOLE_PLAY_URL,
# $AREOLE_SNAP_URL. Python mit Pillow über `uv run --with pillow` (Fallback python3).
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
SERVER=${AREOLE_SERVER:-}
REMOTE=${AREOLE_REMOTE_DIR:-/var/www/areole}
SITE_ONLY=0
SKIP_UPLOAD=0
for a in "$@"; do
  case "$a" in
    --site-only) SITE_ONLY=1 ;;
    --skip-upload) SKIP_UPLOAD=1 ;;
    *) echo "unbekannte Option: $a" >&2; exit 2 ;;
  esac
done
die() { echo "FEHLER: $*" >&2; exit 1; }
step() { printf '\033[36m==> %s\033[0m\n' "$*"; }
[ -n "$SERVER" ] || die 'AREOLE_SERVER setzen (user@host, siehe CLAUDE.local.md).'

VERSION=$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' "$ROOT/pubspec.yaml")
DMG_NAME="Areole-$VERSION-macos.dmg"
DMG="$ROOT/build/macos/packages/$DMG_NAME"

remote_list() { ssh "$SERVER" "cd $REMOTE/downloads && ls -1"; }

if [ "$SITE_ONLY" = 0 ]; then
  [ -f "$DMG" ] || die "$DMG fehlt (erst: tool/macos/package.sh)"
  step 'Vorhandene Downloads auf dem Server'
  before=$(remote_list) || die "Downloads auf dem Server nicht lesbar ($REMOTE/downloads)."
  echo "$before" | sed 's/^/    /'
  if [ "$SKIP_UPLOAD" = 1 ]; then
    echo "    --skip-upload: $DMG_NAME nicht hochgeladen"
  else
    step "DMG hochladen: $DMG_NAME"
    stamp=$(date +%Y%m%d-%H%M%S)
    scp -q "$DMG" "$SERVER:/tmp/areole-mac-$stamp.dmg"
    # Nur hinzufügen/ersetzen (erst unter Hilfsnamen, dann umbenennen).
    ssh "$SERVER" "set -e; cd $REMOTE/downloads; install -m 644 /tmp/areole-mac-$stamp.dmg .$DMG_NAME.neu; mv .$DMG_NAME.neu $DMG_NAME; rm -f /tmp/areole-mac-$stamp.dmg"
    after=$(remote_list)
    for f in $before $DMG_NAME; do
      grep -qxF "$f" <<<"$after" || die "Nach dem Upload fehlt $f."
    done
    local_sum=$(shasum -a 256 "$DMG" | cut -d' ' -f1)
    remote_sum=$(ssh "$SERVER" "sha256sum $REMOTE/downloads/$DMG_NAME" | cut -d' ' -f1)
    [ "$local_sum" = "$remote_sum" ] || die "Prüfsumme der DMG auf dem Server stimmt nicht."
  fi
fi

step "Projektseite: Downloads auf $SERVER:$REMOTE/downloads lesen"
listing=$(ssh "$SERVER" "cd $REMOTE/downloads && stat -c '%s %n' *") || die 'Downloads nicht lesbar.'
size_of() { awk -v n="$1" '$2 == n { print $1 }' <<<"$listing"; }
pick() { awk '{ print $2 }' <<<"$listing" | grep -E "$1" | sort | tail -1 || true; }
human() { awk -v b="$1" 'BEGIN { mb = b / 1048576; s = (mb >= 10) ? sprintf("%.0f MB", mb) : sprintf("%.1f MB", mb); gsub(/\./, ",", s); print s }'; }

apk=$(pick '^areole-.+\.apk$')
[ -n "$apk" ] || die 'Auf dem Server fehlt die APK – erst einmal vollständig vom PC deployen.'
live=${apk#areole-}; live=${live%.apk}
win="Areole-Setup-$live.exe"; zip="Areole-$live-windows-x64.zip"; portable=''
if [ -z "$(size_of "$win")" ]; then
  win=$zip
  [ -n "$(size_of "$win")" ] || die "Auf dem Server fehlt der Windows-Download ($win)."
elif [ -n "$(size_of "$zip")" ]; then
  portable=$zip
fi
deb=$(pick '^areole_.+_amd64\.deb$'); tgz=$(pick '^areole-.+-linux-x64\.tar\.gz$'); dmg=$(pick '^Areole-.+-macos\.dmg$')
echo "    Version $live · Windows: $win${portable:+ + $portable} · Android: $apk${deb:+ · Linux: $deb}${dmg:+ · macOS: $dmg}"

args=(--version "$live" --win "$win" --apk "$apk" --out "$ROOT/build/website_site"
      "--win-size=$(human "$(size_of "$win")")" "--apk-size=$(human "$(size_of "$apk")")"
      "--zip=$portable" "--play=${AREOLE_PLAY_URL:-}" "--snap=${AREOLE_SNAP_URL:-}")
[ -n "$portable" ] && args+=("--zip-size=$(human "$(size_of "$portable")")")
[ -n "$deb" ] && args+=("--deb=$deb" "--deb-size=$(human "$(size_of "$deb")")")
[ -n "$tgz" ] && args+=("--tgz=$tgz" "--tgz-size=$(human "$(size_of "$tgz")")")
[ -n "$dmg" ] && args+=("--dmg=$dmg" "--dmg-size=$(human "$(size_of "$dmg")")")

rm -rf "$ROOT/build/website_site"
if command -v uv >/dev/null; then
  uv run -q --with pillow python "$ROOT/tool/website/build_site.py" "${args[@]}"
else
  python3 "$ROOT/tool/website/build_site.py" "${args[@]}"
fi
if [ "$SKIP_UPLOAD" = 1 ]; then step "Fertig (nur lokal): $ROOT/build/website_site"; exit 0; fi

step 'Projektseite austauschen (Web-App und Downloads bleiben)'
stamp=$(date +%Y%m%d-%H%M%S)
tarball="$ROOT/build/website_site.tgz"
# Ohne macOS-Dateiattribute (der Linux-Server kennt sie nicht und warnt sonst je Datei).
COPYFILE_DISABLE=1 tar --no-xattrs -czf "$tarball" -C "$ROOT/build/website_site" .
scp -q "$tarball" "$SERVER:/tmp/areole-site-$stamp.tgz"
ssh "$SERVER" bash -s <<EOF
set -e
new=$REMOTE.new-$stamp
mkdir -p \$new
tar -xzf /tmp/areole-site-$stamp.tgz -C \$new
rm -f /tmp/areole-site-$stamp.tgz
find \$new -type d -exec chmod 755 {} +
find \$new -type f -exec chmod 644 {} +
test -f \$new/index.html && test -f \$new/datenschutz/index.html && test -f \$new/format/index.html
test -f $REMOTE/app/index.html && test -d $REMOTE/downloads
cp -al $REMOTE/app \$new/app
cp -al $REMOTE/downloads \$new/downloads
mv $REMOTE $REMOTE.old-$stamp
mv \$new $REMOTE
rm -rf $REMOTE.old-$stamp
echo "    live: \$(ls $REMOTE | tr '\n' ' ')"
EOF
rm -f "$tarball"
step "Fertig: https://areole.intsode.com/#installieren"
[ -n "$dmg" ] && echo "    macOS: https://areole.intsode.com/downloads/$dmg"
exit 0
