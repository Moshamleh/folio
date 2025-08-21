#!/bin/bash

# QuickFolder Release Script
# One-click release: builds, signs, notarizes, and packages everything

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m' # No Color

echo -e "${BOLD}${BLUE}🚀 QuickFolder Release Pipeline${NC}"
echo "==============================="

# Configuration
APP_NAME="QuickFolder"
VERSION="$1"
SKIP_NOTARIZATION="$2"

# Check if version is provided
if [ -z "$VERSION" ]; then
    echo -e "${RED}❌ Error: Version number required${NC}"
    echo ""
    echo -e "${BOLD}Usage:${NC}"
    echo "  $0 <version> [skip-notarization]"
    echo ""
    echo -e "${BOLD}Examples:${NC}"
    echo "  $0 0.1.0                    # Full release with notarization"
    echo "  $0 0.1.0 skip-notarization  # Skip notarization for testing"
    echo ""
    exit 1
fi

# Validate version format
if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo -e "${RED}❌ Error: Invalid version format${NC}"
    echo "Version must be in format X.Y.Z (e.g., 0.1.0)"
    exit 1
fi

echo -e "${BLUE}📋 Release Configuration:${NC}"
echo "  📱 App: $APP_NAME"
echo "  🏷️  Version: $VERSION"
echo "  🍎 Notarization: $([ "$SKIP_NOTARIZATION" = "skip-notarization" ] && echo "SKIPPED" || echo "ENABLED")"
echo ""

# Check prerequisites
echo -e "${BLUE}🔍 Checking prerequisites...${NC}"

# Check if Xcode is available
if ! command -v xcodebuild &> /dev/null; then
    echo -e "${RED}❌ Error: Xcode not found${NC}"
    echo "Please install Xcode and Command Line Tools"
    exit 1
fi

# Check if create-dmg is available
if ! command -v create-dmg &> /dev/null; then
    echo -e "${YELLOW}⚠️  create-dmg not found, will attempt to install...${NC}"
fi

# Check if jq is available (for notarization)
if [ "$SKIP_NOTARIZATION" != "skip-notarization" ] && ! command -v jq &> /dev/null; then
    echo -e "${YELLOW}⚠️  jq not found, installing for notarization...${NC}"
    if command -v brew &> /dev/null; then
        brew install jq
    else
        echo -e "${RED}❌ Error: jq required for notarization${NC}"
        echo "Please install jq: brew install jq"
        exit 1
    fi
fi

echo -e "${GREEN}✅ Prerequisites check passed${NC}"
echo ""

# Clean previous builds
echo -e "${BLUE}🧹 Cleaning previous builds...${NC}"
rm -rf build/*
rm -rf dist/*
mkdir -p build
mkdir -p dist

echo -e "${GREEN}✅ Build directories cleaned${NC}"

# Step 1: Build Sparkle ZIP
echo ""
echo -e "${BOLD}${BLUE}📦 Step 1: Building Sparkle ZIP${NC}"
echo "================================"

./scripts/build_zip.sh "$VERSION"

if [ $? -ne 0 ]; then
    echo -e "${RED}❌ Error: Sparkle ZIP build failed${NC}"
    exit 1
fi

echo -e "${GREEN}✅ Sparkle ZIP build completed${NC}"

# Step 2: Create DMG
echo ""
echo -e "${BOLD}${BLUE}💿 Step 2: Creating DMG${NC}"
echo "======================="

./scripts/make_dmg.sh "$VERSION"

if [ $? -ne 0 ]; then
    echo -e "${RED}❌ Error: DMG creation failed${NC}"
    exit 1
fi

echo -e "${GREEN}✅ DMG creation completed${NC}"

# Step 3: Notarization and Stapling (optional)
if [ "$SKIP_NOTARIZATION" != "skip-notarization" ]; then
    echo ""
    echo -e "${BOLD}${BLUE}🍎 Step 3: Notarization & Stapling${NC}"
    echo "=================================="
    
    ./scripts/notarize_and_staple.sh "$VERSION"
    
    if [ $? -ne 0 ]; then
        echo -e "${RED}❌ Error: Notarization failed${NC}"
        exit 1
    fi
    
    echo -e "${GREEN}✅ Notarization and stapling completed${NC}"
else
    echo ""
    echo -e "${YELLOW}⚠️  Step 3: Notarization SKIPPED${NC}"
    echo "Files are signed but not notarized"
fi

# Generate release summary
echo ""
echo -e "${BOLD}${GREEN}🎉 Release Complete!${NC}"
echo "==================="

# Get file sizes
ZIP_PATH="dist/$APP_NAME-$VERSION.zip"
DMG_PATH="dist/$APP_NAME-$VERSION.dmg"

ZIP_SIZE=$(stat -f%z "$ZIP_PATH" 2>/dev/null || stat -c%s "$ZIP_PATH" 2>/dev/null)
DMG_SIZE=$(stat -f%z "$DMG_PATH" 2>/dev/null || stat -c%s "$DMG_PATH" 2>/dev/null)

ZIP_SIZE_MB=$((ZIP_SIZE / 1024 / 1024))
DMG_SIZE_MB=$((DMG_SIZE / 1024 / 1024))

echo ""
echo -e "${BLUE}📁 Release Files:${NC}"
echo "  📦 $ZIP_PATH (${ZIP_SIZE_MB}MB) - Sparkle updates"
echo "  💿 $DMG_PATH (${DMG_SIZE_MB}MB) - User distribution"

if [ -f "dist/appcast_entry_$VERSION.xml" ]; then
    echo "  📄 dist/appcast_entry_$VERSION.xml - Appcast entry"
fi

echo ""
echo -e "${BLUE}🔐 Security Status:${NC}"
echo "  • Code signed with Developer ID"
echo "  • Hardened runtime enabled"
if [ "$SKIP_NOTARIZATION" != "skip-notarization" ]; then
    echo "  • Notarized by Apple"
    echo "  • Notarization tickets stapled"
    echo "  • Gatekeeper approved"
else
    echo "  • ⚠️  Not notarized (testing build)"
fi

echo ""
echo -e "${BLUE}📋 Distribution Checklist:${NC}"
if [ "$SKIP_NOTARIZATION" != "skip-notarization" ]; then
    echo "  ✅ Ready for public distribution"
    echo "  ✅ No Gatekeeper warnings"
    echo "  ✅ Sparkle updates will work"
else
    echo "  ⚠️  Testing build only"
    echo "  ⚠️  Will show Gatekeeper warnings"
    echo "  ⚠️  Not suitable for public distribution"
fi

echo ""
echo -e "${YELLOW}📝 Next Steps:${NC}"
echo "1. Test the DMG on a clean machine"
echo "2. Upload ZIP to your update server"
echo "3. Update appcast.xml with the generated entry"
echo "4. Distribute DMG to users"

if [ "$SKIP_NOTARIZATION" != "skip-notarization" ]; then
    echo "5. Monitor update adoption rates"
else
    echo "5. Run full release with notarization for production"
fi

echo ""
echo -e "${BOLD}${GREEN}🚀 $APP_NAME v$VERSION is ready to ship!${NC}"

# Show final file listing
echo ""
echo -e "${BLUE}📂 Final dist/ contents:${NC}"
ls -la dist/