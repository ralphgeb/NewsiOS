#!/bin/zsh
# Build Scout on this Mac and upload it to App Store Connect, exactly like GitHub's TestFlight job:
# same team, same build number format (UTC yymmddHHMM), same App Store setting.
#   tools/upload-testflight.sh          a TestFlight build (TestFlight tools in Settings)
#   tools/upload-testflight.sh store    an App Store build (no TestFlight tools; send this one to review)
set -e
cd "$(dirname "$0")/.."
TEAM=6VSC2LH9Q7
BUILD=$(date -u +%y%m%d%H%M)
FLAGS='$(inherited)'
[ "$1" = store ] && FLAGS='$(inherited) -DAPP_STORE'
/Users/ralphgeb/Projects/.tools/xcodegen/bin/xcodegen -q
rm -rf build/App.xcarchive build/export
mkdir -p build
xcodebuild archive -project Scout.xcodeproj -scheme Scout -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/App.xcarchive -allowProvisioningUpdates \
  DEVELOPMENT_TEAM=$TEAM CODE_SIGN_STYLE=Automatic CURRENT_PROJECT_VERSION=$BUILD \
  OTHER_SWIFT_FLAGS="$FLAGS" > build/archive.log 2>&1 || { grep -E "error:" build/archive.log | sort -u | head; exit 1; }
cat > build/ExportOptions.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>$TEAM</string>
  <key>signingStyle</key><string>automatic</string>
  <key>uploadSymbols</key><true/>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath build/App.xcarchive -exportPath build/export \
  -exportOptionsPlist build/ExportOptions.plist -allowProvisioningUpdates > build/export.log 2>&1 \
  || { grep -iE "error" build/export.log | sort -u | head; exit 1; }
grep -q "Upload succeeded" build/export.log
echo "Uploaded build $BUILD ($([ "$1" = store ] && echo 'App Store' || echo 'TestFlight'))"
