#!/bin/bash

# Sparkle 2 Ed25519 Key Generation Script
# Generates signing keys for auto-updates and outputs SUPublicEDKey for Info.plist

set -euo pipefail

# Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
TOOLS_DIR="$PROJECT_ROOT/tools"
KEYS_DIR="$PROJECT_ROOT/keys"
SPARKLE_VERSION="2.5.2"
SPARKLE_RELEASE_URL="https://github.com/sparkle-project/Sparkle/releases/download/$SPARKLE_VERSION/Sparkle-$SPARKLE_VERSION.tar.xz"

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

# Check if tools exist, download if missing
ensure_sparkle_tools() {
    local generate_keys="$TOOLS_DIR/generate_keys"
    local sign_update="$TOOLS_DIR/sign_update"
    
    if [[ -f "$generate_keys" && -f "$sign_update" ]]; then
        log_info "Sparkle tools already exist"
        return 0
    fi
    
    log_info "Sparkle tools missing, downloading from GitHub..."
    
    # Create tools directory
    mkdir -p "$TOOLS_DIR"
    
    # Download and extract Sparkle
    local temp_dir=$(mktemp -d)
    local sparkle_archive="$temp_dir/sparkle.tar.xz"
    
    log_info "Downloading Sparkle $SPARKLE_VERSION..."
    if ! curl -L -o "$sparkle_archive" "$SPARKLE_RELEASE_URL"; then
        log_error "Failed to download Sparkle from $SPARKLE_RELEASE_URL"
        rm -rf "$temp_dir"
        exit 1
    fi
    
    log_info "Extracting Sparkle tools..."
    cd "$temp_dir"
    if ! tar -xf "$sparkle_archive"; then
        log_error "Failed to extract Sparkle archive"
        rm -rf "$temp_dir"
        exit 1
    fi
    
    # Look for tools in the extracted content
    local generate_keys_src=$(find . -name "generate_keys" -type f | head -1)
    local sign_update_src=$(find . -name "sign_update" -type f | head -1)
    
    if [[ -n "$generate_keys_src" && -f "$generate_keys_src" ]]; then
        cp "$generate_keys_src" "$generate_keys"
        chmod +x "$generate_keys"
        log_success "Copied generate_keys"
    else
        log_error "generate_keys not found in Sparkle archive"
        log_info "Archive contents:"
        find . -name "*generate*" -o -name "*sign*" | head -10
        rm -rf "$temp_dir"
        exit 1
    fi
    
    if [[ -n "$sign_update_src" && -f "$sign_update_src" ]]; then
        cp "$sign_update_src" "$sign_update"
        chmod +x "$sign_update"
        log_success "Copied sign_update"
    else
        log_error "sign_update not found in Sparkle archive"
        log_info "Archive contents:"
        find . -name "*generate*" -o -name "*sign*" | head -10
        rm -rf "$temp_dir"
        exit 1
    fi
    
    # Cleanup
    rm -rf "$temp_dir"
    log_success "Sparkle tools installed successfully"
}

# Generate Ed25519 keys
generate_keys() {
    local private_key="$KEYS_DIR/ed25519_private.pem"
    local public_key_info_file="$KEYS_DIR/public_key_info.txt"
    
    # Check if keys already exist in keychain
    if "$TOOLS_DIR/generate_keys" -p > /dev/null 2>&1; then
        log_warning "Keys already exist in macOS Keychain"
        echo
        read -p "Do you want to regenerate them? This will invalidate existing signatures. [y/N]: " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            log_info "Keeping existing keys"
            return 0
        fi
        
        # Remove existing keychain entry
        log_info "Removing existing keychain entry..."
        security delete-generic-password -s "Private key for signing Sparkle updates" -a "ed25519" 2>/dev/null || true
    fi
    
    # Create keys directory
    mkdir -p "$KEYS_DIR"
    
    log_info "Generating Ed25519 key pair in macOS Keychain..."
    
    # Generate keys using Sparkle's tool (stores in keychain)
    local key_output
    if ! key_output=$("$TOOLS_DIR/generate_keys" 2>&1); then
        log_error "Failed to generate keys"
        log_error "Output: $key_output"
        exit 1
    fi
    
    # Save the public key info
    echo "$key_output" > "$public_key_info_file"
    
    log_info "Exporting private key to file for signing script..."
    
    # Remove existing private key file if it exists
    if [[ -f "$private_key" ]]; then
        rm "$private_key"
    fi
    
    # Export private key from keychain to file
    if ! "$TOOLS_DIR/generate_keys" -x "$private_key"; then
        log_error "Failed to export private key"
        exit 1
    fi
    
    # Set secure permissions on private key
    chmod 600 "$private_key"
    chmod 644 "$public_key_info_file"
    
    log_success "Keys generated successfully:"
    log_success "  Private key: $private_key (keep secure!)"
    log_success "  Public key info: $public_key_info_file"
    log_success "  Keys also stored in macOS Keychain"
}

# Extract and display SUPublicEDKey
display_public_key() {
    local public_key_info_file="$KEYS_DIR/public_key_info.txt"
    
    # Try to get public key from keychain first
    local key_output
    if key_output=$("$TOOLS_DIR/generate_keys" -p 2>/dev/null); then
        log_info "Extracting SUPublicEDKey from keychain..."
    elif [[ -f "$public_key_info_file" ]]; then
        log_info "Extracting SUPublicEDKey from saved info..."
        key_output=$(cat "$public_key_info_file")
    else
        log_error "No public key information found"
        log_error "Please run the key generation first"
        exit 1
    fi
    
    # Extract the SUPublicEDKey from the output
    local public_key_base64
    if [[ "$key_output" =~ ^[A-Za-z0-9+/]+=*$ ]]; then
        # Direct base64 output from -p flag
        public_key_base64="$key_output"
    else
        # Full output with XML, extract the key
        public_key_base64=$(echo "$key_output" | grep -A1 "SUPublicEDKey" | tail -1 | sed 's/^[[:space:]]*//' | sed 's/<string>//' | sed 's/<\/string>//')
    fi
    
    if [[ -z "$public_key_base64" ]]; then
        log_error "Could not extract SUPublicEDKey from output"
        log_error "Output was:"
        echo "$key_output"
        exit 1
    fi
    
    echo
    echo "=============================================="
    echo "SUPublicEDKey for Info.plist:"
    echo "=============================================="
    echo "$public_key_base64"
    echo "=============================================="
    echo
    
    log_info "Copy the key above and replace 'TO_BE_FILLED' in Info.plist"
    log_warning "Keep the private key secure and never commit it to version control!"
}

# Main execution
main() {
    log_info "Starting Sparkle Ed25519 key generation..."
    
    # Ensure we're in the right directory
    if [[ ! -f "$PROJECT_ROOT/QuickFolder.xcodeproj/project.pbxproj" ]]; then
        log_error "Not in QuickFolder project root. Please run from project directory."
        exit 1
    fi
    
    # Step 1: Ensure Sparkle tools are available
    ensure_sparkle_tools
    
    # Step 2: Generate keys
    generate_keys
    
    # Step 3: Display public key for Info.plist
    display_public_key
    
    log_success "Key generation complete!"
    echo
    log_info "Next steps:"
    log_info "1. Copy the SUPublicEDKey above into your Info.plist"
    log_info "2. Use scripts/sign_release.sh to sign your releases"
    log_info "3. Keep the private key secure and backed up"
}

# Run main function
main "$@"