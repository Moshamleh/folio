#!/bin/bash

# QuickFolder Sparkle ZIP Build Script
# Builds signed ZIP archive for Sparkle updates

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}📦 QuickFolder Sparkle ZIP Builder${NC}"
echo "=================================="

# Configuration
APP_NAME="QuickFolder"
VERSION="$1"
BUILD_DIR="build"
DIST_DIR="dist"
DEVELOPER_ID="Developer ID Application: YOUR NAME (TEAMID)"
PRIVATE_KEY_PATH="$HOME/.quickfolder_private_key"

# Fallback to repo key if home key is missing (for local CI/testing)
if [ ! -f "$PRIVATE_KEY_PATH" ] && [ -f "keys/ed25519_private.pem" ]; then
    echo -e "${YELLOW}⚠️  Using local repo private key at keys/ed25519_private.pem (testing only)${NC}"
    PRIVATE_KEY_PATH="keys/ed25519_private.pem"
fi

# Check if version is provided
if [ -z "$VERSION" ]; then
    echo -e "${RED}❌ Error: Version number required${NC}"
    echo "Usage: $0 <version>"
    echo "Example: $0 0.1.1"
    exit 1
fi

# Check if Developer ID is configured
if [[ "$DEVELOPER_ID" == *"YOUR NAME"* ]]; then
    echo -e "${YELLOW}⚠️  Warning: Developer ID not configured${NC}"
    echo "Please update DEVELOPER_ID in this script with your actual certificate"
    echo "Find it with: security find-identity -v -p codesigning"
fi

# Check if private key exists for signing
if [ ! -f "$PRIVATE_KEY_PATH" ]; then
    echo -e "${RED}❌ Error: Sparkle private key not found at $PRIVATE_KEY_PATH${NC}"
    echo "Please run ./scripts/generate_keys.sh first"
    exit 1
fi

# Check if sign_update tool is available
if ! command -v sign_update &> /dev/null; then
    echo -e "${RED}❌ Error: Sparkle's sign_update tool not found${NC}"
    echo "Please install Sparkle 2 and ensure sign_update is in your PATH"
    exit 1
fi

# Create directories
mkdir -p "$BUILD_DIR"
mkdir -p "$DIST_DIR"

echo -e "${BLUE}🔨 Building $APP_NAME v$VERSION for Sparkle...${NC}"

# Clean previous builds
rm -rf "$BUILD_DIR"/*

# Build the app in Release configuration
echo -e "${BLUE}📱 Building app...${NC}"
xcodebuild -project "$APP_NAME.xcodeproj" \
           -scheme "$APP_NAME" \
           -configuration Release \
           -derivedDataPath "$BUILD_DIR" \
           -archivePath "$BUILD_DIR/$APP_NAME.xcarchive" \
           archive

# Export the app
echo -e "${BLUE}📤 Exporting app...${NC}"
xcodebuild -exportArchive \
           -archivePath "$BUILD_DIR/$APP_NAME.xcarchive" \
           -exportPath "$BUILD_DIR/Export" \
           -exportOptionsPlist scripts/ExportOptions.plist

# Find the exported app
APP_PATH="$BUILD_DIR/Export/$APP_NAME.app"

if [ ! -d "$APP_PATH" ]; then
    echo -e "${RED}❌ Error: Exported app not found at $APP_PATH${NC}"
    exit 1
fi

echo -e "${GREEN}✅ App exported successfully${NC}"

# Code sign the app with hardened runtime
echo -e "${BLUE}🔐 Code signing with hardened runtime...${NC}"
codesign --force \
         --options runtime \
         --entitlements "$APP_NAME/$APP_NAME.entitlements" \
         --sign "$DEVELOPER_ID" \
         --timestamp \
         --deep \
         "$APP_PATH"

# Verify code signature
echo -e "${BLUE}🔍 Verifying code signature...${NC}"
codesign --verify --verbose=2 "$APP_PATH"
spctl --assess --verbose=2 --type execute "$APP_PATH"

echo -e "${GREEN}✅ Code signature verified${NC}"

# Create ZIP archive for Sparkle
ZIP_NAME="$APP_NAME-$VERSION.zip"
ZIP_PATH="$DIST_DIR/$ZIP_NAME"

echo -e "${BLUE}📦 Creating Sparkle ZIP: $ZIP_NAME${NC}"

# Remove existing zip if it exists
rm -f "$ZIP_PATH"

# Create zip from the exported app (preserving symlinks and permissions)
cd "$BUILD_DIR/Export"
zip -r "../../$ZIP_PATH" "$APP_NAME.app" --symlinks
cd - > /dev/null

echo -e "${GREEN}✅ ZIP archive created: $ZIP_PATH${NC}"

# Get file size for appcast
FILE_SIZE=$(stat -f%z "$ZIP_PATH" 2>/dev/null || stat -c%s "$ZIP_PATH" 2>/dev/null)
echo -e "${BLUE}📏 Archive size: $FILE_SIZE bytes${NC}"

# Sign the update for Sparkle
echo -e "${BLUE}🔐 Signing update for Sparkle...${NC}"
SIGNATURE=$(sign_update "$ZIP_PATH" "$PRIVATE_KEY_PATH")

if [ $? -eq 0 ]; then
    echo -e "${GREEN}✅ Update signed successfully${NC}"
    echo -e "${BLUE}📝 Sparkle signature: $SIGNATURE${NC}"
else
    echo -e "${RED}❌ Error: Failed to sign update${NC}"
    exit 1
fi

# Create appcast entry
echo -e "${BLUE}📄 Generating appcast entry...${NC}"

cat << EOF > "$DIST_DIR/appcast_entry_$VERSION.xml"
<!-- Add this to your appcast.xml -->
<item>
    <title>$APP_NAME $VERSION</title>
    <description><![CDATA[
        <h3>$APP_NAME v$VERSION</h3>
        <p>Update description goes here...</p>
        <ul>
            <li>Bug fixes and improvements</li>
            <li>Enhanced performance</li>
            <li>Updated dependencies</li>
        </ul>
    ]]></description>
    <pubDate>$(date -R)</pubDate>
    <sparkle:version>$(date +%s)</sparkle:version>
    <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
    <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
    <enclosure 
        url="https://your-domain.com/quickfolder/releases/$ZIP_NAME"
        length="$FILE_SIZE"
        type="application/octet-stream"
        sparkle:edSignature="$SIGNATURE" />
</item>
EOF

echo -e "${GREEN}🎉 Sparkle ZIP build complete!${NC}"
echo ""
echo -e "${BLUE}📁 Files created:${NC}"
echo "  📦 $ZIP_PATH"
echo "  📄 $DIST_DIR/appcast_entry_$VERSION.xml"
echo ""
echo -e "${YELLOW}📝 Next steps:${NC}"
echo "1. Upload $ZIP_NAME to your server"
echo "2. Update appcast.xml with the generated entry"
echo "3. Deploy the updated appcast to your server"
echo ""
echo -e "${BLUE}🔐 Sparkle signature:${NC}"
echo "$SIGNATURE"