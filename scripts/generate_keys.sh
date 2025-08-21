#!/bin/bash

# QuickFolder EdDSA Key Generation Script
# Generates EdDSA key pair for Sparkle 2 update signing

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}🔐 QuickFolder EdDSA Key Generation${NC}"
echo "=================================="

# Check if generate_keys is available
if ! command -v generate_keys &> /dev/null; then
    echo -e "${RED}❌ Error: Sparkle's generate_keys tool not found${NC}"
    echo ""
    echo "Please install Sparkle 2 first:"
    echo "  1. Add Sparkle via Swift Package Manager in Xcode"
    echo "  2. Or install via Homebrew: brew install sparkle"
    echo ""
    echo "The generate_keys tool should be available in:"
    echo "  - Sparkle.framework/Versions/B/Resources/"
    echo "  - /usr/local/bin/ (if installed via Homebrew)"
    exit 1
fi

echo -e "${BLUE}🔑 Generating EdDSA key pair...${NC}"

# Generate keys
generate_keys

echo ""
echo -e "${GREEN}✅ Keys generated successfully!${NC}"
echo ""
echo -e "${YELLOW}⚠️  IMPORTANT SECURITY INSTRUCTIONS:${NC}"
echo ""
echo -e "${RED}🔒 PRIVATE KEY SECURITY:${NC}"
echo "  • Store the private key in a secure location (NOT in your repository)"
echo "  • Recommended location: ~/.quickfolder_private_key"
echo "  • Set restrictive permissions: chmod 600 ~/.quickfolder_private_key"
echo "  • Consider using a password manager or secure vault"
echo ""
echo -e "${GREEN}🔓 PUBLIC KEY SETUP:${NC}"
echo "  • Add the public key to your app's Info.plist"
echo "  • Key name: SUPublicEDKey"
echo "  • This key can be safely committed to your repository"
echo ""
echo -e "${BLUE}📝 Next Steps:${NC}"
echo "1. Move private key to secure location:"
echo "   mv private_key ~/.quickfolder_private_key"
echo "   chmod 600 ~/.quickfolder_private_key"
echo ""
echo "2. Add public key to QuickFolder/Info.plist:"
echo "   <key>SUPublicEDKey</key>"
echo "   <string>YOUR_PUBLIC_KEY_HERE</string>"
echo ""
echo "3. Update appcast URL in UpdateManager.swift"
echo ""
echo "4. Test with: ./scripts/sign_update.sh 0.1.0"
echo ""
echo -e "${YELLOW}🔐 Remember: Never commit your private key to version control!${NC}"