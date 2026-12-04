#!/bin/bash

# RussianLocalizer Native Messaging Host Installation Script
# Installs the native messaging host executable and manifest for Safari/Chrome/Firefox

set -euo pipefail

# Configuration
APP_NAME="RussianLocalizer"
HOST_NAME="com.russianlocalizer.nativehost"
EXECUTABLE_NAME="RussianLocalizerNativeHost"
BUNDLE_ID="com.russianlocalizer"
HELPERS_DIR="/Applications/${APP_NAME}.app/Contents/Helpers"
MANIFEST_SOURCE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/com.russianlocalizer.nativehost.json"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_info() { echo -e "${BLUE}[INFO]${NC} $*"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $*"; }
log_warning() { echo -e "${YELLOW}[WARNING]${NC} $*"; }
log_error() { echo -e "${RED}[ERROR]${NC} $*"; }

# Detect browser manifests directories
get_chrome_manifest_dir() {
    local dir="$HOME/Library/Application Support/Google/Chrome/NativeMessagingHosts"
    if [[ ! -d "$dir" ]]; then
        dir="$HOME/Library/Application Support/Chromium/NativeMessagingHosts"
    fi
    echo "$dir"
}

get_firefox_manifest_dir() {
    echo "$HOME/Library/Application Support/Mozilla/NativeMessagingHosts"
}

get_safari_manifest_dir() {
    # Safari uses the app's bundle for native messaging
    # The manifest is embedded in the app bundle
    echo "/Applications/${APP_NAME}.app/Contents/Resources/NativeMessagingHosts"
}

# Check if running on macOS
if [[ "$(uname)" != "Darwin" ]]; then
    log_error "This script only works on macOS"
    exit 1
fi

# Check if app bundle exists
if [[ ! -d "/Applications/${APP_NAME}.app" ]]; then
    log_error "Application not found at /Applications/${APP_NAME}.app"
    log_info "Please install the RussianLocalizer app first"
    exit 1
fi

# Check if executable exists in helpers directory
EXECUTABLE_PATH="${HELPERS_DIR}/${EXECUTABLE_NAME}"
if [[ ! -f "$EXECUTABLE_PATH" ]]; then
    log_error "Native host executable not found at ${EXECUTABLE_PATH}"
    log_info "Please build the project first: swift build -c release --product RussianLocalizerNativeHost"
    exit 1
fi

log_info "Installing RussianLocalizer Native Messaging Host..."

# 1. Ensure executable is code signed
log_info "Verifying code signature..."
if ! codesign --verify --deep --strict "$EXECUTABLE_PATH" 2>/dev/null; then
    log_warning "Executable is not properly code signed"
    log_info "Attempting to sign with Developer ID..."

    # Try to find Developer ID certificate
    DEVELOPER_ID=$(security find-identity -v -p codesigning | grep "Developer ID Application" | head -1 | sed -n 's/.*"\(.*\)".*/\1/p')

    if [[ -n "$DEVELOPER_ID" ]]; then
        codesign --force --deep --strict --sign "$DEVELOPER_ID" --options runtime --timestamp "$EXECUTABLE_PATH"
        log_success "Signed with: $DEVELOPER_ID"
    else
        log_warning "No Developer ID certificate found. Signing ad-hoc for local testing."
        codesign --force --deep --strict --sign - --options runtime "$EXECUTABLE_PATH"
    fi
else
    log_success "Executable is properly code signed"
fi

# 2. Update manifest with correct path
log_info "Updating manifest with executable path..."
MANIFEST_TEMP=$(mktemp)
sed "s|\"path\": \".*\"|\"path\": \"${EXECUTABLE_PATH}\"|" "$MANIFEST_SOURCE" > "$MANIFEST_TEMP"

# 3. Install for Chrome/Chromium
CHROME_DIR=$(get_chrome_manifest_dir)
if [[ -d "$(dirname "$CHROME_DIR")" ]]; then
    log_info "Installing manifest for Chrome/Chromium..."
    mkdir -p "$CHROME_DIR"
    cp "$MANIFEST_TEMP" "${CHROME_DIR}/${HOST_NAME}.json"
    log_success "Chrome manifest installed to ${CHROME_DIR}/${HOST_NAME}.json"
else
    log_warning "Chrome/Chromium not found, skipping Chrome manifest"
fi

# 4. Install for Firefox
FIREFOX_DIR=$(get_firefox_manifest_dir)
if [[ -d "$(dirname "$FIREFOX_DIR")" ]] || command -v firefox &>/dev/null; then
    log_info "Installing manifest for Firefox..."
    mkdir -p "$FIREFOX_DIR"
    cp "$MANIFEST_TEMP" "${FIREFOX_DIR}/${HOST_NAME}.json"
    log_success "Firefox manifest installed to ${FIREFOX_DIR}/${HOST_NAME}.json"
else
    log_warning "Firefox not found, skipping Firefox manifest"
fi

# 5. Install for Safari (embedded in app bundle)
SAFARI_DIR=$(get_safari_manifest_dir)
log_info "Installing manifest for Safari Web Extension..."
mkdir -p "$SAFARI_DIR"
cp "$MANIFEST_TEMP" "${SAFARI_DIR}/${HOST_NAME}.json"
log_success "Safari manifest installed to ${SAFARI_DIR}/${HOST_NAME}.json"

# 6. Clean up
rm -f "$MANIFEST_TEMP"

# 7. Verify installation
log_info "Verifying installation..."

# Test the native host
if "$EXECUTABLE_PATH" --version 2>/dev/null || echo '{"id":1,"type":"getStatus","payload":{"getStatus":{}},"timestamp":0}' | "$EXECUTABLE_PATH" 2>/dev/null | head -c 100; then
    log_success "Native host executable responds correctly"
else
    log_warning "Native host test returned non-zero (this may be expected for getStatus)"
fi

log_success "Installation complete!"
echo ""
echo "Next steps:"
echo "  1. Restart your browser(s) to load the new native messaging host"
echo "  2. Enable the RussianLocalizer extension in Safari/Chrome/Firefox"
echo "  3. The extension will automatically connect to the native host"
echo ""
echo "Manifest locations:"
echo "  Chrome: ${CHROME_DIR}/${HOST_NAME}.json"
echo "  Firefox: ${FIREFOX_DIR}/${HOST_NAME}.json"
echo "  Safari: ${SAFARI_DIR}/${HOST_NAME}.json"
echo ""
echo "To uninstall, run: ./Scripts/uninstall_native_host.sh"
