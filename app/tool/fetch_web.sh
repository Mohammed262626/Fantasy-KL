#!/usr/bin/env bash
# Download the Flutter Web bundles built by CI (.github/workflows/web.yml) and
# deploy them. The server never runs the heavy dart2js compile.
#
#   ./tool/fetch_web.sh              # latest successful run → /srv/www/kamsa-web
#                                                         and /srv/www/kamsa-admin
#   ./tool/fetch_web.sh <run-id>     # a specific run
#   ./tool/fetch_web.sh --no-deploy  # just download into ./dist
#
# Needs the GitHub CLI (gh), authenticated.
set -euo pipefail
cd "$(dirname "$0")/.."

WEB_DEST="${WEB_DEST:-/srv/www/kamsa-web}"
ADMIN_DEST="${ADMIN_DEST:-/srv/www/kamsa-admin}"
DEPLOY=1
RUN_ID=""
for arg in "$@"; do
  case "$arg" in
    --no-deploy) DEPLOY=0 ;;
    *)           RUN_ID="$arg" ;;
  esac
done

if [ -z "$RUN_ID" ]; then
  RUN_ID="$(gh run list --workflow web.yml --status success --limit 1 \
    --json databaseId -q '.[0].databaseId' 2>/dev/null || true)"
fi
if [ -z "$RUN_ID" ] || [ "$RUN_ID" = "null" ]; then
  echo "no successful web.yml run found — start one with: gh workflow run web.yml" >&2
  exit 1
fi
echo "using web.yml run $RUN_ID"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
gh run download "$RUN_ID" -n kamsa-web   -D "$TMP/kamsa-web"
gh run download "$RUN_ID" -n kamsa-admin -D "$TMP/kamsa-admin"

# upload-artifact may or may not wrap the bundle in its own folder.
root_of() {
  if [ -f "$1/index.html" ]; then printf '%s' "$1"; return; fi
  local d; d="$(find "$1" -maxdepth 2 -name index.html -printf '%h\n' | head -1)"
  printf '%s' "${d:-$1}"
}

if [ "$DEPLOY" = "0" ]; then
  mkdir -p dist
  rm -rf dist/kamsa-web dist/kamsa-admin
  cp -a "$(root_of "$TMP/kamsa-web")" dist/kamsa-web
  cp -a "$(root_of "$TMP/kamsa-admin")" dist/kamsa-admin
  echo "downloaded to dist/kamsa-web and dist/kamsa-admin"
  exit 0
fi

deploy() { # $1=source  $2=dest  $3=tag
  local src="$1" dest="$2" tag="$3" keep="$TMP/keep-$3"
  mkdir -p "$dest" "$keep"
  # Keep the files the build does not produce across the --delete.
  for f in robots.txt .last_build_id; do
    [ -f "$dest/$f" ] && cp -a "$dest/$f" "$keep/$f"
  done
  rsync -a --delete "$src"/ "$dest"/
  for f in robots.txt .last_build_id; do
    [ -f "$keep/$f" ] && cp -a "$keep/$f" "$dest/$f"
  done
  echo "deployed $tag to $dest"
}

deploy "$(root_of "$TMP/kamsa-web")"   "$WEB_DEST"   web
deploy "$(root_of "$TMP/kamsa-admin")" "$ADMIN_DEST" admin
