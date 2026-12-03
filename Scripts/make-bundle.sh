#!/bin/bash
# Build the release binary and assemble "Ventoy Updater.app" (ad-hoc signed).
# Mac-side only: needs the Swift toolchain.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release

APP="build/Ventoy Updater.app"
BIN="build/Ventoy Updater.app/Contents/MacOS"
rm -rf "$APP"
mkdir -p "$BIN" "$APP/Contents/Resources"

cp .build/release/ventoy-updater-app "$BIN/Ventoy Updater"
cp .build/release/ventoy-updater-cli "$BIN/ventoy-updater-cli"
cp Sources/VentoyUpdaterCore/Resources/Catalog.json "$APP/Contents/Resources/Catalog.json"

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
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP"
echo "Built $APP (version ${VERSION})"
