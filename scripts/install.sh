#!/bin/bash
set -e

# Colors
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

TARGET_APP="/Applications/WhatsApp.app"
BACKUP_APP="/Applications/WhatsApp.backup.app"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
DYLIB_SOURCE="$ROOT_DIR/build/libwatusimac.dylib"
ENTITLEMENTS="$SCRIPT_DIR/entitlements.plist"
PATCH_SCRIPT="$SCRIPT_DIR/patch_whatsapp.py"

echo -e "${BLUE}=== Watusi 3 for macOS (Apple Silicon) Installer ===${NC}"

# Handle --restore
if [ "$1" == "--restore" ]; then
    if [ -d "$BACKUP_APP" ]; then
        echo -e "${YELLOW}[*] Restoring original WhatsApp from backup...${NC}"
        rm -rf "$TARGET_APP"
        cp -R "$BACKUP_APP" "$TARGET_APP"
        echo -e "${GREEN}[+] Successfully restored pristine WhatsApp.app!${NC}"
    else
        echo -e "${RED}[-] No backup found at $BACKUP_APP${NC}"
    fi
    exit 0
fi

# 1. Verify environment
if [ ! -d "$TARGET_APP" ]; then
    echo -e "${RED}[-] Error: WhatsApp not found at $TARGET_APP${NC}"
    echo "Please ensure WhatsApp is installed in /Applications."
    exit 1
fi

# Check identity and capabilities before building, stopping or changing the installed app.
python3 "$SCRIPT_DIR/check_whatsapp_signing.py" "$TARGET_APP"

if [ ! -f "$DYLIB_SOURCE" ]; then
    echo -e "${YELLOW}[*] libwatusimac.dylib not found. Building now...${NC}"
    (cd "$ROOT_DIR" && make)
fi

# 2. Check and close running WhatsApp
if pgrep -x "WhatsApp" > /dev/null; then
    echo -e "${YELLOW}[*] Closing running WhatsApp instance...${NC}"
    killall "WhatsApp" 2>/dev/null || true
    sleep 1
fi

# 3. Create pristine backup if none exists
if [ ! -d "$BACKUP_APP" ]; then
    echo -e "${BLUE}[+] Creating pristine backup at $BACKUP_APP...${NC}"
    cp -R "$TARGET_APP" "$BACKUP_APP"
fi

# 4. Copy dylib into Frameworks
FRAMEWORKS_DIR="$TARGET_APP/Contents/Frameworks"
mkdir -p "$FRAMEWORKS_DIR"
echo -e "${BLUE}[+] Deploying libwatusimac.dylib into $FRAMEWORKS_DIR...${NC}"
cp -f "$DYLIB_SOURCE" "$FRAMEWORKS_DIR/libwatusimac.dylib"

# 5. Inject LC_LOAD_DYLIB into WhatsApp binary
BINARY="$TARGET_APP/Contents/MacOS/WhatsApp"
echo -e "${BLUE}[+] Injecting load command into $BINARY...${NC}"
python3 "$PATCH_SCRIPT" "$BINARY" "@executable_path/../Frameworks/libwatusimac.dylib"

# 6. Ad-Hoc Codesign with Developer Entitlements
echo -e "${BLUE}[+] Ad-hoc signing WhatsApp bundle with custom entitlements...${NC}"
codesign --force --deep -s - \
         --entitlements "$ENTITLEMENTS" \
         "$TARGET_APP"

echo -e "${GREEN}=====================================================${NC}"
echo -e "${GREEN}🎉 Watusi 3 for macOS successfully installed!${NC}"
echo -e "${GREEN}=====================================================${NC}"
echo -e "You can now launch WhatsApp from Launchpad or Applications."
echo -e "Access Watusi Settings inside WhatsApp via: Settings -> ⚡ Watusi 3 Settings"
echo -e "or via macOS Menu Bar: WhatsApp -> Watusi Settings (Cmd+Option+W)"
