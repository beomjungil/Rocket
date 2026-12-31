#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
: "${SIGN_IDENTITY:?Set SIGN_IDENTITY to a Developer ID Application identity}"
export ROCKET_OUTPUT="$PWD/.build/dist/Rocket.app"
./build.sh
version=$(plutil -extract CFBundleShortVersionString raw "$ROCKET_OUTPUT/Contents/Info.plist")
dmg=".build/Rocket-$version-$(uname -m).dmg"
codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$ROCKET_OUTPUT"
codesign --verify --strict --deep "$ROCKET_OUTPUT"
uvx dmgbuild@2.0.0 -s scripts/dmg.py Rocket "$dmg"
codesign --timestamp --sign "$SIGN_IDENTITY" "$dmg"
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  xcrun notarytool submit "$dmg" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$dmg"
  xcrun stapler validate "$dmg"
else
  echo "Signed only. Set NOTARY_PROFILE to notarize." >&2
fi
hdiutil verify "$dmg"
shasum -a 256 "$dmg"
