#!/usr/bin/env bash
# Build (and deploy) the university Flutter Web app.
#
#   ./tool/build_web.sh            # build + rsync to /srv/www/kamsa-web
#   ./tool/build_web.sh --no-deploy  # build only
#
# The browser cannot use the HTTP LAN address in `.env` (mixed content), so the
# Supabase endpoint is baked in with --dart-define, exactly like build_admin.sh.
# Defaults target the public HTTPS Supabase endpoint and the publishable key
# from the local .env.
set -euo pipefail
cd "$(dirname "$0")/.."

URL="${WEB_SUPABASE_URL:-https://tkcxgnzqnwbzmodpnaeu.supabase.co}"
KEY="${WEB_SUPABASE_KEY:-$(grep -E '^SUPABASE_PUBLISHABLE_KEY=' .env | cut -d= -f2-)}"
DEST="${WEB_DEST:-/srv/www/kamsa-web}"
DEPLOY=1
[ "${1:-}" = "--no-deploy" ] && DEPLOY=0

if [ -z "$KEY" ]; then
  echo "missing SUPABASE publishable key (set WEB_SUPABASE_KEY)" >&2
  exit 1
fi

flutter build web \
  --release \
  -t lib/web_main.dart \
  --base-href / \
  --dart-define=SUPABASE_URL="$URL" \
  --dart-define=SUPABASE_PUBLISHABLE_KEY="$KEY"

echo "built build/web for $URL"

if [ "$DEPLOY" = "1" ]; then
  mkdir -p "$DEST"
  # --delete keeps the serving dir exactly in sync with this build.
  rsync -a --delete build/web/ "$DEST/"
  echo "deployed to $DEST"
fi
