#!/bin/sh
# Compile notchy-bridge (SwiftPM local) et l'embarque dans Contents/Helpers.
set -eu

PKG="$SRCROOT/Packages/NotchyBridge"
SCRATCH="$DERIVED_FILE_DIR/notchy-bridge-build"
DEST="$TARGET_BUILD_DIR/$CONTENTS_FOLDER_PATH/Helpers"

# Environnement propre : les variables d'Xcode (SDKROOT, ARCHS, etc.) perturbent un swift build imbriqué.
env -i HOME="$HOME" PATH="/usr/bin:/bin:/usr/sbin:/sbin:/Library/Developer/CommandLineTools/usr/bin" \
  DEVELOPER_DIR="${DEVELOPER_DIR:-}" \
  /usr/bin/xcrun swift build -c release --arch arm64 --product notchy-bridge \
    --package-path "$PKG" --scratch-path "$SCRATCH" >&2

BIN="$(find "$SCRATCH" -path '*release/notchy-bridge' -type f -perm -u+x | head -n 1)"
[ -n "$BIN" ] || { echo "error: notchy-bridge introuvable après compilation" >&2; exit 1; }

mkdir -p "$DEST"
cp -f "$BIN" "$DEST/notchy-bridge"
if [ -n "${EXPANDED_CODE_SIGN_IDENTITY:-}" ]; then
  /usr/bin/codesign --force --sign "$EXPANDED_CODE_SIGN_IDENTITY" --timestamp=none "$DEST/notchy-bridge"
fi
