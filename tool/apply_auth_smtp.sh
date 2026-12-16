#!/usr/bin/env bash
# Point Supabase Auth (GoTrue) at Gmail SMTP and rewrite the auth e-mail links
# to the public endpoint — WITHOUT restarting the whole local stack.
#
# Why not `supabase start`: this box is 1 vCPU / 3.3 GB and the stack runs a
# reduced set of services. A plain `supabase start` would try to bring up
# studio / analytics / vector / storage and can OOM. This script recreates ONLY
# the auth container, preserving every other setting it already had.
#
# Credentials come from supabase/.env (mode 600, gitignored):
#   SMTP_USER=you@gmail.com
#   SMTP_PASS=the16charapppassword      # Google App Password (2FA must be on)
#
# Override the public URLs if the host ever changes:
#   PUBLIC_AUTH_URL=... SITE_URL=... ./tool/apply_auth_smtp.sh
#   ALLOW_URLS="https://a/app/,https://a/app/**" MAILER_HOSTS="a,b" ./tool/apply_auth_smtp.sh
#
# The reset e-mail body is an Arabic template hosted on this box's Caddy root
# (supabase/templates/recovery.html -> /srv/www/kamsa-email/recovery.html) and
# fetched by GoTrue over HTTP. Override the base with TEMPLATES_BASE_URL=...
set -euo pipefail
cd "$(dirname "$0")/.."   # repo root

ENV_FILE="supabase/.env"
CONTAINER="supabase_auth_Fantasy-KL"
PUBLIC_AUTH="${PUBLIC_AUTH_URL:-https://supabase.162.35.15.216.nip.io/auth/v1}"
# Primary app is the GitHub Pages build; the server copy is the fallback.
SITE="${SITE_URL:-https://mohammed262626.github.io/Fantasy-KL/app/}"
FALLBACK="${FALLBACK_URL:-https://kamsa.162.35.15.216.nip.io}"
SITE_BARE="${SITE%/}"
# Comma separated URLs Auth is allowed to redirect to after a recovery link.
ALLOW="${ALLOW_URLS:-$SITE_BARE,$SITE_BARE/,$SITE_BARE/**,$FALLBACK,$FALLBACK/**}"
# Hosts (no scheme) permitted inside e-mail links.
MAILER_HOSTS="${MAILER_HOSTS:-$(printf '%s\n%s\n' "$SITE" "$FALLBACK" | sed -E 's#^https?://([^/]+).*#\1#' | paste -sd, -)}"
# Where the branded e-mail templates are served from (Caddy root on this box).
TEMPLATES_BASE="${TEMPLATES_BASE_URL:-https://kamsa.162.35.15.216.nip.io/kamsa-email}"
TEMPLATES_DIR="${TEMPLATES_DIR:-/srv/www/kamsa-email}"

get_env() { grep -E "^$1=" "$ENV_FILE" | tail -1 | cut -d= -f2-; }
SMTP_USER="$(get_env SMTP_USER)"
# Google shows the app password as 4 groups of 4; strip any spaces.
SMTP_PASS="$(get_env SMTP_PASS | tr -d '[:space:]')"
if [ -z "$SMTP_USER" ] || [ -z "$SMTP_PASS" ]; then
  echo "set SMTP_USER and SMTP_PASS in $ENV_FILE first" >&2
  exit 1
fi

# 1. Snapshot the current env, dropping exactly the keys we are about to set
#    (everything else — JWT secret, DB URL, OAuth, SMTP_MAX_FREQUENCY… — is
#    preserved untouched).
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT
docker inspect "$CONTAINER" --format '{{range .Config.Env}}{{println .}}{{end}}' \
  | grep -vE '^(GOTRUE_SMTP_(HOST|PORT|USER|PASS|ADMIN_EMAIL|SENDER_NAME)=|GOTRUE_SITE_URL=|GOTRUE_URI_ALLOW_LIST=|API_EXTERNAL_URL=|GOTRUE_MAILER_EXTERNAL_HOSTS=|GOTRUE_MAILER_URLPATHS_|GOTRUE_MAILER_SUBJECTS_|GOTRUE_MAILER_TEMPLATES_)' \
  > "$TMP"

cat >> "$TMP" <<EOF
API_EXTERNAL_URL=$PUBLIC_AUTH
GOTRUE_MAILER_EXTERNAL_HOSTS=$MAILER_HOSTS
GOTRUE_SMTP_HOST=smtp.gmail.com
GOTRUE_SMTP_PORT=587
GOTRUE_SMTP_USER=$SMTP_USER
GOTRUE_SMTP_PASS=$SMTP_PASS
GOTRUE_SMTP_ADMIN_EMAIL=$SMTP_USER
GOTRUE_SMTP_SENDER_NAME=KaMSA Fantasy KL
GOTRUE_SITE_URL=$SITE
GOTRUE_URI_ALLOW_LIST=$ALLOW
GOTRUE_MAILER_URLPATHS_RECOVERY=$PUBLIC_AUTH/verify
GOTRUE_MAILER_URLPATHS_CONFIRMATION=$PUBLIC_AUTH/verify
GOTRUE_MAILER_URLPATHS_INVITE=$PUBLIC_AUTH/verify
GOTRUE_MAILER_URLPATHS_EMAIL_CHANGE=$PUBLIC_AUTH/verify
GOTRUE_MAILER_TEMPLATES_RECOVERY=$TEMPLATES_BASE/recovery.html
GOTRUE_MAILER_SUBJECTS_RECOVERY=KaMSA Fantasy KL — إعادة تعيين كلمة المرور
EOF

# 2. Publish the branded e-mail templates on this box's Caddy root so GoTrue can
#    fetch them over HTTP (GOTRUE_MAILER_TEMPLATES_RECOVERY). Skipped when the
#    web root is absent (e.g. running the script off-server).
if [ -d "$(dirname "$TEMPLATES_DIR")" ]; then
  mkdir -p "$TEMPLATES_DIR"
  cp supabase/templates/recovery.html "$TEMPLATES_DIR/recovery.html"
  chmod 644 "$TEMPLATES_DIR/recovery.html"
  echo "published e-mail template -> $TEMPLATES_DIR/recovery.html"
fi

# 3. Recreate only the auth container: same image, network, labels and policy.
IMAGE="$(docker inspect "$CONTAINER" --format '{{.Config.Image}}')"
NETWORK="$(docker inspect "$CONTAINER" --format '{{range $k,$v := .NetworkSettings.Networks}}{{$k}}{{end}}')"
docker stop "$CONTAINER" >/dev/null
docker rm "$CONTAINER" >/dev/null
docker run -d --name "$CONTAINER" \
  --network "$NETWORK" --network-alias auth \
  --restart unless-stopped \
  --add-host host.docker.internal:host-gateway \
  --health-cmd "wget --no-verbose --tries=1 --spider http://127.0.0.1:9999/health" \
  --health-interval 10s \
  --health-timeout 2s \
  --health-start-period 10s \
  --health-start-interval 1s \
  --health-retries 3 \
  --label com.docker.compose.project=Fantasy-KL \
  --label com.supabase.cli.project=Fantasy-KL \
  --label "com.supabase.cli.workdir=$(pwd)" \
  --env-file "$TMP" \
  "$IMAGE" >/dev/null

# 4. Wait for the container healthcheck (wget http://127.0.0.1:9999/health).
for _ in $(seq 1 30); do
  st="$(docker inspect "$CONTAINER" --format '{{.State.Health.Status}}' 2>/dev/null || echo none)"
  if [ "$st" = "healthy" ]; then
    echo "auth recreated with Gmail SMTP ($SMTP_USER); links -> $PUBLIC_AUTH/verify"
    echo "recovery e-mail -> $TEMPLATES_BASE/recovery.html"
    exit 0
  fi
  sleep 2
done
echo "warning: $CONTAINER did not report healthy in time" >&2
docker logs --tail 30 "$CONTAINER" >&2
exit 1
