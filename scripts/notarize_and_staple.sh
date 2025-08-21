#!/bin/bash

# QuickFolder Notarization and Stapling Script
# Notarizes app and DMG with Apple, then staples the tickets

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}🍎 QuickFolder Notarization & Stapling${NC}"
echo "====================================="

# Configuration
APP_NAME="QuickFolder"
VERSION="$1"
BUILD_DIR="build"
DIST_DIR="dist"
NOTARY_PROFILE="AC_NOTARY"
BUNDLE_ID="com.grm.quickfolder"

# Check if version is provided
if [ -z "$VERSION" ]; then
    echo -e "${RED}❌ Error: Version number required${NC}"
    echo "Usage: $0 <version>"
    echo "Example: $0 0.1.0"
    exit 1
fi

# Check if notarytool is available (Xcode 13+)
if ! command -v xcrun &> /dev/null || ! xcrun notarytool --help &> /dev/null; then
    echo -e "${RED}❌ Error: notarytool not found${NC}"
    echo "Please install Xcode 13+ or Command Line Tools"
    exit 1
fi

# Check if notary profile exists
if ! xcrun notarytool store-credentials --list | grep -q "$NOTARY_PROFILE"; then
    echo -e "${RED}❌ Error: Notary profile '$NOTARY_PROFILE' not found${NC}"
    echo ""
    echo "Please create a notary profile first:"
    echo "  xcrun notarytool store-credentials $NOTARY_PROFILE"
    echo "    --apple-id your-apple-id@example.com"
    echo "    --team-id YOUR_TEAM_ID"
    echo "    --password your-app-specific-password"
    echo ""
    echo "Or use an existing profile name by updating NOTARY_PROFILE in this script"
    exit 1
fi

# Find files to notarize
APP_PATH="$BUILD_DIR/Export/$APP_NAME.app"
ZIP_PATH="$DIST_DIR/$APP_NAME-$VERSION.zip"
DMG_PATH="$DIST_DIR/$APP_NAME-$VERSION.dmg"

# Check if files exist
if [ ! -d "$APP_PATH" ]; then
    echo -e "${RED}❌ Error: App not found at $APP_PATH${NC}"
    echo "Please run the build process first"
    exit 1
fi

if [ ! -f "$ZIP_PATH" ]; then
    echo -e "${RED}❌ Error: ZIP not found at $ZIP_PATH${NC}"
    echo "Please run ./scripts/build_zip.sh $VERSION first"
    exit 1
fi

if [ ! -f "$DMG_PATH" ]; then
    echo -e "${RED}❌ Error: DMG not found at $DMG_PATH${NC}"
    echo "Please run ./scripts/make_dmg.sh $VERSION first"
    exit 1
fi

echo -e "${GREEN}✅ Found all files to notarize${NC}"

# Function to wait for notarization
wait_for_notarization() {
    local submission_id="$1"
    local file_type="$2"
    
    echo -e "${BLUE}⏳ Waiting for $file_type notarization (ID: $submission_id)...${NC}"
    
    while true; do
        status=$(xcrun notarytool info "$submission_id" --keychain-profile "$NOTARY_PROFILE" --output-format json | jq -r '.status')
        
        case "$status" in
            "Accepted")
                echo -e "${GREEN}✅ $file_type notarization accepted${NC}"
                return 0
                ;;
            "Rejected")
                echo -e "${RED}❌ $file_type notarization rejected${NC}"
                xcrun notarytool info "$submission_id" --keychain-profile "$NOTARY_PROFILE"
                return 1
                ;;
            "In Progress")
                echo -e "${YELLOW}⏳ $file_type notarization in progress...${NC}"
                sleep 30
                ;;
            *)
                echo -e "${YELLOW}⏳ $file_type notarization status: $status${NC}"
                sleep 30
                ;;
        esac
    done
}

# Notarize the ZIP file (for Sparkle updates)
echo -e "${BLUE}📦 Notarizing ZIP file for Sparkle updates...${NC}"

ZIP_SUBMISSION_ID=$(xcrun notarytool submit "$ZIP_PATH" \
    --keychain-profile "$NOTARY_PROFILE" \
    --output-format json | jq -r '.id')

if [ "$ZIP_SUBMISSION_ID" = "null" ] || [ -z "$ZIP_SUBMISSION_ID" ]; then
    echo -e "${RED}❌ Error: Failed to submit ZIP for notarization${NC}"
    exit 1
fi

echo -e "${BLUE}📤 ZIP submitted for notarization (ID: $ZIP_SUBMISSION_ID)${NC}"

# Notarize the DMG file
echo -e "${BLUE}💿 Notarizing DMG file...${NC}"

DMG_SUBMISSION_ID=$(xcrun notarytool submit "$DMG_PATH" \
    --keychain-profile "$NOTARY_PROFILE" \
    --output-format json | jq -r '.id')

if [ "$DMG_SUBMISSION_ID" = "null" ] || [ -z "$DMG_SUBMISSION_ID" ]; then
    echo -e "${RED}❌ Error: Failed to submit DMG for notarization${NC}"
    exit 1
fi

echo -e "${BLUE}📤 DMG submitted for notarization (ID: $DMG_SUBMISSION_ID)${NC}"

# Wait for ZIP notarization
wait_for_notarization "$ZIP_SUBMISSION_ID" "ZIP"

# Wait for DMG notarization
wait_for_notarization "$DMG_SUBMISSION_ID" "DMG"

# Staple the app
echo -e "${BLUE}📎 Stapling notarization ticket to app...${NC}"
xcrun stapler staple "$APP_PATH"

if [ $? -eq 0 ]; then
    echo -e "${GREEN}✅ App stapled successfully${NC}"
else
    echo -e "${RED}❌ Error: Failed to staple app${NC}"
    exit 1
fi

# Verify app stapling
echo -e "${BLUE}🔍 Verifying app staple...${NC}"
xcrun stapler validate "$APP_PATH"

# Staple the DMG
echo -e "${BLUE}📎 Stapling notarization ticket to DMG...${NC}"
xcrun stapler staple "$DMG_PATH"

if [ $? -eq 0 ]; then
    echo -e "${GREEN}✅ DMG stapled successfully${NC}"
else
    echo -e "${RED}❌ Error: Failed to staple DMG${NC}"
    exit 1
fi

# Verify DMG stapling
echo -e "${BLUE}🔍 Verifying DMG staple...${NC}"
xcrun stapler validate "$DMG_PATH"

# Final verification with spctl
echo -e "${BLUE}🔍 Final Gatekeeper verification...${NC}"

echo -e "${BLUE}  Checking app...${NC}"
spctl --assess --verbose=2 --type execute "$APP_PATH"

echo -e "${BLUE}  Checking DMG...${NC}"
spctl --assess --verbose=2 --type open --context context:primary-signature "$DMG_PATH"

# Update ZIP with stapled app
echo -e "${BLUE}📦 Updating ZIP with stapled app...${NC}"
cd "$BUILD_DIR/Export"
zip -r "../../$ZIP_PATH" "$APP_NAME.app" --symlinks
cd - > /dev/null

echo -e "${GREEN}🎉 Notarization and stapling complete!${NC}"
echo ""
echo -e "${BLUE}📁 Notarized and stapled files:${NC}"
echo "  📱 $APP_PATH (stapled)"
echo "  📦 $ZIP_PATH (notarized, updated with stapled app)"
echo "  💿 $DMG_PATH (notarized and stapled)"
echo ""
echo -e "${GREEN}✅ All files are ready for distribution!${NC}"
echo ""
echo -e "${BLUE}🔍 Verification results:${NC}"
echo "  • App passes Gatekeeper assessment"
echo "  • DMG passes Gatekeeper assessment"
echo "  • Notarization tickets are stapled"
echo "  • ZIP contains notarized app for Sparkle updates"
echo ""
echo -e "${YELLOW}📝 Distribution notes:${NC}"
echo "  • DMG can be distributed directly to users"
echo "  • ZIP can be used for Sparkle automatic updates"
echo "  • Both will pass Gatekeeper on macOS 10.15+"
echo "  • No security warnings will appear to users"