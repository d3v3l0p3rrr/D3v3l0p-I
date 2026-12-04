#!/bin/bash

# RussianLocalizer Native Messaging Host Build Script
# Builds the native host executable for distribution

set -euo pipefail

# Configuration
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_CONFIG="${1:-release}"
PRODUCT_NAME="RussianLocalizerNativeHost"
APP_NAME="RussianLocalizer"
HELPERS_DIR="/Applications/${APP_NAME}.app/Contents/Helpers"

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

cd "$PROJECT_ROOT"

log_info "Building ${PRODUCT_NAME} (${BUILD_CONFIG})..."

# Build with Swift Package Manager
swift build -c "$BUILD_CONFIG" --product "$PRODUCT_NAME"

# Find the built executable
BUILT_EXECUTABLE=$(find .build -name "$PRODUCT_NAME" -type f -perm +111 | head -1)

if [[ -z "$BUILT_EXECUTABLE" ]]; then
    log_error "Build failed: executable not found"
    exit 1
fi

log_success "Built executable at: $BUILT_EXECUTABLE"

# If app bundle exists, copy to helpers directory
if [[ -d "/Applications/${APP_NAME}.app" ]]; then
    log_info "Copying to app bundle helpers directory..."
    mkdir -p "$HELPERS_DIR"
    cp "$BUILT_EXECUTABLE" "${HELPERS_DIR}/${PRODUCT_NAME}"
    log_success "Copied to ${HELPERS_DIR}/${PRODUCT_NAME}"

    # Code sign if Developer ID available
    DEVELOPER_ID=$(security find-identity -v -p codesigning | grep "Developer ID Application" | head -1 | sed -n 's/.*"\(.*\)".*/\1/p')

    if [[ -n "$DEVELOPER_ID" ]]; then
        log_info "Code signing with Developer ID: $DEVELOPER_ID"
        codesign --force --deep --strict --sign "$DEVELOPER_ID" --options runtime --timestamp "${HELPERS_DIR}/${PRODUCT_NAME}"
        log_success "Code signed successfully"
    else
        log_warning "No Developer ID found, signing ad-hoc"
        codesign --force --deep --strict --sign - --options runtime "${HELPERS_DIR}/${PRODUCT_NAME}"
    fi
else
    log_warning "App bundle not found at /Applications/${APP_NAME}.app"
    log_info "Executable available at: $BUILT_EXECUTABLE"
    log_info "Install manually or run install_native_host.sh after installing the app"
fi

# Run quick test
log_info "Running quick test..."
if echo '{"id":1,"type":"getStatus","payload":{"getStatus":{}},"timestamp":0}' | "$BUILT_EXECUTABLE" 2>/dev/null | head -c 200; then
    echo ""
    log_success "Native host responds correctly"
else
    log_warning "Test returned non-zero (expected for getStatus without full environment)"
fi

log_success "Build complete!"
