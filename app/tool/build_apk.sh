#!/usr/bin/env bash
# Build the arm64 release APK.
#
#   ./tool/build_apk.sh fast   # default: no R8, no icon tree-shaking (~2x faster)
#   ./tool/build_apk.sh full   # shippable build (R8 + tree-shaken icons)
#
# `fast` is for quick device testing only: the APK is larger and not
# Play-ready. The full build is what release.yml runs on CI.
set -euo pipefail
cd "$(dirname "$0")/.."

MODE="${1:-fast}"
ARGS=(--release --split-per-abi --target-platform android-arm64)

case "$MODE" in
  fast)
    # Flutter's Gradle plugin reads the `shrink` project property; skipping R8
    # is the single biggest win on low-core machines.
    export ORG_GRADLE_PROJECT_shrink=false
    ARGS+=(--no-tree-shake-icons)
    ;;
  full) ;;
  *)
    echo "usage: $0 [fast|full]" >&2
    exit 2
    ;;
esac

start=$(date +%s)
flutter build apk "${ARGS[@]}" "${@:2}"
end=$(date +%s)
apk="build/app/outputs/flutter-apk/app-arm64-v8a-release.apk"
echo
echo "mode: $MODE | time: $((end - start))s"
[ -f "$apk" ] && ls -lh "$apk"