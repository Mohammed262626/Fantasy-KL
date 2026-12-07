#!/usr/bin/env bash
# KaMSA Fantasy — deadline push scan.
#
# Installed as a systemd timer (kamsa-deadline.timer, every 15 minutes). It asks
# the push-send edge function to look at the next gameweek and fire whichever
# reminder windows (24h / 1h before the deadline) have become due. De-duplication
# lives server-side in app.push_marks, so running this often is harmless.
#
# The shared secret is read from the functions env file; the public HTTPS
# endpoint is fronted by Kong, same as publish-gameweek uses internally.
set -euo pipefail

ENV_FILE="${KAMSA_ENV_FILE:-/root/projects/Fantasy-KL/supabase/.env}"
URL="${KAMSA_FUNCTIONS_URL:-https://supabase.162.35.15.216.nip.io/functions/v1}"

SECRET="$(grep -E '^PUSH_SHARED_SECRET=' "$ENV_FILE" | cut -d= -f2- || true)"
if [ -z "$SECRET" ]; then
  echo "PUSH_SHARED_SECRET missing in $ENV_FILE" >&2
  exit 1
fi

curl -fsS -X POST "$URL/push-send" \
  -H 'Content-Type: application/json' \
  -H "x-kamsa-secret: $SECRET" \
  -d '{"kind":"deadline-scan"}'
