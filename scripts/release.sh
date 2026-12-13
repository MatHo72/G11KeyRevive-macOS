#!/bin/zsh
# Builds a version for download: universal, signed with Developer ID and notarized by Apple.
# Usage: scripts/release.sh 1.0.0
#
# Needs a "Developer ID Application" certificate in the keychain, and a login saved once with
#   xcrun notarytool store-credentials "G11KeyRevive"
# The result is .build/G11KeyRevive-<version>.zip. Nothing is uploaded to GitHub.
set -euo pipefail
cd "${0:A:h}/.."

version=${1:?Usage: scripts/release.sh <version>}
identity=${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/Developer ID Application/ {print $2; exit}')}
[[ -n $identity ]] || { echo "No Developer ID Application certificate found." >&2; exit 1; }

swift test
scripts/bundle.sh "$version" --arch arm64 --arch x86_64
app=.build/G11KeyRevive.app
zip=.build/G11KeyRevive-$version.zip

codesign --force --options runtime --timestamp --sign "$identity" "$app"
codesign --verify --strict "$app"

rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"
result=$(xcrun notarytool submit "$zip" --keychain-profile "${NOTARY_PROFILE:-G11KeyRevive}" --wait --output-format json)
echo "$result"
if [[ $(plutil -extract status raw -o - - <<< "$result") != Accepted ]]; then
  xcrun notarytool log "$(plutil -extract id raw -o - - <<< "$result")" --keychain-profile "${NOTARY_PROFILE:-G11KeyRevive}" >&2
  exit 1
fi

# Attach Apple's approval to the app so it also opens offline, then pack it again.
xcrun stapler staple "$app"
spctl --assess --type execute --verbose "$app"
rm "$zip"
ditto -c -k --keepParent "$app" "$zip"
shasum -a 256 "$zip"
