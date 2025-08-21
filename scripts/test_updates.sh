#!/bin/bash

# QuickFolder Update Testing Script
# Sets up local testing environment for Sparkle updates

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}🧪 QuickFolder Update Testing Setup${NC}"
echo "=================================="

# Configuration
TEST_PORT=8000
TEST_VERSION="0.1.1"
CURRENT_VERSION="0.1.0"

# Check if Python is available for local server
if ! command -v python3 &> /dev/null; then
    echo -e "${RED}❌ Error: Python 3 not found${NC}"
    echo "Python 3 is required to run the local test server"
    exit 1
fi

# Create test directory structure
echo -e "${BLUE}📁 Setting up test environment...${NC}"

mkdir -p test_server/releases
mkdir -p test_builds

# Create test appcast with higher version
echo -e "${BLUE}📄 Creating test appcast...${NC}"

cat > test_server/appcast.xml << EOF
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" xmlns:dc="http://purl.org/dc/elements/1.1/">
    <channel>
        <title>QuickFolder Updates (TEST)</title>
        <link>http://localhost:$TEST_PORT/</link>
        <description>Test updates for QuickFolder</description>
        <language>en</language>
        
        <item>
            <title>QuickFolder $TEST_VERSION (TEST)</title>
            <description><![CDATA[
                <h3>QuickFolder v$TEST_VERSION - Test Update</h3>
                <ul>
                    <li><strong>🧪 This is a test update</strong></li>
                    <li>Fixed minor UI issues</li>
                    <li>Improved performance</li>
                    <li>Enhanced stability</li>
                </ul>
                <p><em>This is a test update served from localhost for development purposes.</em></p>
            ]]></description>
            <pubDate>$(date -R)</pubDate>
            <sparkle:version>$(date +%s)</sparkle:version>
            <sparkle:shortVersionString>$TEST_VERSION</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
            <enclosure 
                url="http://localhost:$TEST_PORT/releases/QuickFolder-$TEST_VERSION.zip"
                length="5242880"
                type="application/octet-stream"
                sparkle:edSignature="TEST_SIGNATURE_PLACEHOLDER" />
        </item>
    </channel>
</rss>
EOF

echo -e "${GREEN}✅ Test appcast created${NC}"

# Instructions for manual testing
echo ""
echo -e "${YELLOW}📋 Manual Testing Instructions:${NC}"
echo ""
echo "1. ${BLUE}Build a test version:${NC}"
echo "   • Increment version in Xcode to $TEST_VERSION"
echo "   • Build in Release configuration"
echo "   • Create ZIP: QuickFolder-$TEST_VERSION.zip"
echo "   • Copy to: test_server/releases/"
echo ""
echo "2. ${BLUE}Generate test signature:${NC}"
echo "   sign_update test_server/releases/QuickFolder-$TEST_VERSION.zip ~/.quickfolder_private_key"
echo ""
echo "3. ${BLUE}Update test appcast:${NC}"
echo "   • Replace TEST_SIGNATURE_PLACEHOLDER with real signature"
echo "   • Update file size in appcast.xml"
echo ""
echo "4. ${BLUE}Start local server:${NC}"
echo "   cd test_server && python3 -m http.server $TEST_PORT"
echo ""
echo "5. ${BLUE}Update app configuration:${NC}"
echo "   • In UpdateManager.swift, temporarily change feedURLString to:"
echo "   • return \"http://localhost:$TEST_PORT/appcast.xml\""
echo ""
echo "6. ${BLUE}Test update flow:${NC}"
echo "   • Build and run the app (with current version $CURRENT_VERSION)"
echo "   • Go to QuickFolder → Check for Updates..."
echo "   • Verify update is detected and installs"
echo ""

# Offer to start the server automatically
echo -e "${BLUE}🚀 Start local test server now? (y/n)${NC}"
read -r response

if [[ "$response" =~ ^[Yy]$ ]]; then
    echo -e "${GREEN}🌐 Starting local server on port $TEST_PORT...${NC}"
    echo -e "${YELLOW}📍 Test appcast URL: http://localhost:$TEST_PORT/appcast.xml${NC}"
    echo -e "${YELLOW}📁 Place your test ZIP files in: test_server/releases/${NC}"
    echo ""
    echo -e "${BLUE}Press Ctrl+C to stop the server${NC}"
    echo ""
    
    cd test_server
    python3 -m http.server $TEST_PORT
else
    echo ""
    echo -e "${GREEN}✅ Test environment ready!${NC}"
    echo ""
    echo -e "${BLUE}To start the server later:${NC}"
    echo "  cd test_server && python3 -m http.server $TEST_PORT"
    echo ""
    echo -e "${BLUE}Test files created:${NC}"
    echo "  📄 test_server/appcast.xml"
    echo "  📁 test_server/releases/ (place ZIP files here)"
fi

echo ""
echo -e "${YELLOW}⚠️  Remember to revert UpdateManager.swift after testing!${NC}"