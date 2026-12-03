#!/bin/bash
# Build the release binary and assemble "Ventoy Updater.app" (ad-hoc signed).
# Mac-side only: needs the Swift toolchain.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release

APP="build/Ventoy Updater.app"
BIN="build/Ventoy Updater.app/Contents/MacOS"
rm -rf "$APP"
mkdir -p build
mkdir -p "$BIN" "$APP/Contents/Resources"

cp .build/release/ventoy-updater-app "$BIN/Ventoy Updater"
cp .build/release/ventoy-updater-cli "$BIN/ventoy-updater-cli"
cp Sources/VentoyUpdaterCore/Resources/Catalog.json "$APP/Contents/Resources/Catalog.json"

# App icon: Ventoy's logo (pinned commit + sha256, fetched at build time so no binary
# asset lives in this repo) with a download badge drawn by Scripts/make-icon.swift.
LOGO_URL="https://raw.githubusercontent.com/ventoy/Ventoy/db894fd970568ff0384947f13378b2b8dd1b811d/ICON/logo_512.png"
LOGO_SHA="bc4864e7226f33c42a51c8df9660291ffacd66f03741485c946d07a06662dbcd"
LOGO="build/ventoy-logo-512.png"
ICON_KEY=""
[ -f "$LOGO" ] || curl -fsSL -m 30 -o "$LOGO" "$LOGO_URL" || rm -f "$LOGO"
if [ -f "$LOGO" ] && [ "$(shasum -a 256 "$LOGO" | cut -d' ' -f1)" = "$LOGO_SHA" ]; then
    rm -rf build/AppIcon.iconset
    swift Scripts/make-icon.swift "$LOGO" build/AppIcon.iconset >/dev/null
    iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
    ICON_KEY="<key>CFBundleIconFile</key><string>AppIcon</string>"
else
    rm -f "$LOGO"
    echo "warning: Ventoy logo unavailable or hash mismatch — building without an app icon" >&2
fi

VERSION=$(git describe --tags --always 2>/dev/null || echo "0.0.0-dev")

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Ventoy Updater</string>
    <key>CFBundleDisplayName</key><string>Ventoy Updater</string>
    <key>CFBundleExecutable</key><string>Ventoy Updater</string>
    <key>CFBundleIdentifier</key><string>org.ventoy-updater.app</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key><string>${VERSION}</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    ${ICON_KEY}
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP"
echo "Built $APP (version ${VERSION})"
