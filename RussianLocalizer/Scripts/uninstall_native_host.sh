#!/bin/bash

# RussianLocalizer Native Messaging Host Uninstallation Script

set -euo pipefail

HOST_NAME="com.russianlocalizer.nativehost"
APP_NAME="RussianLocalizer"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info() { echo -e "${BLUE}[INFO]${NC} $*"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $*"; }
log_warning() { echo -e "${YELLOW}[WARNING]${NC} $*"; }
log_error() { echo -e "${RED}[ERROR]${NC} $*"; }

# Manifest directories
CHROME_DIR="$HOME/Library/Application Support/Google/Chrome/NativeMessagingHosts"
FIREFOX_DIR="$HOME/Library/Application Support/Mozilla/NativeMessagingHosts"
SAFARI_DIR="/Applications/${APP_NAME}.app/Contents/Resources/NativeMessagingHosts"

log_info "Uninstalling RussianLocalizer Native Messaging Host..."

# Remove Chrome manifest
if [[ -f "${CHROME_DIR}/${HOST_NAME}.json" ]]; then
    rm -f "${CHROME_DIR}/${HOST_NAME}.json"
    log_success "Removed Chrome manifest"
else
    log_info "Chrome manifest not found"
fi

# Remove Firefox manifest
if [[ -f "${FIREFOX_DIR}/${HOST_NAME}.json" ]]; then
    rm -f "${FIREFOX_DIR}/${HOST_NAME}.json"
    log_success "Removed Firefox manifest"
else
    log_info "Firefox manifest not found"
fi

# Remove Safari manifest
if [[ -f "${SAFARI_DIR}/${HOST_NAME}.json" ]]; then
    rm -f "${SAFARI_DIR}/${HOST_NAME}.json"
    log_success "Removed Safari manifest"
else
    log_info "Safari manifest not found"
fi

# Note: We don't remove the executable from the app bundle
# as that's managed by the app itself

log_success "Uninstallation complete!"
echo ""
echo "Restart your browser(s) to unload the native messaging host."
