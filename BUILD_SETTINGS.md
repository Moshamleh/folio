# Build Settings

## Xcode Target Settings

### QuickFolder (Main App)
- **Bundle Identifier**: `com.yourcompany.QuickFolder`
- **Team**: `[DEVELOPMENT_TEAM_PLACEHOLDER]`
- **Code Signing Style**: Automatic
- **Code Signing Identity**: Apple Development / Developer ID Application
- **Hardened Runtime**: Enabled
- **App Sandbox**: Enabled
- **macOS Deployment Target**: 13.0
- **Architectures**: arm64, x86_64 (Universal)
- **Swift Language Version**: 5.9
- **Marketing Version**: 0.1.0
- **Current Project Version**: 1

### Build Configurations
- **Debug**: Development certificates, debug symbols, no optimization
- **Release**: Distribution certificates, optimized, stripped symbols

## SPM Dependencies

### Sparkle 2
```swift
.package(url: "https://github.com/sparkle-project/Sparkle", from: "2.5.2")
```
- **Purpose**: Automatic updates with EdDSA signing
- **Integration**: UpdateManager service wrapper
- **Security**: Cryptographic signature verification

## Build Phases

### Sources
- Compile Sources (33 Swift files)
- Copy Bundle Resources (Assets.xcassets, Info.plist)

### Run Script Phases
None currently configured.

### Frameworks
- SwiftUI.framework
- AppKit.framework
- Foundation.framework
- Sparkle.framework (SPM)

## Info.plist (Complete)

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>$(DEVELOPMENT_LANGUAGE)</string>
    <key>CFBundleExecutable</key>
    <string>$(EXECUTABLE_NAME)</string>
    <key>CFBundleIconFile</key>
    <string></string>
    <key>CFBundleIdentifier</key>
    <string>$(PRODUCT_BUNDLE_IDENTIFIER)</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$(PRODUCT_NAME)</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$(MARKETING_VERSION)</string>
    <key>CFBundleVersion</key>
    <string>$(CURRENT_PROJECT_VERSION)</string>
    <key>LSMinimumSystemVersion</key>
    <string>$(MACOSX_DEPLOYMENT_TARGET)</string>
    <key>LSUIElement</key>
    <false/>
    <key>NSHumanReadableCopyright</key>
    <string></string>
    <key>NSSupportsAutomaticTermination</key>
    <true/>
    <key>NSSupportsSuddenTermination</key>
    <true/>
    <key>SUFeedURL</key>
    <string>https://your-domain.com/quickfolder/appcast.xml</string>
    <key>SUPublicEDKey</key>
    <string>PLACEHOLDER_PUBLIC_KEY</string>
    <key>SUEnableAutomaticChecks</key>
    <true/>
    <key>SUAutomaticallyUpdate</key>
    <true/>
    <key>SUAllowsAutomaticUpdates</key>
    <true/>
    <key>SUScheduledCheckInterval</key>
    <integer>86400</integer>
</dict>
</plist>
```

## QuickFolder.entitlements (Complete)

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key>
    <true/>
    <key>com.apple.security.files.user-selected.read-write</key>
    <true/>
    <key>com.apple.security.cs.allow-jit</key>
    <false/>
    <key>com.apple.security.cs.allow-unsigned-executable-memory</key>
    <false/>
    <key>com.apple.security.cs.allow-dyld-environment-variables</key>
    <false/>
    <key>com.apple.security.cs.disable-library-validation</key>
    <false/>
    <key>com.apple.security.network.client</key>
    <true/>
</dict>
</plist>
```

## Build Configuration Files

No .xcconfig files currently used. All settings configured in Xcode project.

## Compiler Settings

### Swift Compiler - Language
- **Swift Language Version**: Swift 5
- **Compilation Mode**: Whole Module Optimization (Release)

### Swift Compiler - Code Generation
- **Optimization Level**: Optimize for Speed (Release)
- **Debug Information Format**: DWARF with dSYM File (Release)

### Apple Clang - Code Generation
- **Enable Hardened Runtime**: YES
- **Other Code Signing Flags**: `--timestamp --options=runtime`

### Linking
- **Dead Code Stripping**: YES (Release)
- **Strip Debug Symbols During Copy**: YES (Release)
- **Strip Style**: All Symbols (Release)

## Asset Catalog Settings

### App Icon
- **Source**: Assets.xcassets/AppIcon.appiconset
- **Sizes**: 16x16, 32x32, 128x128, 256x256, 512x512, 1024x1024
- **Format**: PNG with transparency

### Accent Color
- **Source**: Assets.xcassets/AccentColor.colorset
- **Variants**: Light, Dark appearance variants
- **Color Space**: sRGB

## Test Targets

### QuickFolderTests
- **Type**: Unit Test Bundle
- **Host Application**: QuickFolder
- **Test Plan**: TestPlan.xctestplan

### QuickFolderUITests
- **Type**: UI Test Bundle
- **Target Application**: QuickFolder
- **Launch Arguments**: None

## Build Scripts

### build.sh
```bash
#!/bin/bash
set -e

echo "Building QuickFolder..."

# Clean build directory
rm -rf build/

# Archive
xcodebuild archive \
    -project QuickFolder.xcodeproj \
    -scheme QuickFolder \
    -configuration Release \
    -archivePath build/QuickFolder.xcarchive

# Export
xcodebuild -exportArchive \
    -archivePath build/QuickFolder.xcarchive \
    -exportPath build/ \
    -exportOptionsPlist scripts/ExportOptions.plist

echo "Build complete: build/QuickFolder.app"
```

### ExportOptions.plist
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>developer-id</string>
    <key>teamID</key>
    <string>[TEAM_ID_PLACEHOLDER]</string>
    <key>signingStyle</key>
    <string>automatic</string>
    <key>stripSwiftSymbols</key>
    <true/>
    <key>thinning</key>
    <string>&lt;none&gt;</string>
</dict>
</plist>
```

## Deployment Settings

### macOS Deployment Target
- **Minimum**: macOS 13.0 (Ventura)
- **Reason**: SwiftUI features, modern security APIs

### Architecture Support
- **arm64**: Apple Silicon Macs
- **x86_64**: Intel Macs
- **Universal Binary**: Single app supports both

### Distribution Methods
1. **Direct Distribution**: Developer ID signed, notarized
2. **App Store**: App Store signed (future consideration)

## Code Signing Configuration

### Development
- **Certificate**: Apple Development
- **Provisioning**: Automatic
- **Team**: Development team from Apple Developer account

### Distribution
- **Certificate**: Developer ID Application
- **Notarization**: Required for Gatekeeper
- **Hardened Runtime**: Enabled with minimal exceptions

## Build Optimization

### Release Optimizations
- **Swift Optimization**: `-O` (Optimize for Speed)
- **Dead Code Stripping**: Enabled
- **Symbol Stripping**: All symbols removed
- **Asset Optimization**: Automatic compression

### Debug Settings
- **Optimization**: None (`-Onone`)
- **Debug Symbols**: Full DWARF
- **Assertions**: Enabled
- **Runtime Checks**: Enabled