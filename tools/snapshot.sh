#!/bin/sh
# Compiles the app's screens as a Mac Catalyst app and saves a picture of each one. Needs only the command line tools.
# Usage: tools/snapshot.sh <output folder>
set -e
OUT=$(mkdir -p "$1" && cd "$1" && pwd)
cd "$(dirname "$0")/.."
SDK=$(xcrun --sdk macosx --show-sdk-path)
I=$SDK/System/iOSSupport
B=.build/snapshot
APP=$B/Snapshot.app/Contents
mkdir -p "$APP/MacOS"
FLAGS="-sdk $SDK -target arm64-apple-ios18.0-macabi -swift-version 6 -Fsystem $I/System/Library/Frameworks -I $I/usr/lib/swift -L $I/usr/lib/swift -L $I/usr/lib"
KIT=HeadroomKit/Sources/HeadroomKit
if [ ! -f $B/libHeadroomKit.a ] || [ -n "$(find $KIT -newer $B/libHeadroomKit.a -name '*.swift')" ]; then
  swiftc $FLAGS -O -wmo -parse-as-library -emit-library -static -emit-module -module-name HeadroomKit -emit-module-path $B/HeadroomKit.swiftmodule -o $B/libHeadroomKit.a $KIT/*.swift
fi
swiftc $FLAGS -Onone -parse-as-library -module-name Snapshot -I $B -L $B -lHeadroomKit -o "$APP/MacOS/Snapshot" \
  $(ls Headroom/*.swift | grep -v HeadroomApp.swift) tools/snapshot.swift
swiftc $FLAGS -parse-as-library -module-name Headroom -I $B -typecheck Headroom/*.swift
cat > "$APP/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.headroom.snapshot</string><key>CFBundleExecutable</key><string>Snapshot</string>
<key>CFBundlePackageType</key><string>APPL</string><key>CFBundleName</key><string>Snapshot</string>
<key>LSMinimumSystemVersion</key><string>15.0</string><key>UIDeviceFamily</key><array><integer>2</integer></array>
<key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict>
</dict></plist>
P
codesign -s - --force $B/Snapshot.app 2>/dev/null
SNAPSHOT_DIR="$OUT" "$APP/MacOS/Snapshot"
