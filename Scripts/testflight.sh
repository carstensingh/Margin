#!/usr/bin/env bash
# Archives a Release build of Margin and uploads it to App Store Connect for TestFlight.

set -euo pipefail
cd "$(dirname "$0")/.."

OUT="build/testflight"
BUILD_NUMBER="${MARGIN_BUILD_NUMBER:-$(date -u +%y%m%d%H%M)}"
TEAM_ID="${MARGIN_TEAM_ID:-7Z8T39XRJA}"

xcodegen generate --quiet
rm -rf "$OUT"
mkdir -p "$OUT"

echo "Archiving Margin ($BUILD_NUMBER) for team $TEAM_ID"
xcodebuild -project Margin.xcodeproj -scheme Margin -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$OUT/Margin.xcarchive" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER" DEVELOPMENT_TEAM="$TEAM_ID" \
  CODE_SIGNING_ALLOWED=NO \
  archive

cat > "$OUT/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>app-store-connect</string>
	<key>destination</key>
	<string>upload</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>teamID</key>
	<string>$TEAM_ID</string>
	<key>uploadSymbols</key>
	<true/>
	<key>manageAppVersionAndBuildNumber</key>
	<false/>
</dict>
</plist>
EOF

echo "Uploading to App Store Connect"
xcodebuild -exportArchive \
  -archivePath "$OUT/Margin.xcarchive" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" \
  -exportPath "$OUT/export" \
  -allowProvisioningUpdates

echo "Uploaded build $BUILD_NUMBER. It appears in App Store Connect TestFlight after processing."
