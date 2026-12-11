#!/bin/bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$REPO_ROOT/build/sidestore"
ARCHIVE_PATH="$BUILD_DIR/Funds.xcarchive"
PAYLOAD_DIR="$BUILD_DIR/Payload"
IPA_PATH="$BUILD_DIR/Funds-SideStore.ipa"

rm -rf "$BUILD_DIR"
mkdir -p "$PAYLOAD_DIR"

xcodebuild archive \
  -project "$REPO_ROOT/Fundsee.xcodeproj" \
  -scheme Fundsee \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE_PATH" \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO

cp -R "$ARCHIVE_PATH/Products/Applications/Fundsee.app" "$PAYLOAD_DIR/"
(cd "$BUILD_DIR" && zip -qry "$IPA_PATH" Payload)

echo "Built IPA for SideStore: $IPA_PATH"
