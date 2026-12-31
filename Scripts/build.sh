#!/bin/bash
# Builds LumaAnchor.app into build/. Needs Xcode, xcodegen and the VITURE SDK
# in Vendor/VitureSDK (see README).
# Set LUMA_SIGN_IDENTITY to a signing identity from your keychain to keep the
# Screen Recording permission across rebuilds; the default is ad-hoc signing.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -f Vendor/VitureSDK/aarch64/libglasses.dylib ]; then
  echo "VITURE SDK is missing. Put it into Vendor/VitureSDK (see README)." >&2
  exit 1
fi

mkdir -p build
xcodegen generate --quiet
xcodebuild -project LumaAnchor.xcodeproj -scheme LumaAnchor -configuration Release \
  -derivedDataPath build/DerivedData \
  CODE_SIGN_IDENTITY="${LUMA_SIGN_IDENTITY:--}" \
  "$@" build > build/build.log 2>&1 || { grep -E "error|BUILD" build/build.log; exit 1; }

rsync -a --delete build/DerivedData/Build/Products/Release/LumaAnchor.app build/
echo "Built build/LumaAnchor.app"
