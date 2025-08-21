#!/bin/bash

# QuickFolder Update Signing Script
# This script signs app updates with EdDSA for Sparkle 2

set -e

# Configuration
APP_NAME="QuickFolder"
VERSION="$1"
BUILD_DIR="build"
RELEASES_DIR="releases"
PRIVATE_KEY_PATH="$HOME/.quickfolder_private_key"
PUBLIC_KEY_PATH="public_key.pem"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}🔐 QuickFolder Update Signing Script${NC}"
echo "=================================="

# Check if version is provided
if [ -z "$VERSION" ]; then
    echo -e "${RED}❌ Error: Version number required${NC}"
    echo "Usage: $0 <version>"
    echo "Example: $0 0.1.1"
    exit 1
fi

# Check if Sparkle's sign_update tool is available
if ! command -v sign_update &> /dev/null; then
    echo -e "${RED}❌ Error: Sparkle's sign_update tool not found${NC}"
    echo "Please install Sparkle 2 and ensure sign_update is in your PATH"
    echo "You can find it in the Sparkle framework or install via:"
    echo "  brew install sparkle"
    exit 1
fi

# Check if private key exists
if [ ! -f "$PRIVATE_KEY_PATH" ]; then
    echo -e "${YELLOW}⚠️  Private key not found at $PRIVATE_KEY_PATH${NC}"
    echo "Generating new EdDSA key pair..."
    
    # Generate new key pair
    if command -v generate_keys &> /dev/null; then
        generate_keys
        echo "Please move the private key to $PRIVATE_KEY_PATH"
        echo "And add the public key to your app's Info.plist"
        exit 1
    else
        echo -e "${RED}❌ Error: generate_keys tool not found${NC}"
        echo "Please generate EdDSA keys manually using Sparkle's generate_keys tool"
        exit 1
    fi
fi

# Create directories
mkdir -p "$BUILD_DIR"
mkdir -p "$RELEASES_DIR"

echo -e "${BLUE}📦 Building $APP_NAME v$VERSION...${NC}"

# Build the app (assumes Xcode project)
xcodebuild -project "$APP_NAME.xcodeproj" \
           -scheme "$APP_NAME" \
           -configuration Release \
           -derivedDataPath "$BUILD_DIR" \
           build

# Find the built app
APP_PATH=$(find "$BUILD_DIR" -name "$APP_NAME.app" -type d | head -1)

if [ ! -d "$APP_PATH" ]; then
    echo -e "${RED}❌ Error: Built app not found${NC}"
    exit 1
fi

echo -e "${GREEN}✅ App built successfully: $APP_PATH${NC}"

# Create zip archive
ZIP_NAME="$APP_NAME-$VERSION.zip"
ZIP_PATH="$RELEASES_DIR/$ZIP_NAME"

echo -e "${BLUE}📦 Creating archive: $ZIP_NAME${NC}"

# Remove existing zip if it exists
rm -f "$ZIP_PATH"

# Create zip (preserving symlinks and permissions)
cd "$(dirname "$APP_PATH")"
zip -r "../$ZIP_PATH" "$(basename "$APP_PATH")" --symlinks
cd - > /dev/null

echo -e "${GREEN}✅ Archive created: $ZIP_PATH${NC}"

# Get file size
FILE_SIZE=$(stat -f%z "$ZIP_PATH" 2>/dev/null || stat -c%s "$ZIP_PATH" 2>/dev/null)
echo -e "${BLUE}📏 Archive size: $FILE_SIZE bytes${NC}"

# Sign the update
echo -e "${BLUE}🔐 Signing update...${NC}"

SIGNATURE=$(sign_update "$ZIP_PATH" "$PRIVATE_KEY_PATH")

if [ $? -eq 0 ]; then
    echo -e "${GREEN}✅ Update signed successfully${NC}"
    echo -e "${BLUE}📝 Signature: $SIGNATURE${NC}"
else
    echo -e "${RED}❌ Error: Failed to sign update${NC}"
    exit 1
fi

# Update appcast.xml template
echo -e "${BLUE}📄 Updating appcast template...${NC}"

# Create appcast entry
cat << EOF

<!-- Add this to your appcast.xml -->
<item>
    <title>$APP_NAME $VERSION</title>
    <description><![CDATA[
        <h3>$APP_NAME v$VERSION</h3>
        <p>Update description goes here...</p>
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

echo -e "${GREEN}🎉 Update signing complete!${NC}"
echo ""
echo -e "${YELLOW}Next steps:${NC}"
echo "1. Upload $ZIP_PATH to your server"
echo "2. Update your appcast.xml with the entry above"
echo "3. Update the signature in appcast.xml: $SIGNATURE"
echo "4. Deploy the updated appcast.xml to your server"
echo ""
echo -e "${BLUE}Files created:${NC}"
echo "  📦 $ZIP_PATH"
echo "  🔐 Signature: $SIGNATURE"