#!/bin/bash
# Run this on your Apple Silicon MacBook to dump the exact live Objective-C classes
# and selectors from /Applications/WhatsApp.app so any renamed selectors can be updated.

set -e

APP_BIN="/Applications/WhatsApp.app/Contents/MacOS/WhatsApp"
OUT_DIR="./symbol_dump"
mkdir -p "$OUT_DIR"

if [ ! -f "$APP_BIN" ]; then
    echo "[-] WhatsApp binary not found at $APP_BIN"
    exit 1
fi

echo "[*] Inspecting Mach-O architecture and linked frameworks..."
file "$APP_BIN" | tee "$OUT_DIR/file_info.txt"
otool -L "$APP_BIN" > "$OUT_DIR/linked_libs.txt"
otool -l "$APP_BIN" | grep -A 3 "LC_BUILD_VERSION" > "$OUT_DIR/build_version.txt" || true

echo "[*] Scanning WhatsApp binary + Frameworks for Objective-C class & selector strings..."
TARGETS=("$APP_BIN")
if [ -d "/Applications/WhatsApp.app/Contents/Frameworks" ]; then
    while IFS= read -r fw; do
        TARGETS+=("$fw")
    done < <(find /Applications/WhatsApp.app/Contents/Frameworks -type f -perm +111 2>/dev/null)
fi

for bin in "${TARGETS[@]}"; do
    name=$(basename "$bin")
    strings "$bin" | grep -E "^(WA|XMPP)[A-Za-z0-9_]+$" | sort -u > "$OUT_DIR/classes_${name}.txt" || true
    strings "$bin" | grep -iE "(readReceipt|chatState|presence|revoke|viewOnce|statusItem|startVoiceCall|startVideoCall|maxMedia)" | sort -u > "$OUT_DIR/selectors_${name}.txt" || true
done

echo "[+] Symbol discovery complete. Results saved in $OUT_DIR/"
echo "    Check $OUT_DIR/selectors_*.txt and $OUT_DIR/classes_*.txt to verify hook targets."
