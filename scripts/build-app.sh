#!/bin/zsh
# Builds G11KeyRevive.app and installs it in ~/Applications.
# Signs with your Apple Development certificate if you have one. Without it the app
# is signed ad hoc, and macOS forgets its permissions after every rebuild.
set -euo pipefail
cd "${0:A:h}/.."

scripts/bundle.sh "${VERSION:-0.0.0}"
app=.build/G11KeyRevive.app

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
