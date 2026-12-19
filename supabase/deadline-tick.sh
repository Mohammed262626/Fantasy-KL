#!/usr/bin/env bash
# KaMSA Fantasy — deadline push scan.
#
# Installed as a systemd timer (kamsa-deadline.timer, every 5 minutes). It does
# two things:
#   1. Opens the gameweek whose deadline has just passed (uni_advance_gameweeks),
#      so the next transfer window opens at the deadline instead of waiting for
#      the previous gameweek to be scored. The app also does this on load, so
#      this is the safety net when nobody is using the app.
#   2. Asks the push-send edge function to look at the next gameweek and fire
#      whichever reminder windows (24h / 1h before the deadline) have become due.
#      De-duplication lives server-side in app.push_marks, so running this often
#      is harmless.
#   3. Asks push-send to deliver the university in-app notifications (news,
#      messages, goals, red cards, results) that have not been pushed yet.
#      `pushed_at` makes a repeat run a no-op.
#
# The shared secret is read from the functions env file; the public HTTPS
# endpoint is fronted by Kong, same as publish-gameweek uses internally.
set -euo pipefail

ENV_FILE="${KAMSA_ENV_FILE:-/root/projects/Fantasy-KL/supabase/.env}"
URL="${KAMSA_FUNCTIONS_URL:-https://tkcxgnzqnwbzmodpnaeu.supabase.co/functions/v1}"
DB_CONTAINER="${KAMSA_DB_CONTAINER:-supabase_db_Fantasy-KL}"

# 1. open the gameweek whose deadline has passed (idempotent)
docker exec "$DB_CONTAINER" psql -U postgres -d postgres -q -tAc \
  "select public.uni_advance_gameweeks();" >/dev/null

# 2. deadline reminder push
SECRET="$(grep -E '^PUSH_SHARED_SECRET=' "$ENV_FILE" | cut -d= -f2- || true)"
if [ -z "$SECRET" ]; then
  echo "PUSH_SHARED_SECRET missing in $ENV_FILE" >&2
  exit 1
fi

curl -fsS -X POST "$URL/push-send" \
  -H 'Content-Type: application/json' \
  -H "x-kamsa-secret: $SECRET" \
  -d '{"kind":"deadline-scan"}'

# 3. university in-app notification pushes
curl -fsS -X POST "$URL/push-send" \
  -H 'Content-Type: application/json' \
  -H "x-kamsa-secret: $SECRET" \
  -d '{"kind":"uni-notify-scan"}'
