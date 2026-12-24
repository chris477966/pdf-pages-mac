#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="build/PDF Trim.app"
mkdir -p "$app/Contents/"{MacOS,Resources}
cp Info.plist "$app/Contents/"
cp NOTICE.txt Pages.icns "$app/Contents/Resources/"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
compat=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
if [[ -d "$compat" ]]; then sdk="$compat"; fi
swiftc -O -sdk "$sdk" -parse-as-library -target arm64-apple-macosx14.0 Pages.swift Organizer.swift Conversion.swift ConvertView.swift -import-objc-header Archive.h -larchive -o "$app/Contents/MacOS/PagesLocal"
codesign -f -s - --timestamp=none --entitlements local.plist "$app"
codesign --verify --strict "$app"
if [[ "${1:-}" == "test" ]]; then
  swiftc -sdk "$sdk" -target arm64-apple-macosx14.0 -D TEST Pages.swift Organizer.swift Conversion.swift ConvertView.swift -import-objc-header Archive.h -larchive Tests.swift -o build/Checks
  build/Checks
fi
