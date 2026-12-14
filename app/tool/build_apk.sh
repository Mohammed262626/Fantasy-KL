#!/usr/bin/env bash
# Build the arm64 release APK for the *university* app.
#
#   ./tool/build_apk.sh fast [X.Y.Z]   # no R8, no icon tree-shaking (~2x faster)
#   ./tool/build_apk.sh full [X.Y.Z]   # shippable build (R8 + tree-shaken icons)
#
# The university app is the shipped product, so the entrypoint is always
# lib/uni_main.dart. `lib/main.dart` is the untouched KaMSA paper app.
#
# `fast` is for quick device testing only: the APK is larger and not
# Play-ready. A release must use `full` and pass the version (e.g. 2.6.0), which
# becomes versionName 2.6.0 / versionCode 2060.
#
# Forgetting a version leaves pubspec's own 1.9.0+24 in place: the APK then
# looks like a downgrade of the installed app and Android refuses to install it
# ("package is invalid").
set -euo pipefail
cd "$(dirname "$0")/.."

MODE="${1:-fast}"
VERSION="${2:-}"
ARGS=(--release --split-per-abi --target-platform android-arm64 -t lib/uni_main.dart)

case "$MODE" in
  fast)
    # Flutter's Gradle plugin reads the `shrink` project property; skipping R8
    # is the single biggest win on low-core machines.
    export ORG_GRADLE_PROJECT_shrink=false
    ARGS+=(--no-tree-shake-icons)
    ;;
  full) ;;
  *)
    echo "usage: $0 [fast|full] [X.Y.Z]" >&2
    exit 2
    ;;
esac

if [ -n "$VERSION" ]; then
  # The finished versionCode is the readable release number: 2.6.0 -> 2060
  # (X*1000 + Y*10 + Z), the same scheme every earlier university release used
  # (2.5.1 -> 2051, 2.5.2 -> 2052).
  #
  # Flutter rewrites it for split builds, though: versionCodeOverride =
  # abiVersionCode * 1000 + versionCode, and arm64-v8a's abiVersionCode is 2, so
  # 2000 is added on top. Pass the remainder so the result is the readable code
  # (for 2.6.0: 2060 - 2000 = 60 -> 2060).
  DESIRED="$(awk -F. '{ printf "%d", $1*1000 + $2*10 + $3 }' <<<"$VERSION")"
  BUILD_NUMBER="$((DESIRED - 2000))"
  if [ "$BUILD_NUMBER" -lt 1 ]; then
    echo "error: version $VERSION is below the arm64 ABI offset (2000)" >&2
    exit 2
  fi
  ARGS+=(--build-name="$VERSION" --build-number="$BUILD_NUMBER")
else
  echo "warning: no version given — the APK will carry pubspec's version" \
       "($(sed -n 's/^version: //p' pubspec.yaml)) and may not install." >&2
fi

start=$(date +%s)
flutter build apk "${ARGS[@]}" "${@:3}"
end=$(date +%s)
apk="build/app/outputs/flutter-apk/app-arm64-v8a-release.apk"
echo
echo "mode: $MODE | version: ${VERSION:-pubspec} | time: $((end - start))s"
[ -f "$apk" ] && ls -lh "$apk"
