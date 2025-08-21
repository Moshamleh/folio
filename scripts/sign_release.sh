#!/bin/bash

# Sparkle 2 Release Signing Script
# Builds, packages, and signs QuickFolder releases for auto-updates

set -euo pipefail

# Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
TOOLS_DIR="$PROJECT_ROOT/tools"
KEYS_DIR="$PROJECT_ROOT/keys"
DIST_DIR="$PROJECT_ROOT/dist"
BUILD_DIR="$PROJECT_ROOT/build"

# Build configuration
SCHEME="QuickFolder"
CONFIGURATION="Release"
ARCHIVE_PATH="$BUILD_DIR/QuickFolder.xcarchive"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Get version from Info.plist
get_version() {
    local info_plist="$PROJECT_ROOT/QuickFolder/Info.plist"
    if [[ ! -f "$info_plist" ]]; then
        log_error "Info.plist not found at $info_plist"
        exit 1
    fi
    
    # Extract version using PlistBuddy
    local version
    version=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$info_plist" 2>/dev/null || echo "")
    
    if [[ -z "$version" ]]; then
        log_error "Could not extract version from Info.plist"
        exit 1
    fi
    
    echo "$version"
}

# Check prerequisites
check_prerequisites() {
    log_info "Checking prerequisites..."
    
    # Check if we're in the right directory
    if [[ ! -f "$PROJECT_ROOT/QuickFolder.xcodeproj/project.pbxproj" ]]; then
        log_error "Not in QuickFolder project root. Please run from project directory."
        exit 1
    fi
    
    # Check for Xcode command line tools
    if ! command -v xcodebuild &> /dev/null; then
        log_error "xcodebuild not found. Please install Xcode command line tools."
        exit 1
    fi
    
    # Check for signing tools
    local sign_update="$TOOLS_DIR/sign_update"
    if [[ ! -f "$sign_update" ]]; then
        log_error "sign_update tool not found at $sign_update"
        log_error "Please run scripts/sparkle_generate_keys.sh first to download Sparkle tools"
        exit 1
    fi
    
    # Check for private key
    local private_key="$KEYS_DIR/ed25519_private.pem"
    if [[ ! -f "$private_key" ]]; then
        log_error "Private key not found at $private_key"
        log_error "Please run scripts/sparkle_generate_keys.sh first to generate keys"
        exit 1
    fi
    
    log_success "Prerequisites check passed"
}

# Clean previous builds
clean_build() {
    log_info "Cleaning previous builds..."
    
    # Remove build directory
    if [[ -d "$BUILD_DIR" ]]; then
        rm -rf "$BUILD_DIR"
    fi
    
    # Clean Xcode build
    xcodebuild clean -project "$PROJECT_ROOT/QuickFolder.xcodeproj" -scheme "$SCHEME" -configuration "$CONFIGURATION" > /dev/null 2>&1 || true
    
    log_success "Build cleaned"
}

# Build the release
build_release() {
    log_info "Building $SCHEME in $CONFIGURATION configuration..."
    
    # Create build directory
    mkdir -p "$BUILD_DIR"
    
    # Archive the project
    log_info "Creating archive..."
    if ! xcodebuild archive \
        -project "$PROJECT_ROOT/QuickFolder.xcodeproj" \
        -scheme "$SCHEME" \
        -configuration "$CONFIGURATION" \
        -archivePath "$ARCHIVE_PATH" \
        -destination "generic/platform=macOS" \
        SKIP_INSTALL=NO \
        BUILD_LIBRARY_FOR_DISTRIBUTION=YES; then
        log_error "Archive build failed"
        exit 1
    fi
    
    # Export the app
    log_info "Exporting application..."
    local export_plist="$BUILD_DIR/ExportOptions.plist"
    
    # Create export options plist
    cat > "$export_plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>developer-id</string>
    <key>destination</key>
    <string>export</string>
    <key>stripSwiftSymbols</key>
    <true/>
</dict>
</plist>
EOF
    
    if ! xcodebuild -exportArchive \
        -archivePath "$ARCHIVE_PATH" \
        -exportPath "$BUILD_DIR" \
        -exportOptionsPlist "$export_plist"; then
        log_error "Export failed"
        exit 1
    fi
    
    # Find the exported app
    local app_path
    app_path=$(find "$BUILD_DIR" -name "*.app" -type d | head -1)
    
    if [[ -z "$app_path" || ! -d "$app_path" ]]; then
        log_error "Exported app not found"
        exit 1
    fi
    
    log_success "Build completed: $app_path"
    echo "$app_path"
}

# Package the release
package_release() {
    local app_path="$1"
    local version="$2"
    
    log_info "Packaging release for version $version..."
    
    # Create dist directory
    mkdir -p "$DIST_DIR"
    
    # Create zip file
    local zip_name="QuickFolder-$version.zip"
    local zip_path="$DIST_DIR/$zip_name"
    
    # Remove existing zip if it exists
    if [[ -f "$zip_path" ]]; then
        rm "$zip_path"
    fi
    
    # Create zip from the app directory
    log_info "Creating $zip_name..."
    local app_dir=$(dirname "$app_path")
    local app_name=$(basename "$app_path")
    
    cd "$app_dir"
    if ! zip -r "$zip_path" "$app_name" -x "*.DS_Store" "*/.*"; then
        log_error "Failed to create zip file"
        exit 1
    fi
    
    log_success "Package created: $zip_path"
    echo "$zip_path"
}

# Sign the release
sign_release() {
    local zip_path="$1"
    local version="$2"
    
    log_info "Signing release with Ed25519..."
    
    local private_key="$KEYS_DIR/ed25519_private.pem"
    local sign_update="$TOOLS_DIR/sign_update"
    
    # Sign the update
    local signature
    if ! signature=$("$sign_update" "$zip_path" "$private_key" 2>/dev/null); then
        log_error "Failed to sign release"
        exit 1
    fi
    
    # Get file size
    local file_size
    file_size=$(stat -f%z "$zip_path" 2>/dev/null || stat -c%s "$zip_path" 2>/dev/null)
    
    if [[ -z "$file_size" ]]; then
        log_error "Could not determine file size"
        exit 1
    fi
    
    log_success "Release signed successfully"
    
    # Display appcast information
    echo
    echo "=============================================="
    echo "APPCAST ENTRY FOR VERSION $version"
    echo "=============================================="
    echo "<item>"
    echo "    <title>QuickFolder $version</title>"
    echo "    <pubDate>$(date -R)</pubDate>"
    echo "    <enclosure"
    echo "        url=\"https://your-domain.com/releases/$(basename "$zip_path")\""
    echo "        length=\"$file_size\""
    echo "        type=\"application/octet-stream\""
    echo "        sparkle:edSignature=\"$signature\" />"
    echo "</item>"
    echo "=============================================="
    echo
    
    log_info "File details:"
    log_info "  Path: $zip_path"
    log_info "  Size: $file_size bytes"
    log_info "  Signature: $signature"
}

# Main execution
main() {
    log_info "Starting QuickFolder release build and signing..."
    
    # Get version
    local version
    version=$(get_version)
    log_info "Building version: $version"
    
    # Check prerequisites
    check_prerequisites
    
    # Clean previous builds
    clean_build
    
    # Build the release
    local app_path
    app_path=$(build_release)
    
    # Package the release
    local zip_path
    zip_path=$(package_release "$app_path" "$version")
    
    # Sign the release
    sign_release "$zip_path" "$version"
    
    log_success "Release build and signing complete!"
    echo
    log_info "Next steps:"
    log_info "1. Upload $zip_path to your release server"
    log_info "2. Add the appcast entry above to your appcast.xml"
    log_info "3. Update your release notes and publish"
}

# Handle command line arguments
case "${1:-}" in
    --help|-h)
        echo "Usage: $0 [options]"
        echo ""
        echo "Options:"
        echo "  --help, -h    Show this help message"
        echo ""
        echo "This script builds, packages, and signs QuickFolder releases for Sparkle auto-updates."
        echo "It requires that you have already run scripts/sparkle_generate_keys.sh to set up signing keys."
        exit 0
        ;;
    *)
        main "$@"
        ;;
esac