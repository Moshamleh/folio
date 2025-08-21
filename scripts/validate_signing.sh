#!/bin/bash

# Sparkle 2 Signing Validation Script
# Tests the complete signing workflow without requiring a full build

set -euo pipefail

# Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
TOOLS_DIR="$PROJECT_ROOT/tools"
KEYS_DIR="$PROJECT_ROOT/keys"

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

# Test 1: Check prerequisites
test_prerequisites() {
    log_info "Testing prerequisites..."
    
    local errors=0
    
    # Check project structure
    if [[ ! -f "$PROJECT_ROOT/QuickFolder.xcodeproj/project.pbxproj" ]]; then
        log_error "QuickFolder.xcodeproj not found"
        ((errors++))
    fi
    
    # Check Info.plist
    if [[ ! -f "$PROJECT_ROOT/QuickFolder/Info.plist" ]]; then
        log_error "Info.plist not found"
        ((errors++))
    fi
    
    # Check Sparkle tools
    if [[ ! -f "$TOOLS_DIR/generate_keys" ]]; then
        log_error "generate_keys tool not found"
        ((errors++))
    fi
    
    if [[ ! -f "$TOOLS_DIR/sign_update" ]]; then
        log_error "sign_update tool not found"
        ((errors++))
    fi
    
    # Check keys
    if [[ ! -f "$KEYS_DIR/ed25519_private.pem" ]]; then
        log_error "Private key not found"
        ((errors++))
    fi
    
    if [[ $errors -eq 0 ]]; then
        log_success "Prerequisites check passed"
        return 0
    else
        log_error "Prerequisites check failed with $errors errors"
        return 1
    fi
}

# Test 2: Validate Info.plist configuration
test_info_plist() {
    log_info "Testing Info.plist configuration..."
    
    local info_plist="$PROJECT_ROOT/QuickFolder/Info.plist"
    local errors=0
    
    # Check SUPublicEDKey
    local public_key
    public_key=$(/usr/libexec/PlistBuddy -c "Print SUPublicEDKey" "$info_plist" 2>/dev/null || echo "")
    
    if [[ -z "$public_key" ]]; then
        log_error "SUPublicEDKey not found in Info.plist"
        ((errors++))
    elif [[ "$public_key" == "TO_BE_FILLED" ]]; then
        log_error "SUPublicEDKey still has placeholder value"
        ((errors++))
    else
        log_success "SUPublicEDKey configured: ${public_key:0:20}..."
    fi
    
    # Check SUEnableSystemProfiling
    local profiling
    profiling=$(/usr/libexec/PlistBuddy -c "Print SUEnableSystemProfiling" "$info_plist" 2>/dev/null || echo "")
    
    if [[ "$profiling" == "false" ]]; then
        log_success "SUEnableSystemProfiling correctly set to false"
    else
        log_error "SUEnableSystemProfiling should be false, found: $profiling"
        ((errors++))
    fi
    
    # Check SUFeedURL
    local feed_url
    feed_url=$(/usr/libexec/PlistBuddy -c "Print SUFeedURL" "$info_plist" 2>/dev/null || echo "")
    
    if [[ -n "$feed_url" ]]; then
        log_success "SUFeedURL configured: $feed_url"
    else
        log_warning "SUFeedURL not configured"
    fi
    
    if [[ $errors -eq 0 ]]; then
        log_success "Info.plist configuration valid"
        return 0
    else
        log_error "Info.plist configuration failed with $errors errors"
        return 1
    fi
}

# Test 3: Validate key pair
test_key_pair() {
    log_info "Testing key pair validation..."
    
    # Get public key from keychain
    local keychain_public_key
    if keychain_public_key=$("$TOOLS_DIR/generate_keys" -p 2>/dev/null); then
        log_success "Retrieved public key from keychain"
    else
        log_error "Failed to retrieve public key from keychain"
        return 1
    fi
    
    # Get public key from Info.plist
    local plist_public_key
    plist_public_key=$(/usr/libexec/PlistBuddy -c "Print SUPublicEDKey" "$PROJECT_ROOT/QuickFolder/Info.plist" 2>/dev/null || echo "")
    
    # Compare keys
    if [[ "$keychain_public_key" == "$plist_public_key" ]]; then
        log_success "Public keys match between keychain and Info.plist"
    else
        log_error "Public key mismatch!"
        log_error "Keychain: $keychain_public_key"
        log_error "Info.plist: $plist_public_key"
        return 1
    fi
    
    # Test private key file
    if [[ -f "$KEYS_DIR/ed25519_private.pem" ]]; then
        local key_size
        key_size=$(wc -c < "$KEYS_DIR/ed25519_private.pem")
        if [[ $key_size -gt 0 ]]; then
            log_success "Private key file exists and has content ($key_size bytes)"
        else
            log_error "Private key file is empty"
            return 1
        fi
    else
        log_error "Private key file not found"
        return 1
    fi
    
    return 0
}

# Test 4: Test signing functionality
test_signing() {
    log_info "Testing signing functionality..."
    
    # Create test file
    local test_file="$PROJECT_ROOT/test_signing.txt"
    local test_zip="$PROJECT_ROOT/test_signing.zip"
    
    echo "Test file for Sparkle signing validation" > "$test_file"
    
    # Create zip
    if ! (cd "$PROJECT_ROOT" && zip -q "$test_zip" "$(basename "$test_file")"); then
        log_error "Failed to create test zip"
        return 1
    fi
    
    # Sign the zip
    local signature_output
    if signature_output=$("$TOOLS_DIR/sign_update" "$test_zip" "$KEYS_DIR/ed25519_private.pem" 2>&1); then
        log_success "Successfully signed test file"
        
        # Parse signature
        local signature
        signature=$(echo "$signature_output" | grep -o 'sparkle:edSignature="[^"]*"' | sed 's/sparkle:edSignature="//;s/"//')
        
        if [[ -n "$signature" ]]; then
            log_success "Generated signature: ${signature:0:20}..."
        else
            log_error "Could not extract signature from output"
            return 1
        fi
        
        # Parse length
        local length
        length=$(echo "$signature_output" | grep -o 'length="[^"]*"' | sed 's/length="//;s/"//')
        
        if [[ -n "$length" ]]; then
            log_success "File length: $length bytes"
        else
            log_error "Could not extract length from output"
            return 1
        fi
        
    else
        log_error "Failed to sign test file"
        log_error "Output: $signature_output"
        return 1
    fi
    
    # Cleanup
    rm -f "$test_file" "$test_zip"
    
    return 0
}

# Test 5: Validate scripts
test_scripts() {
    log_info "Testing script functionality..."
    
    # Check script permissions
    if [[ -x "$SCRIPT_DIR/sparkle_generate_keys.sh" ]]; then
        log_success "sparkle_generate_keys.sh is executable"
    else
        log_error "sparkle_generate_keys.sh is not executable"
        return 1
    fi
    
    if [[ -x "$SCRIPT_DIR/sign_release.sh" ]]; then
        log_success "sign_release.sh is executable"
    else
        log_error "sign_release.sh is not executable"
        return 1
    fi
    
    # Test key generation script help
    if "$SCRIPT_DIR/sparkle_generate_keys.sh" --help >/dev/null 2>&1; then
        log_success "sparkle_generate_keys.sh help works"
    else
        log_warning "sparkle_generate_keys.sh doesn't have help (expected)"
    fi
    
    # Test signing script help
    if "$SCRIPT_DIR/sign_release.sh" --help >/dev/null 2>&1; then
        log_success "sign_release.sh help works"
    else
        log_warning "sign_release.sh help might not work"
    fi
    
    return 0
}

# Test 6: Check .gitignore
test_gitignore() {
    log_info "Testing .gitignore configuration..."
    
    if [[ -f "$PROJECT_ROOT/.gitignore" ]]; then
        if grep -q "^/keys/" "$PROJECT_ROOT/.gitignore"; then
            log_success "/keys/ directory is in .gitignore"
        else
            log_error "/keys/ directory not found in .gitignore"
            return 1
        fi
        
        if grep -q "^/tools/" "$PROJECT_ROOT/.gitignore"; then
            log_success "/tools/ directory is in .gitignore"
        else
            log_warning "/tools/ directory not in .gitignore (recommended)"
        fi
        
        if grep -q "^/dist/" "$PROJECT_ROOT/.gitignore"; then
            log_success "/dist/ directory is in .gitignore"
        else
            log_warning "/dist/ directory not in .gitignore (recommended)"
        fi
    else
        log_error ".gitignore file not found"
        return 1
    fi
    
    return 0
}

# Main execution
main() {
    log_info "Starting Sparkle 2 signing validation..."
    echo
    
    local total_tests=6
    local passed_tests=0
    
    # Run all tests
    if test_prerequisites; then ((passed_tests++)); fi
    echo
    
    if test_info_plist; then ((passed_tests++)); fi
    echo
    
    if test_key_pair; then ((passed_tests++)); fi
    echo
    
    if test_signing; then ((passed_tests++)); fi
    echo
    
    if test_scripts; then ((passed_tests++)); fi
    echo
    
    if test_gitignore; then ((passed_tests++)); fi
    echo
    
    # Summary
    echo "=============================================="
    echo "VALIDATION SUMMARY"
    echo "=============================================="
    echo "Tests passed: $passed_tests/$total_tests"
    
    if [[ $passed_tests -eq $total_tests ]]; then
        log_success "All tests passed! Sparkle 2 signing is properly configured."
        echo
        log_info "You can now:"
        log_info "1. Use ./scripts/sign_release.sh to build and sign releases"
        log_info "2. Upload signed releases to your update server"
        log_info "3. Update your appcast.xml with the signature information"
        return 0
    else
        log_error "Some tests failed. Please fix the issues above."
        return 1
    fi
}

# Run main function
main "$@"