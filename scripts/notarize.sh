#!/bin/bash
# Build, sign, notarize, and verify a macOS distribution image.
set -euo pipefail
cd "$(dirname "$0")/.."

: "${STEM_MIXER_SIGN_IDENTITY:?Set this to a Developer ID Application identity.}"
: "${SEPERATIT_INSTALLER_IDENTITY:?Set this to a Developer ID Installer identity.}"
export SEPERATIT_NOTARY_PROFILE=${SEPERATIT_NOTARY_PROFILE:-Seperatit}
xcrun notarytool history --keychain-profile "$SEPERATIT_NOTARY_PROFILE" >/dev/null
scripts/build.sh

app=dist/Seperatit.app
version=$(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")
filename="Seperatit-$version-macOS-arm64-notarized.dmg"
staging=$(mktemp -d build/notarization/disk-image.XXXXXX)
trap 'rm -rf "$staging"' EXIT
mkdir "$staging/contents"
codesign --verify --deep --strict "$app"
ditto "$app" "$staging/contents/Seperatit.app"
ln -s /Applications "$staging/contents/Applications"

image="$staging/$filename"
hdiutil create -volname "Seperatit $version" -srcfolder "$staging/contents" -format UDZO "$image"
codesign --force --sign "$STEM_MIXER_SIGN_IDENTITY" --timestamp "$image"
scripts/notary-ticket.sh "$image" "$SEPERATIT_NOTARY_PROFILE"
codesign --verify --strict "$image"
hdiutil verify "$image"
mv "$image" "dist/$filename"
shasum -a 256 "dist/$filename"
