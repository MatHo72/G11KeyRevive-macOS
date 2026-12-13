#!/bin/zsh
# Builds G11KeyRevive.app and installs it in ~/Applications.
# Signs with your Apple Development certificate if you have one. Without it the app
# is signed ad hoc, and macOS forgets its permissions after every rebuild.
set -euo pipefail
cd "${0:A:h}/.."

swift build -c release --product G11KeyRevive
app=.build/G11KeyRevive.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp .build/release/G11KeyRevive "$app/Contents/MacOS/G11KeyRevive"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>app.g11keyrevive</string>
  <key>CFBundleName</key><string>G11 KeyRevive</string>
  <key>CFBundleExecutable</key><string>G11KeyRevive</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST

identity=${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')}
codesign --force --sign "${identity:--}" "$app"
codesign --verify --strict "$app"

dest=~/Applications/G11KeyRevive.app
if pgrep -xq G11KeyRevive; then
  osascript -e 'tell application id "app.g11keyrevive" to quit' || true
  for _ in {1..20}; do pgrep -xq G11KeyRevive || break; sleep 0.2; done
fi
mkdir -p ~/Applications
rm -rf "$dest"
ditto "$app" "$dest"
echo "Installed: $dest"
