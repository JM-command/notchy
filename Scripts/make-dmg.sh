#!/bin/zsh
# Produit dist/Notchy.dmg : build Release arm64 signé ad hoc, fenêtre stylée (fond, flèche, icônes).
# Usage : Scripts/make-dmg.sh   (depuis n'importe où)
# SKIP_BUILD=1 réutilise le dernier build Release de $DERIVED_DATA (défaut build-brand-release).
# Aucune dépendance externe : xcodebuild, hdiutil, osascript (Finder), iconutil, swift.
set -euo pipefail

ROOT="${0:A:h:h}"
cd "$ROOT"
APP_NAME="Notchy"
VOL="Notchy"
DD="${DERIVED_DATA:-build-brand-release}"
DIST="$ROOT/dist"
WORK="$(mktemp -d)"
RW="$WORK/rw.dmg"
trap 'hdiutil detach "/Volumes/$VOL" -quiet 2>/dev/null || true' EXIT

echo "==> Build Release (arm64, signature ad hoc)"
[ "${SKIP_BUILD:-0}" = "1" ] || xcodebuild -project boringNotch.xcodeproj -scheme boringNotch -configuration Release \
  -derivedDataPath "$DD" -destination 'platform=macOS,arch=arm64' ARCHS=arm64 ONLY_ACTIVE_ARCH=YES \
  CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO CODE_SIGN_STYLE=Manual build -quiet
APP="$DD/Build/Products/Release/$APP_NAME.app"
[ -d "$APP" ] || { echo "App introuvable : $APP"; exit 1; }
# Certificat local "Notchy Local Signing" s'il existe (identité stable, les permissions macOS survivent aux mises à jour), sinon ad hoc
SIGN_ID="-"
security find-identity -v -p codesigning | grep -q "Notchy Local Signing" && SIGN_ID="Notchy Local Signing"
echo "==> Signature : $SIGN_ID"
codesign --force --deep --sign "$SIGN_ID" --preserve-metadata=entitlements "$APP"

echo "==> Fond et icône de volume"
mkdir -p "$WORK/bg" "$WORK/icon.iconset" "$DIST"
swift Scripts/make-dmg-background.swift "$WORK/bg/background.png"
ICONSET="boringNotch/Assets.xcassets/AppIcon.appiconset"
for n in 16 32 128 256 512; do
  cp "$ICONSET/icon_${n}.png" "$WORK/icon.iconset/icon_${n}x${n}.png"
  cp "$ICONSET/icon_${n}@2x.png" "$WORK/icon.iconset/icon_${n}x${n}@2x.png"
done
iconutil -c icns "$WORK/icon.iconset" -o "$WORK/VolumeIcon.icns"

echo "==> Image disque"
hdiutil detach "/Volumes/$VOL" -quiet 2>/dev/null || true
hdiutil create -size 200m -fs HFS+ -volname "$VOL" -ov "$RW" -quiet
hdiutil attach "$RW" -mountpoint "/Volumes/$VOL" -nobrowse -quiet
cp -R "$APP" "/Volumes/$VOL/"
mkdir "/Volumes/$VOL/.background"
cp "$WORK/bg/background.png" "/Volumes/$VOL/.background/background.png"

echo "==> Mise en page Finder"
osascript <<OSA
tell application "Finder"
  tell disk "$VOL"
    open
    make new alias file at it to (POSIX file "/Applications" as alias) with properties {name:"Applications"}
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 860, 520}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 112
    set text size of opts to 13
    set background picture of opts to file ".background:background.png"
    set position of item "$APP_NAME.app" of container window to {170, 190}
    set position of item "Applications" of container window to {490, 190}
    update without registering applications
    delay 2
    close
  end tell
end tell
OSA
sync; sleep 2
# Icône du dossier Applications posée sur l'alias (sinon la case reste vide sur macOS récent)
swift -e 'import AppKit; let i = NSWorkspace.shared.icon(forFile: "/Applications"); i.size = NSSize(width: 512, height: 512); _ = NSWorkspace.shared.setIcon(i, forFile: "/Volumes/Notchy/Applications", options: [])' 2>/dev/null || true
cp "$WORK/VolumeIcon.icns" "/Volumes/$VOL/.VolumeIcon.icns"
SetFile -c icnC "/Volumes/$VOL/.VolumeIcon.icns" 2>/dev/null || true
SetFile -a C "/Volumes/$VOL"
chflags hidden "/Volumes/$VOL/.background" "/Volumes/$VOL/.VolumeIcon.icns" 2>/dev/null || true
hdiutil detach "/Volumes/$VOL" -quiet

echo "==> Compression"
rm -f "$DIST/$APP_NAME.dmg" 2>/dev/null || true
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -o "$DIST/$APP_NAME.dmg" -quiet
echo "OK : $DIST/$APP_NAME.dmg"
