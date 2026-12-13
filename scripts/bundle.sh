#!/bin/zsh
# Builds .build/G11KeyRevive.app without signing it. Used by build-app.sh and release.sh.
# Usage: bundle.sh <version> [extra arguments for swift build]
set -euo pipefail
cd "${0:A:h}/.."

version=$1; shift
flags=(-c release --product G11KeyRevive "$@")
swift build "${flags[@]}"
bin=$(swift build "${flags[@]}" --show-bin-path)

app=.build/G11KeyRevive.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$bin/G11KeyRevive" "$app/Contents/MacOS/G11KeyRevive"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>app.g11keyrevive</string>
  <key>CFBundleName</key><string>G11 KeyRevive</string>
  <key>CFBundleExecutable</key><string>G11KeyRevive</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
plutil -lint -s "$app/Contents/Info.plist"
