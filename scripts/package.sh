#!/bin/bash
# Builds build/Plop.zip, the file to attach to a GitHub release. Signs it and has Apple notarize it,
# so it opens without a warning. That needs two things on this Mac, both from an Apple Developer account:
# - a "Developer ID Application" certificate
# - a notary login saved with: xcrun notarytool store-credentials plop
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/Plop.app"
ZIP="build/Plop.zip"
zip_app() {
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
}

./scripts/build.sh --universal
# Notarizing needs the hardened runtime and a timestamp from Apple.
codesign --force --options runtime --timestamp --sign "Developer ID Application" "$APP"
codesign --verify --strict "$APP"

zip_app
xcrun notarytool submit "$ZIP" --keychain-profile plop --wait
# Attaches Apple's approval, so the app opens offline too. Fails if Apple turned it down.
xcrun stapler staple "$APP"
spctl --assess --type execute "$APP"
zip_app
echo "Packaged $ZIP"
