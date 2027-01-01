#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
: "${SIGN_IDENTITY:?Set SIGN_IDENTITY to a Developer ID Application identity}"
export ROCKET_OUTPUT="$PWD/.build/dist/Rocket.app"
./build.sh
version=$(plutil -extract CFBundleShortVersionString raw "$ROCKET_OUTPUT/Contents/Info.plist")
dmg=".build/Rocket-$version-$(uname -m).dmg"
framework="$ROCKET_OUTPUT/Contents/Frameworks/Sparkle.framework"
components="$framework/Versions/B"
tools="$PWD/.build/artifacts/sparkle/Sparkle/bin"
account=$(plutil -extract CFBundleIdentifier raw "$ROCKET_OUTPUT/Contents/Info.plist")
publicKey=$(plutil -extract SUPublicEDKey raw "$ROCKET_OUTPUT/Contents/Info.plist")
if [[ "$("$tools/generate_keys" --account "$account" -p)" != "$publicKey" ]]; then
  echo "Missing or mismatched Sparkle signing key for $account" >&2
  exit 1
fi
for target in "$components"/XPCServices/*.xpc "$components/Autoupdate" "$components/Updater.app" "$framework" "$ROCKET_OUTPUT"; do
  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$target"
done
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

# Stapling changes the archive. Sign only the final bytes and ship the feed with the DMG.
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  feedDir=$(mktemp -d "$PWD/.build/feed.XXXXXX")
  cp "$dmg" "$feedDir/"
  "$tools/generate_appcast" --account "$account" --maximum-deltas 0 \
    --download-url-prefix "https://github.com/beomjungil/Rocket/releases/download/v$version/" \
    --link "https://github.com/beomjungil/Rocket/releases/tag/v$version" "$feedDir"
  "$tools/sign_update" --account "$account" --verify "$feedDir/appcast.xml"
  cp "$feedDir/appcast.xml" .build/appcast.xml
fi
