#!/bin/bash

# QuickFolder DMG Creation Script
# Creates a branded DMG with proper layout and styling

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}💿 QuickFolder DMG Creator${NC}"
echo "========================="

# Configuration
APP_NAME="QuickFolder"
VERSION="$1"
BUILD_DIR="build"
DIST_DIR="dist"
DMG_BACKGROUND="Assets/DMGBackground.png"
DEVELOPER_ID="Developer ID Application: YOUR NAME (TEAMID)"

# Check if version is provided
if [ -z "$VERSION" ]; then
    echo -e "${RED}❌ Error: Version number required${NC}"
    echo "Usage: $0 <version>"
    echo "Example: $0 0.1.0"
    exit 1
fi

# Check if create-dmg is installed
if ! command -v create-dmg &> /dev/null; then
    echo -e "${YELLOW}⚠️  create-dmg not found, installing via Homebrew...${NC}"
    if command -v brew &> /dev/null; then
        brew install create-dmg
    else
        echo -e "${RED}❌ Error: Homebrew not found${NC}"
        echo "Please install create-dmg manually:"
        echo "  brew install create-dmg"
        echo "  or download from: https://github.com/create-dmg/create-dmg"
        exit 1
    fi
fi

# Check if Developer ID is configured
if [[ "$DEVELOPER_ID" == *"YOUR NAME"* ]]; then
    echo -e "${YELLOW}⚠️  Warning: Developer ID not configured${NC}"
    echo "Please update DEVELOPER_ID in this script with your actual certificate"
    echo "DMG will be created but not code signed"
    SIGN_DMG=false
else
    SIGN_DMG=true
fi

# Find the built app
APP_PATH="$BUILD_DIR/Export/$APP_NAME.app"

if [ ! -d "$APP_PATH" ]; then
    echo -e "${RED}❌ Error: App not found at $APP_PATH${NC}"
    echo "Please run the build process first"
    exit 1
fi

# Create dist directory
mkdir -p "$DIST_DIR"

# DMG configuration
DMG_NAME="$APP_NAME-$VERSION"
DMG_PATH="$DIST_DIR/$DMG_NAME.dmg"
TEMP_DMG_PATH="$DIST_DIR/${DMG_NAME}_temp.dmg"

echo -e "${BLUE}💿 Creating DMG: $DMG_NAME.dmg${NC}"

# Remove existing DMG if it exists
rm -f "$DMG_PATH"
rm -f "$TEMP_DMG_PATH"

# Create DMG with create-dmg
echo -e "${BLUE}🎨 Building DMG with branded layout...${NC}"

# Check if background image exists
BACKGROUND_OPTION=""
if [ -f "$DMG_BACKGROUND" ]; then
    BACKGROUND_OPTION="--background $DMG_BACKGROUND"
    echo -e "${GREEN}✅ Using custom background: $DMG_BACKGROUND${NC}"
else
    echo -e "${YELLOW}⚠️  Custom background not found, using default${NC}"
fi

# Create the DMG
create-dmg \
    --volname "$APP_NAME" \
    --volicon "$APP_PATH/Contents/Resources/AppIcon.icns" \
    --window-pos 200 120 \
    --window-size 600 400 \
    --icon-size 256 \
    --icon "$APP_NAME.app" 150 190 \
    --hide-extension "$APP_NAME.app" \
    --app-drop-link 450 190 \
    --hdiutil-quiet \
    $BACKGROUND_OPTION \
    "$TEMP_DMG_PATH" \
    "$BUILD_DIR/Export/"

if [ $? -ne 0 ]; then
    echo -e "${RED}❌ Error: Failed to create DMG${NC}"
    exit 1
fi

echo -e "${GREEN}✅ DMG created successfully${NC}"

# Code sign the DMG if Developer ID is configured
if [ "$SIGN_DMG" = true ]; then
    echo -e "${BLUE}🔐 Code signing DMG...${NC}"
    
    codesign --force \
             --sign "$DEVELOPER_ID" \
             --timestamp \
             "$TEMP_DMG_PATH"
    
    # Verify DMG signature
    echo -e "${BLUE}🔍 Verifying DMG signature...${NC}"
    codesign --verify --verbose=2 "$TEMP_DMG_PATH"
    
    echo -e "${GREEN}✅ DMG signed successfully${NC}"
else
    echo -e "${YELLOW}⚠️  Skipping DMG code signing (Developer ID not configured)${NC}"
fi

# Move to final location
mv "$TEMP_DMG_PATH" "$DMG_PATH"

# Get DMG size
DMG_SIZE=$(stat -f%z "$DMG_PATH" 2>/dev/null || stat -c%s "$DMG_PATH" 2>/dev/null)
DMG_SIZE_MB=$((DMG_SIZE / 1024 / 1024))

echo -e "${GREEN}🎉 DMG creation complete!${NC}"
echo ""
echo -e "${BLUE}📁 DMG created:${NC}"
echo "  💿 $DMG_PATH"
echo "  📏 Size: ${DMG_SIZE_MB}MB"
echo ""
echo -e "${BLUE}💿 DMG Contents:${NC}"
echo "  📱 $APP_NAME.app (256px icon)"
echo "  🔗 Applications alias (drag target)"
echo "  🎨 Custom background (if available)"
echo ""

if [ "$SIGN_DMG" = true ]; then
    echo -e "${GREEN}🔐 DMG is code signed and ready for distribution${NC}"
else
    echo -e "${YELLOW}⚠️  DMG is not code signed - configure Developer ID for production${NC}"
fi

echo ""
echo -e "${YELLOW}📝 Next steps:${NC}"
echo "1. Test DMG on a clean machine"
echo "2. Run notarization if needed: ./scripts/notarize_and_staple.sh $VERSION"
echo "3. Distribute via your preferred method"