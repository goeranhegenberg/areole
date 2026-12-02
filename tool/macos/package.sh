#!/usr/bin/env bash
# Baut Areole für macOS und packt das Disk-Image (läuft auf einem Mac mit
# Xcode und Flutter, CLAUDE.md §12).
#
#   tool/macos/package.sh [all]    flutter build macos + areole-mcp + .dmg
#   tool/macos/package.sh pack     nur packen (vorhandener Release-Build)
#
# Ergebnis: build/macos/packages/Areole-<version>-macos.dmg (Universal: Apple
# Silicon + Intel) mit Areole.app, Verknüpfung „Programme" und LIESMICH.txt.
#
# Signatur: ohne weitere Angaben ad hoc („-", läuft, aber Gatekeeper fragt
# beim ersten Start). Mit Developer-ID-Zertifikat im Schlüsselbund:
#   AREOLE_SIGN_ID="Developer ID Application: … (TEAMID)"   signiert mit
#     Hardened Runtime,
#   AREOLE_NOTARY_PROFILE=<profil>   zusätzlich notarisieren und heften
#     (Profil vorher: xcrun notarytool store-credentials <profil> …).
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
HERE="$ROOT/tool/macos"
MODE=${1:-all}
APP="$ROOT/build/macos/Build/Products/Release/Areole.app"
OUT="$ROOT/build/macos/packages"
SIGN_ID=${AREOLE_SIGN_ID:--}

die() { echo "FEHLER: $*" >&2; exit 1; }
cd "$ROOT"

VERSION=$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' pubspec.yaml)
[ -n "$VERSION" ] || die "Version nicht in pubspec.yaml gefunden"

if [ "$MODE" = all ]; then
  flutter build macos --release
elif [ "$MODE" != pack ]; then
  die "unbekannter Modus: $MODE (all|pack)"
fi
[ -d "$APP" ] || die "$APP fehlt (erst: tool/macos/package.sh all)"

# KI-Zugriff ohne Fenster (areole-mcp, docs/mcp.md): das Bundle von
# `dart build cli` unverändert (bin/ + lib/ mit objective_c.dylib, das
# Programm sucht es unter ../lib) nach Contents/Helpers/areole-mcp – dort
# sucht der Dialog „KI verbinden" (mcpCliPath).
MCP_OUT="$ROOT/build/macos/areole_mcp"
dart build cli -t bin/areole_mcp.dart -o "$MCP_OUT"
[ -x "$MCP_OUT/bundle/bin/areole_mcp" ] || die "areole-mcp wurde nicht gebaut"
HELPER="$APP/Contents/Helpers/areole-mcp"
rm -rf "$APP/Contents/Helpers" "$APP/Contents/MacOS/areole-mcp"
mkdir -p "$APP/Contents/Helpers"
ditto "$MCP_OUT/bundle" "$HELPER"
"$HELPER/bin/areole_mcp" --version >/dev/null || die "areole-mcp startet nicht"

# Signieren: erst das Hilfsprogramm, dann das Paket (die Flutter-Frameworks
# sind schon vom Build signiert; --deep würde sie ohne Runtime neu signieren).
SIGN_OPTS=(--force --sign "$SIGN_ID" --timestamp=none)
if [ "$SIGN_ID" != - ]; then
  SIGN_OPTS=(--force --sign "$SIGN_ID" --timestamp --options runtime)
  find "$APP/Contents/Frameworks" -maxdepth 1 \( -name '*.framework' -o -name '*.dylib' \) \
    -exec codesign "${SIGN_OPTS[@]}" {} \;
fi
find "$HELPER/lib" -name '*.dylib' -exec codesign "${SIGN_OPTS[@]}" {} \;
codesign "${SIGN_OPTS[@]}" "$HELPER/bin/areole_mcp"
codesign "${SIGN_OPTS[@]}" --entitlements "$ROOT/macos/Runner/Release.entitlements" "$APP"
codesign --verify --strict --verbose=2 "$APP"

# Disk-Image: App, Verknüpfung „Programme", Hinweise.
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/Areole.app"
ln -s /Applications "$STAGE/Programme"
sed "s/@VERSION@/$VERSION/g" "$HERE/LIESMICH.txt.in" > "$STAGE/LIESMICH.txt"
mkdir -p "$OUT"
DMG="$OUT/Areole-$VERSION-macos.dmg"
rm -f "$DMG"
hdiutil create -volname "Areole $VERSION" -srcfolder "$STAGE" -fs HFS+ \
  -format UDZO -imagekey zlib-level=9 -ov "$DMG" >/dev/null
if [ "$SIGN_ID" != - ]; then
  codesign --force --sign "$SIGN_ID" --timestamp "$DMG"
  if [ -n "${AREOLE_NOTARY_PROFILE:-}" ]; then
    xcrun notarytool submit "$DMG" --keychain-profile "$AREOLE_NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG"
  fi
fi
( cd "$OUT" && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256" )

echo "Fertig: $DMG"
lipo -archs "$APP/Contents/MacOS/Areole" | sed 's/^/Architekturen: /'
cat "$DMG.sha256"
