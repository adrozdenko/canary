#!/bin/bash
# Build, bundle, ad-hoc sign, and install Canary to ~/Applications.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP=dist/Canary.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Canary "$APP/Contents/MacOS/Canary"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Canary</string>
  <key>CFBundleDisplayName</key><string>Canary</string>
  <key>CFBundleIdentifier</key><string>dev.drozdenko.canary</string>
  <key>CFBundleExecutable</key><string>Canary</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
EOF

codesign --force --sign - "$APP"

mkdir -p "$HOME/Applications"
rm -rf "$HOME/Applications/Canary.app"
cp -R "$APP" "$HOME/Applications/Canary.app"
echo "Installed to ~/Applications/Canary.app"
