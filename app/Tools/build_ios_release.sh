#!/bin/bash
set -euo pipefail

if [[ $# -ne 1 || ! "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Usage: mise run build-ios-release -- <version>, for example 0.1.0" >&2
    exit 2
fi

VERSION="$1"
BUILD_NUMBER="${ARGENTIC_BUILD_NUMBER:-1}"
if [[ ! "$BUILD_NUMBER" =~ ^[1-9][0-9]*$ ]]; then
    echo "ARGENTIC_BUILD_NUMBER must be a positive integer." >&2
    exit 2
fi

: "${APPLE_TEAM_ID:?APPLE_TEAM_ID is required to sign an iOS release}"
: "${IOS_SIGNING_IDENTITY:?IOS_SIGNING_IDENTITY is required to sign an iOS release}"
: "${IOS_PROVISIONING_PROFILE_SPECIFIER:?IOS_PROVISIONING_PROFILE_SPECIFIER is required to sign an iOS release}"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUTPUT="$ROOT/app/.build/ios-release"
ARCHIVE="$OUTPUT/Argentic.xcarchive"
EXPORT="$OUTPUT/export"
EXPORT_OPTIONS="$OUTPUT/ExportOptions.plist"
BUNDLE_ID="com.teq0.argentic"

rm -rf "$OUTPUT"
mkdir -p "$EXPORT"

xcodebuild \
    -project "$ROOT/app/Argentic.xcodeproj" \
    -scheme Argentic \
    -configuration Release \
    -destination 'generic/platform=iOS' \
    -archivePath "$ARCHIVE" \
    -derivedDataPath "$ROOT/app/.build/DerivedData-iOS-Release" \
    CODE_SIGNING_ALLOWED=YES \
    CODE_SIGN_STYLE=Manual \
    "CODE_SIGN_IDENTITY=$IOS_SIGNING_IDENTITY" \
    "DEVELOPMENT_TEAM=$APPLE_TEAM_ID" \
    "PROVISIONING_PROFILE_SPECIFIER=$IOS_PROVISIONING_PROFILE_SPECIFIER" \
    "PRODUCT_BUNDLE_IDENTIFIER=$BUNDLE_ID" \
    "MARKETING_VERSION=$VERSION" \
    "CURRENT_PROJECT_VERSION=$BUILD_NUMBER" \
    archive

python3 - "$EXPORT_OPTIONS" <<'PY'
import os
import plistlib
import sys

with open(sys.argv[1], "wb") as export_options:
    plistlib.dump(
        {
            "method": "app-store-connect",
            "signingStyle": "manual",
            "signingCertificate": os.environ["IOS_SIGNING_IDENTITY"],
            "teamID": os.environ["APPLE_TEAM_ID"],
            "uploadSymbols": True,
            "provisioningProfiles": {
                "com.teq0.argentic": os.environ["IOS_PROVISIONING_PROFILE_SPECIFIER"],
            },
        },
        export_options,
    )
PY

xcodebuild \
    -exportArchive \
    -archivePath "$ARCHIVE" \
    -exportPath "$EXPORT" \
    -exportOptionsPlist "$EXPORT_OPTIONS"

IPA="$(find "$EXPORT" -maxdepth 1 -name '*.ipa' -print -quit)"
if [[ -z "$IPA" ]]; then
    echo "xcodebuild did not create an IPA." >&2
    exit 1
fi

APP="$ARCHIVE/Products/Applications/Argentic.app"
codesign --verify --deep --strict --verbose=2 "$APP"
ACTUAL_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Info.plist")"
ACTUAL_BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Info.plist")"
if [[ "$ACTUAL_VERSION" != "$VERSION" || "$ACTUAL_BUILD" != "$BUILD_NUMBER" ]]; then
    echo "Release bundle version does not match the requested version/build." >&2
    exit 1
fi

echo "Signed iOS IPA: $IPA (version $ACTUAL_VERSION, build $ACTUAL_BUILD)"
