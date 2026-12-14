#!/usr/bin/env bash
# Build the release APK, publish a .sha256 next to it, and create the GitHub
# release. The app verifies that hash before handing the APK to the installer.
#
#   ./tool/release.sh v1.7.0 [fast|full]
set -euo pipefail
cd "$(dirname "$0")/.."

TAG="${1:?usage: release.sh vX.Y.Z [fast|full]}"
MODE="${2:-fast}"
APK="app/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk"

(cd app && ./tool/build_apk.sh "$MODE" "${TAG#v}")
( cd "$(dirname "$APK")" && sha256sum "$(basename "$APK")" > "$(basename "$APK").sha256" )

gh release create "$TAG" \
  --target main \
  --title "KaMSA Fantasy KL $TAG" \
  "$APK" "$APK.sha256"

echo "published $TAG"
