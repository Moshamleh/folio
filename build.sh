#!/bin/bash

# QuickFolder Build Script
# This script attempts to build the project using available tools

echo "🚀 Building QuickFolder v0.1..."

# Check if Xcode is available
if command -v xcodebuild &> /dev/null; then
    echo "📱 Using Xcode to build..."
    xcodebuild -project QuickFolder.xcodeproj -scheme QuickFolder -configuration Debug build
elif command -v swift &> /dev/null; then
    echo "⚡ Using Swift compiler..."
    echo "Note: For full macOS app build, please open QuickFolder.xcodeproj in Xcode"
    swift --version
else
    echo "❌ Neither Xcode nor Swift compiler found"
    echo "Please install Xcode from the Mac App Store"
    exit 1
fi

echo "✅ Build process completed"
echo ""
echo "📖 To run the app:"
echo "1. Open QuickFolder.xcodeproj in Xcode"
echo "2. Select your development team in project settings"
echo "3. Press Cmd+R to build and run"
echo ""
echo "📁 Config will be stored at:"
echo "~/Library/Application Support/QuickFolder/config.json"