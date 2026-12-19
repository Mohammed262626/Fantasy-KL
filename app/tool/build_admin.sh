#!/usr/bin/env bash
# Build the standalone admin web app.
#
#   ADMIN_SUPABASE_URL=... ADMIN_SUPABASE_KEY=... ./tool/build_admin.sh
#
# Defaults to the public HTTPS Supabase endpoint (the web app cannot call the
# HTTP LAN address because of mixed-content blocking) and the publishable key
# from the local .env.
set -euo pipefail
cd "$(dirname "$0")/.."

URL="${ADMIN_SUPABASE_URL:-https://tkcxgnzqnwbzmodpnaeu.supabase.co}"
KEY="${ADMIN_SUPABASE_KEY:-$(grep -E '^SUPABASE_PUBLISHABLE_KEY=' .env | cut -d= -f2-)}"

if [ -z "$KEY" ]; then
  echo "missing SUPABASE publishable key (set ADMIN_SUPABASE_KEY)" >&2
  exit 1
fi

flutter build web \
  --release \
  -t lib/admin_main.dart \
  --base-href / \
  --dart-define=SUPABASE_URL="$URL" \
  --dart-define=SUPABASE_KEY="$KEY"

echo "built build/web for $URL"