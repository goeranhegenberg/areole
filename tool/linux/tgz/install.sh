#!/bin/sh
# Installiert Areole Mindmap fuer den aktuellen Benutzer (ohne root):
# Programm nach ~/.local/lib/areole, Startmenue-Eintrag, Symbole und Dateitypen
# (.areole mit eigenem Dateisymbol; .mmap, .xmind, .mm, .smmx, .canvas, .mmd,
# .puml, .opml, .md unter "Oeffnen mit -> Areole Mindmap"). Erneut ausfuehren
# = aktualisieren.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
data=${XDG_DATA_HOME:-$HOME/.local/share}
lib=$HOME/.local/lib/areole
bin=$HOME/.local/bin
id=com.intsode.areole

[ -x "$here/areole" ] || { echo "areole fehlt neben install.sh - Archiv vollstaendig entpacken." >&2; exit 1; }
mkdir -p "$lib" "$bin" "$data/applications" "$data/mime/packages" "$data/metainfo"
if [ "$here" != "$lib" ]; then
  rm -rf "$lib.neu"
  mkdir -p "$lib.neu"
  cp -a "$here/areole" "$here/lib" "$here/data" "$lib.neu/"
  rm -rf "$lib"
  mv "$lib.neu" "$lib"
fi
ln -sf "$lib/areole" "$bin/areole"
sed "s|@EXEC@|$lib/areole|g" "$here/share/applications/$id.desktop" > "$data/applications/$id.desktop"
cp "$here/share/mime/packages/$id.xml" "$data/mime/packages/"
cp "$here/share/metainfo/$id.metainfo.xml" "$data/metainfo/"
cp -r "$here/share/icons/hicolor" "$data/icons/" 2>/dev/null || { mkdir -p "$data/icons"; cp -r "$here/share/icons/hicolor" "$data/icons/"; }
command -v update-mime-database >/dev/null && update-mime-database "$data/mime" || true
command -v update-desktop-database >/dev/null && update-desktop-database "$data/applications" || true
command -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -q -t "$data/icons/hicolor" || true
echo "Areole Mindmap installiert: $lib"
echo "Start ueber das Anwendungsmenue oder im Terminal: areole"
