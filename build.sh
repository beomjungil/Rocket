#!/bin/zsh
set -eu
cd "$(dirname "$0")"
mode=${1:-release}
swift build -c "$mode"
stage=$(mktemp -d "$PWD/.build/package.XXXXXX")
dest="$stage/Rocket.app/Contents"
mkdir -p "$dest"/{MacOS,Resources,Frameworks}
sparkle="$PWD/.build/artifacts/sparkle/Sparkle"
ditto "$sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework" "$dest/Frameworks/Sparkle.framework"
cp "$sparkle/LICENSE" "$dest/Resources/Sparkle-LICENSE.txt"
cp "$(swift build -c "$mode" --show-bin-path)/Rocket" "$dest/MacOS/Rocket.new"
mv "$dest/MacOS/Rocket.new" "$dest/MacOS/Rocket"
cp -R Localizations/*.lproj "$dest/Resources/"
swift Icon.swift
iconutil -c icns .build/Grid.iconset -o "$dest/Resources/Grid.icns"
iconutil -c icns .build/Launchpad.iconset -o "$dest/Resources/Launchpad.icns"
# Compile the default icon from the approved satin artwork.
assets="$PWD/.build/SilverAssets/Satin"
mkdir -p "$assets"
xcrun actool "$PWD/LaunchPad Satin.icon" --compile "$assets" --platform macosx \
  --minimum-deployment-target 26.0 --app-icon 'LaunchPad Satin' \
  --output-partial-info-plist "$assets/info.plist" --output-format human-readable-text
cp "$assets/LaunchPad Satin.icns" "$dest/Resources/SilverRocket.icns"
cat >"$dest/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.beomjungil.Drawer</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleExecutable</key><string>Rocket</string>
<key>CFBundleDisplayName</key><string>Rocket</string>
<key>CFBundleName</key><string>Rocket</string>
<key>CFBundleIconFile</key><string>SilverRocket.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>3</string>
<key>CFBundleShortVersionString</key><string>1.2.0</string>
<key>SUFeedURL</key><string>https://github.com/beomjungil/Rocket/releases/latest/download/appcast.xml</string>
<key>SUPublicEDKey</key><string>JTNcqGEfJMu5lmBzpoxoFdpB9mZwgzUIPDzSqrTRu+8=</string>
<key>SURequireFeedBundleIdentifier</key><true/>
<key>SURequireSignedFeed</key><true/>
<key>SUVerifyUpdateBeforeExtraction</key><true/>
<key>SUEnableAutomaticChecks</key><false/>
<key>SUAutomaticallyUpdate</key><false/>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
# Sign a clean bundle before installing it under any Finder custom icon.
codesign --force --sign - "$stage/Rocket.app"
codesign --verify --strict "$stage/Rocket.app"
app="${ROCKET_OUTPUT:-$PWD/Rocket.app}"
mkdir -p "$app"
if [[ -d "$app/Contents" ]]; then mv "$app/Contents" "$stage/previous"; fi
if ! mv "$dest" "$app/Contents"; then
  if [[ -d "$stage/previous" ]]; then mv "$stage/previous" "$app/Contents"; fi
  exit 1
fi
touch "$app"
codesign --verify "$app"
python3 -c 'import shutil,sys; shutil.rmtree(sys.argv[1])' "$stage"
