#!/usr/bin/env bash
# Baut Areole fuer Linux und packt .deb + .tar.gz (laeuft im Build-Container,
# siehe tool/linux/Dockerfile und tool/linux/build_linux.ps1).
#
#   tool/linux/package.sh all  [out]             flutter build linux + .deb + .tar.gz
#   tool/linux/package.sh pack [out]             nur packen (vorhandener Release-Build)
#   tool/linux/package.sh integration <ziel> <exec> <icon>
#                                                 .desktop, MIME-XML, AppStream, Icons
#                                                 (auch fuer snapcraft.yaml)
#
# Die Kennung des .mmap-Dateityps steht nicht in diesem Skript: sie kommt aus
# lib/format/mmap/format_ids.dart (mmapMimeType, tool/linux/mime_type.dart).
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
HERE="$ROOT/tool/linux"
APP_ID=com.intsode.areole

die() { echo "FEHLER: $*" >&2; exit 1; }

version() {
  sed -n 's/^version:[[:space:]]*\([0-9][0-9.]*\).*/\1/p' "$ROOT/pubspec.yaml" | head -1
}

mmap_mime() {
  # Zentral in lib/format/mmap/format_ids.dart (dort aus Teilen zusammengesetzt).
  local m
  m=$(cd "$ROOT" && dart run tool/linux/mime_type.dart 2>/dev/null | tail -1)
  case "$m" in application/*) echo "$m";; *) die "MIME-Typ nicht ermittelt (dart run tool/linux/mime_type.dart, vorher flutter pub get).";; esac
}

# integration <ziel> <exec> <icon>: share/-Baum mit allem, was der Desktop braucht.
integration() {
  local dest=$1 exec=$2 icon=$3 mime ver date
  mime=$(mmap_mime); ver=$(version); date=$(date -u +%Y-%m-%d)
  [ -n "$ver" ] || die "Keine Version in pubspec.yaml."
  mkdir -p "$dest/applications" "$dest/mime/packages" "$dest/metainfo" "$dest/icons"
  sed -e "s|@EXEC@|$exec|g" -e "s|@ICON@|$icon|g" -e "s|@MIME@|$mime|g" \
    "$HERE/$APP_ID.desktop.in" > "$dest/applications/$APP_ID.desktop"
  sed -e "s|@MIME@|$mime|g" "$HERE/$APP_ID.mime.xml.in" > "$dest/mime/packages/$APP_ID.xml"
  sed -e "s|@MIME@|$mime|g" -e "s|@VERSION@|$ver|g" -e "s|@DATE@|$date|g" \
    "$HERE/$APP_ID.metainfo.xml.in" > "$dest/metainfo/$APP_ID.metainfo.xml"
  python3 "$ROOT/tool/icon/make_icon.py" linux "$dest/icons" "$APP_ID" >/dev/null
  # Dateisymbol fuer .areole (hicolor/*/mimetypes, Name wie in der MIME-XML).
  python3 "$ROOT/tool/icon/make_document_icon.py" linux "$dest/icons" >/dev/null
  if command -v xmllint >/dev/null; then
    xmllint --noout "$dest/mime/packages/$APP_ID.xml" || die "MIME-XML ungueltig (Ausgabe oben)."
  fi
  if command -v desktop-file-validate >/dev/null; then
    # Snap: Icon=${SNAP}/... ist dort richtig, gilt dem Pruefer aber als relativ.
    local check
    check=$(mktemp --suffix=.desktop)
    sed "s|^Icon=\${SNAP}/.*|Icon=$APP_ID|" "$dest/applications/$APP_ID.desktop" > "$check"
    desktop-file-validate "$check" || { rm -f "$check"; die ".desktop ungueltig (Ausgabe oben)."; }
    rm -f "$check"
  fi
  if command -v appstreamcli >/dev/null; then
    # Hinweise (z. B. fehlende Screenshots) sind kein Abbruch, Fehler schon.
    appstreamcli validate --no-net --explain "$dest/metainfo/$APP_ID.metainfo.xml" >&2 || \
      die "AppStream-Datei ungueltig (Ausgabe oben)."
  fi
}

build() {
  cd "$ROOT"
  flutter pub get
  flutter build linux --release
}

pack() {
  local out=${1:-$ROOT/build/linux/packages} ver bundle stage deb tgzdir
  ver=$(version)
  bundle="$ROOT/build/linux/x64/release/bundle"
  [ -x "$bundle/areole" ] || die "Kein Release-Build unter $bundle (erst: package.sh all)."
  mkdir -p "$out"
  # Nur die Pakete dieser Version liegen lassen.
  rm -f "$out"/areole_*.deb "$out"/areole-*-linux-x64.tar.gz "$out/$APP_ID.yml"
  stage="$ROOT/build/linux/stage"
  rm -rf "$stage"

  # ---------------------------------------------------------------- .deb
  deb="$stage/deb"
  mkdir -p "$deb/DEBIAN" "$deb/usr/lib/areole" "$deb/usr/bin" "$deb/usr/share/doc/areole"
  cp -a "$bundle/." "$deb/usr/lib/areole/"
  ln -s ../lib/areole/areole "$deb/usr/bin/areole"
  integration "$deb/usr/share" areole "$APP_ID"
  cat > "$deb/usr/share/doc/areole/copyright" <<EOF
Areole Mindmap
Copyright (c) $(date -u +%Y) INTSODE, Goeran Hegenberg <info@intsode.com>
https://areole.intsode.com/

Gebuendelte Schriften: Inter und Selawik (SIL Open Font License 1.1),
siehe /usr/lib/areole/data/flutter_assets/assets/fonts/.
EOF
  # Abhaengigkeiten aus den gelinkten Bibliotheken ermitteln.
  local shl tmp
  tmp=$(mktemp -d)
  mkdir -p "$tmp/debian"
  printf 'Source: areole\n\nPackage: areole\nArchitecture: any\n' > "$tmp/debian/control"
  shl=$(cd "$tmp" && dpkg-shlibdeps -O -l"$deb/usr/lib/areole/lib" \
          "$deb/usr/lib/areole/areole" $(find "$deb/usr/lib/areole/lib" -name '*.so' -type f) 2>/dev/null \
        | sed -n 's/^shlibs:Depends=//p')
  rm -rf "$tmp"
  [ -n "$shl" ] || die "dpkg-shlibdeps lieferte keine Abhaengigkeiten."
  # Die Flutter-Engine laedt EGL/GLES erst zur Laufzeit (dlopen).
  shl="$shl, libegl1, libgles2"
  cat > "$deb/DEBIAN/control" <<EOF
Package: areole
Version: $ver
Architecture: amd64
Maintainer: INTSODE <info@intsode.com>
Installed-Size: $(du -sk "$deb/usr" | cut -f1)
Depends: $shl
Recommends: libgl1-mesa-dri, xdg-desktop-portal, xdg-desktop-portal-gnome | xdg-desktop-portal-gtk | xdg-desktop-portal-kde
Section: misc
Priority: optional
Homepage: https://areole.intsode.com/
Description: Mindmaps und Checklisten (.areole, .mmap, XMind, Freeplane ...)
 Areole oeffnet, bearbeitet und speichert Mindmaps im verbreiteten Format
 mit der Endung mmap, verlustfrei, dazu das offene Format .areole, XMind,
 FreeMind/Freeplane, SimpleMind, JSON Canvas, Mermaid, PlantUML, OPML und
 Markdown. Map, Gliederung, Abhak-Modus fuer Checklisten,
 Gantt, Kanban, Export (PNG, SVG, PDF, Word, HTML, Markdown, OPML, CSV).
 Kein Konto, keine Cloud, keine Werbung.
EOF
  find "$deb" -type d -exec chmod 755 {} +
  find "$deb/usr/share" -type f -exec chmod 644 {} +
  local debfile="$out/areole_${ver}_amd64.deb"
  dpkg-deb --root-owner-group -Zxz --build "$deb" "$debfile" >/dev/null
  echo "deb:    $debfile ($(du -h "$debfile" | cut -f1))"
  if command -v lintian >/dev/null; then
    lintian --no-tag-display-limit --suppress-tags \
      no-changelog,no-manual-page,embedded-library,unstripped-binary-or-object,dir-or-file-in-opt,binary-without-manpage,extended-description-line-too-long,hardening-no-fortify-functions,shared-library-lacks-prerequisites,shared-lib-without-dependency-information,custom-library-search-path,spelling-error-in-binary \
      "$debfile" || true
  fi

  # ---------------------------------------------------------------- .tar.gz
  tgzdir="$stage/tgz/areole-$ver-linux-x64"
  mkdir -p "$tgzdir"
  cp -a "$bundle/." "$tgzdir/"
  integration "$tgzdir/share" "@EXEC@" "$APP_ID"
  # Exec setzt install.sh auf den echten Pfad; Platzhalter bleibt im Archiv.
  cp "$HERE/tgz/install.sh" "$HERE/tgz/uninstall.sh" "$tgzdir/"
  chmod 755 "$tgzdir/install.sh" "$tgzdir/uninstall.sh"
  sed -e "s|@VERSION@|$ver|g" "$HERE/tgz/LIESMICH.txt" > "$tgzdir/LIESMICH.txt"
  local tgzfile="$out/areole-$ver-linux-x64.tar.gz"
  tar -C "$stage/tgz" --owner=0 --group=0 -czf "$tgzfile" "areole-$ver-linux-x64"
  echo "tar.gz: $tgzfile ($(du -h "$tgzfile" | cut -f1))"

  # Flatpak-Manifest (Vorbereitung Flathub) mit Pruefsumme des tar.gz.
  sed -e "s|@VERSION@|$ver|g" -e "s|@SHA256@|$(sha256sum "$tgzfile" | cut -d' ' -f1)|g" \
    "$HERE/flatpak/$APP_ID.yml.in" > "$out/$APP_ID.yml"
}

cmd=${1:-all}
case "$cmd" in
  all) shift || true; build; pack "${1:-}";;
  pack) shift; pack "${1:-}";;
  integration) shift; [ $# -eq 3 ] || die "integration <ziel> <exec> <icon>"; integration "$@";;
  *) die "Unbekannt: $cmd (all | pack | integration)";;
esac
