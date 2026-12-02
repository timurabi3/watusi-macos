#!/bin/bash
set -euo pipefail

# Packages a standalone "WhatsApp Watusi.app" into a styled drag-to-Applications
# macOS disk image (WhatsApp-Watusi-3-macOS-arm64.dmg), copies libwatusimac-arm64.dylib,
# and emits SHA256SUMS.txt.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
APP_PATH="$HOME/Applications/WhatsApp Watusi.app"
OUT_DIR="/tmp/watusi-release-dist"
VOL_NAME="WhatsApp Watusi 3"
DMG_NAME="WhatsApp-Watusi-3-macOS-arm64.dmg"
DYLIB_OUT_NAME="libwatusimac-arm64.dylib"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --app-path)
            APP_PATH="$2"
            shift 2
            ;;
        --out-dir)
            OUT_DIR="$2"
            shift 2
            ;;
        *)
            echo "Unknown argument: $1" >&2
            exit 1
            ;;
    esac
done

if [ ! -d "$APP_PATH" ]; then
    echo "[-] App bundle not found at $APP_PATH" >&2
    exit 1
fi

BG_IMG="$ROOT_DIR/docs/assets/dmg-background.png"
if [ ! -f "$BG_IMG" ]; then
    echo "[-] DMG background missing at $BG_IMG" >&2
    exit 1
fi

STAGE_DIR="$(mktemp -d /tmp/watusi-dmg-stage.XXXXXX)"
RW_DMG="/tmp/watusi-rw-$$.dmg"
MOUNT_POINT="/Volumes/$VOL_NAME"

cleanup() {
    if mount | grep -q "on $MOUNT_POINT "; then
        hdiutil detach "$MOUNT_POINT" -force >/dev/null 2>&1 || true
    fi
    rm -rf "$STAGE_DIR" "$RW_DMG"
}
trap cleanup EXIT

echo "[*] Staging app bundle cleanly via ditto..."
ditto "$APP_PATH" "$STAGE_DIR/WhatsApp Watusi.app"
ln -s /Applications "$STAGE_DIR/Applications"
mkdir -p "$STAGE_DIR/.background"
cp -f "$BG_IMG" "$STAGE_DIR/.background/dmg-bg.png"

echo "[*] Verifying staged app bundle is clean and strictly signed..."
if [ -d "$STAGE_DIR/WhatsApp Watusi.app/Contents/_MASReceipt" ]; then
    echo "[-] Unexpected _MASReceipt inside staged app bundle" >&2
    exit 1
fi
codesign --verify --deep --strict "$STAGE_DIR/WhatsApp Watusi.app"

if mount | grep -q "on $MOUNT_POINT "; then
    hdiutil detach "$MOUNT_POINT" -force >/dev/null 2>&1 || true
fi

# Size with headroom for APFS/HFS+ wrapper
APP_MB=$(du -sm "$STAGE_DIR" | awk '{print $1}')
DMG_MB=$((APP_MB + 120))

echo "[*] Creating temporary read-write HFS+ DMG (${DMG_MB}M)..."
hdiutil create \
    -volname "$VOL_NAME" \
    -srcfolder "$STAGE_DIR" \
    -fs HFS+ \
    -fsargs "-c c=64,a=16,e=16" \
    -format UDRW \
    -size "${DMG_MB}m" \
    -ov \
    "$RW_DMG" >/dev/null

echo "[*] Mounting read-write DMG to configure Finder layout..."
hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG" >/dev/null

if osascript <<EOF >/dev/null 2>&1; then
tell application "Finder"
    tell disk "$VOL_NAME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {120, 120, 780, 540}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 112
        set background picture of viewOptions to file ".background:dmg-bg.png"
        set position of item "WhatsApp Watusi.app" of container window to {175, 210}
        set position of item "Applications" of container window to {485, 210}
        close
        open
        update without registering applications
        delay 2
    end tell
end tell
EOF
    echo "[+] Applied Finder icon view & background styling."
else
    echo "[!] Finder scripting skipped (non-fatal in headless context)."
fi

sync
hdiutil detach "$MOUNT_POINT" -quiet || hdiutil detach "$MOUNT_POINT" -force

mkdir -p "$OUT_DIR"
FINAL_DMG="$OUT_DIR/$DMG_NAME"
rm -f "$FINAL_DMG"

echo "[*] Converting to compressed read-only DMG -> $FINAL_DMG..."
if ! hdiutil convert "$RW_DMG" -format ULMO -o "$FINAL_DMG" >/dev/null 2>&1; then
    echo "[*] ULMO unavailable, falling back to UDZO zlib-level=9..."
    hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$FINAL_DMG" >/dev/null
fi

echo "[*] Verifying final DMG integrity & mounted bundle signature..."
hdiutil verify "$FINAL_DMG" >/dev/null
hdiutil attach -readonly -nobrowse -noverify "$FINAL_DMG" >/dev/null
codesign --verify --deep --strict "$MOUNT_POINT/WhatsApp Watusi.app"
hdiutil detach "$MOUNT_POINT" -quiet || hdiutil detach "$MOUNT_POINT" -force

DYLIB_SRC="$ROOT_DIR/build/libwatusimac.dylib"
if [ -f "$DYLIB_SRC" ]; then
    cp -f "$DYLIB_SRC" "$OUT_DIR/$DYLIB_OUT_NAME"
fi

echo "[*] Computing SHA-256 checksums..."
(
    cd "$OUT_DIR"
    rm -f SHA256SUMS.txt
    if [ -f "$DYLIB_OUT_NAME" ]; then
        shasum -a 256 "$DMG_NAME" "$DYLIB_OUT_NAME" > SHA256SUMS.txt
    else
        shasum -a 256 "$DMG_NAME" > SHA256SUMS.txt
    fi
)

DMG_BYTES=$(stat -f%z "$FINAL_DMG")
DMG_HUMAN=$(du -sh "$FINAL_DMG" | awk '{print $1}')
echo "[+] Packaged release artifacts in $OUT_DIR:"
ls -lh "$OUT_DIR"
echo "--- SHA256SUMS.txt ---"
cat "$OUT_DIR/SHA256SUMS.txt"

if [ "$DMG_BYTES" -ge 2000000000 ]; then
    echo "[-] Warning: DMG exceeds GitHub Releases 2 GiB threshold ($DMG_HUMAN)" >&2
    exit 2
fi
