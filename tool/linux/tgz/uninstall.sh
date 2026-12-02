#!/bin/sh
# Entfernt eine mit install.sh angelegte Areole-Installation. Einstellungen
# und Sicherungen (~/.local/share/com.intsode.areole) bleiben, ausser mit
# --daten.
set -eu
data=${XDG_DATA_HOME:-$HOME/.local/share}
id=com.intsode.areole
rm -rf "$HOME/.local/lib/areole"
[ -L "$HOME/.local/bin/areole" ] && rm -f "$HOME/.local/bin/areole"
rm -f "$data/applications/$id.desktop" "$data/mime/packages/$id.xml" "$data/metainfo/$id.metainfo.xml"
find "$data/icons/hicolor" \( -name "$id.png" -o -name 'application-vnd.intsode.areole+zip.png' \) -delete 2>/dev/null || true
command -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -q -t "$data/icons/hicolor" 2>/dev/null || true
command -v update-mime-database >/dev/null && update-mime-database "$data/mime" || true
command -v update-desktop-database >/dev/null && update-desktop-database "$data/applications" || true
if [ "${1:-}" = "--daten" ]; then
  rm -rf "$data/$id" "${XDG_CONFIG_HOME:-$HOME/.config}/areole"
  echo "Einstellungen und Sicherungen entfernt."
fi
echo "Areole Mindmap entfernt."
