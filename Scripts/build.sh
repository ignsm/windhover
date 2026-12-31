#!/bin/bash
# Builds Windhover.app into build/. Needs Xcode, xcodegen and the VITURE SDK
# in Vendor/VitureSDK (see README).
# Set WINDHOVER_SIGN_IDENTITY to a signing identity from your keychain. The app and
# the SDK libraries are then signed by the same team, library validation stays
# on, and macOS keeps the Screen Recording permission across rebuilds.
# Without it the build is ad-hoc signed and library validation is off,
# because ad-hoc code has no team to validate against.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -f Vendor/VitureSDK/aarch64/libglasses.dylib ]; then
  echo "VITURE SDK is missing. Put it into Vendor/VitureSDK (see README)." >&2
  exit 1
fi

entitlements=Resources/Windhover-AdHoc.entitlements
[ -n "${WINDHOVER_SIGN_IDENTITY:-}" ] && entitlements=Resources/Windhover.entitlements
mkdir -p build
xcodegen generate --quiet
xcodebuild -project Windhover.xcodeproj -scheme Windhover -configuration Release \
  -derivedDataPath build/DerivedData \
  CODE_SIGN_IDENTITY="${WINDHOVER_SIGN_IDENTITY:--}" \
  CODE_SIGN_ENTITLEMENTS="$entitlements" \
  "$@" build > build/build.log 2>&1 || { grep -E "error|BUILD" build/build.log; exit 1; }

# One copy only: the product moves out of the build cache, and the cache is
# hidden from Spotlight.
touch build/DerivedData/.metadata_never_index
rm -rf build/Windhover.app
mv build/DerivedData/Build/Products/Release/Windhover.app build/
echo "Built build/Windhover.app"
