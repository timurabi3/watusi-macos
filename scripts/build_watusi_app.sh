#!/bin/bash
set -euo pipefail

# Builds a self-contained, single-app "WhatsApp Watusi.app" in ~/Applications
# from the installed /Applications/WhatsApp.app without modifying stock WhatsApp
# or colliding with its data container / Keychain.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
STOCK_APP="/Applications/WhatsApp.app"
DEST_DIR="${1:-$HOME/Applications}"
DEST_APP="$DEST_DIR/WhatsApp Watusi.app"
DYLIB_SRC="$ROOT_DIR/build/libwatusimac.dylib"
ENTITLEMENTS="$SCRIPT_DIR/entitlements.plist"
PATCH_SCRIPT="$SCRIPT_DIR/patch_whatsapp.py"

if [ ! -d "$STOCK_APP" ]; then
    echo "[-] Stock WhatsApp not found at $STOCK_APP" >&2
    exit 1
fi

echo "[*] Building arm64 Mac Catalyst libwatusimac.dylib..."
(cd "$ROOT_DIR" && make)

if pgrep -f "$DEST_APP/Contents/MacOS/WhatsApp" >/dev/null 2>&1; then
    echo "[*] Closing running WhatsApp Watusi instance..."
    pkill -f "$DEST_APP/Contents/MacOS/WhatsApp" || true
    sleep 1
fi

mkdir -p "$DEST_DIR"
rm -rf "$DEST_APP"

echo "[*] Copying stock WhatsApp bundle -> $DEST_APP (leaving stock untouched)..."
cp -R "$STOCK_APP" "$DEST_APP"

# Remove Mac App Store receipt and sandboxed app extensions so local ad-hoc signing succeeds cleanly.
rm -rf "$DEST_APP/Contents/_MASReceipt" "$DEST_APP/Contents/PlugIns"

# Give the modded bundle its own isolated bundle identifier & display name
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.watusi.WhatsAppMac" "$DEST_APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleName WhatsApp Watusi" "$DEST_APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName WhatsApp Watusi" "$DEST_APP/Contents/Info.plist" 2>/dev/null \
    || /usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string WhatsApp Watusi" "$DEST_APP/Contents/Info.plist"

echo "[*] Embedding libwatusimac.dylib into Frameworks..."
cp -f "$DYLIB_SRC" "$DEST_APP/Contents/Frameworks/libwatusimac.dylib"

echo "[*] Injecting LC_LOAD_DYLIB into SharedModules.framework (arm64 slice)..."
python3 "$PATCH_SCRIPT" \
    "$DEST_APP/Contents/Frameworks/SharedModules.framework/Versions/A/SharedModules" \
    "@executable_path/../Frameworks/libwatusimac.dylib"

echo "[*] Signing embedded frameworks and app bundle..."
codesign --force --sign - "$DEST_APP/Contents/Frameworks/libwatusimac.dylib"
codesign --force --sign - "$DEST_APP/Contents/Frameworks/SharedModules.framework"
codesign --force --sign - "$DEST_APP/Contents/Frameworks/PsiphonTunnel.framework"
codesign --force --sign - "$DEST_APP/Contents/Frameworks/WAAppKitBridge.framework"
codesign --force --sign - --entitlements "$ENTITLEMENTS" "$DEST_APP"

echo "[*] Verifying bundle signature..."
codesign --verify --deep --strict "$DEST_APP"

echo "[+] Built and verified: $DEST_APP"
echo "    Launch with: open \"$DEST_APP\""
echo "    Isolated data root: ~/Library/Application Support/WhatsAppWatusi/"
