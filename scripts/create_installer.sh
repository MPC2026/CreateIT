#!/bin/bash

# CreateIT Installer Packaging Script
# Builds a .pkg installer that:
#   1. Copies CreateIT.app into /Applications
#   2. Runs `xattr -dr com.apple.quarantine` so Gatekeeper doesn't block it
# The result is a normal double-click installer — no Terminal needed by the
# end user (they only click Continue → Install).

set -euo pipefail

APP_NAME="CreateIT"
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_DIR"

# Get version info from the built app's Info.plist
BUILD_SETTINGS=$(xcodebuild -project CreateIT.xcodeproj -scheme CreateIT -configuration Release -showBuildSettings 2>/dev/null)
CONFIGURATION_BUILD_DIR=$(echo "$BUILD_SETTINGS" | grep "CONFIGURATION_BUILD_DIR =" | awk '{print $3}')

if [ -z "$CONFIGURATION_BUILD_DIR" ]; then
    echo "❌ Error: Could not determine build directory"
    exit 1
fi

BUILD_PATH="$CONFIGURATION_BUILD_DIR"

MARKETING_VERSION=$(plutil -extract CFBundleShortVersionString xml1 -o - "$BUILD_PATH/$APP_NAME.app/Contents/Info.plist" 2>/dev/null | grep '<string>' | sed 's/<[^>]*>//g' | tr -d ' ')
CURRENT_PROJECT_VERSION=$(plutil -extract CFBundleVersion xml1 -o - "$BUILD_PATH/$APP_NAME.app/Contents/Info.plist" 2>/dev/null | grep '<string>' | sed 's/<[^>]*>//g' | tr -d ' ')

if [ -z "$MARKETING_VERSION" ] || [ -z "$CURRENT_PROJECT_VERSION" ]; then
    echo "❌ Error: Could not determine version info from Info.plist"
    exit 1
fi

PKG_NAME="${APP_NAME}-v${MARKETING_VERSION}b${CURRENT_PROJECT_VERSION}-installer.pkg"
mkdir -p dist

echo "📦 Building installer package for $APP_NAME v${MARKETING_VERSION}b${CURRENT_PROJECT_VERSION}..."

# 1. Build the .pkg with productbuild (component package from the .app)
pkgbuild --component "$BUILD_PATH/$APP_NAME.app" \
    --identifier "com.mpc2026.createit" \
    --version "${MARKETING_VERSION}b${CURRENT_PROJECT_VERSION}" \
    --install-location "/Applications" \
    "dist/${APP_NAME}-component.pkg"

# 2. Wrap it in a product archive with a postinstall script that clears
#    the quarantine attribute so first launch doesn't hit Gatekeeper.
POSTINSTALL_DIR="$(mktemp -d)"
cat > "$POSTINSTALL_DIR/postinstall" <<'EOF'
#!/bin/bash
# Clear the quarantine flag so the ad-hoc signed app opens without the
# "Apple cannot check it for malicious software" dialog.
APP="/Applications/CreateIT.app"
if [ -d "$APP" ]; then
    xattr -dr com.apple.quarantine "$APP" 2>/dev/null || true
fi
exit 0
EOF
chmod 755 "$POSTINSTALL_DIR/postinstall"

productbuild --package "dist/${APP_NAME}-component.pkg" \
    --resources "$POSTINSTALL_DIR" \
    "dist/$PKG_NAME"

rm -f "dist/${APP_NAME}-component.pkg"
rm -rf "$POSTINSTALL_DIR"

echo "✅ Created dist/$PKG_NAME"
echo ""
echo "Share this file — friends double-click it, click Continue → Install,"
echo "and CreateIT lands in /Applications already un-quarantined."