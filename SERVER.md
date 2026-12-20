# SERVER.md — Server runbook (KaMSA Fantasy KL)

Operational instructions for the VPS that serves the web apps, admin panel, and
the (now secondary) self-hosted Supabase stack. No secrets/passwords are stored
in this file.

## Quick facts

| Item | Value |
|---|---|
| IP | `51.91.124.82` |
| Hostname | `vps-54f52a06` |
| OS | Debian 13 |
| CPU / RAM | 2 vCPU / 3.7 GB + 4 GB swap (`/swapfile`, `vm.swappiness=10`) |
| Timezone | `Africa/Tripoli` (EET, UTC+2) — `timedatectl set-timezone Africa/Tripoli` |
| SSH | `ssh -i /root/.ssh/deploy_ed25519 root@51.91.124.82` |
| Repo on server | `/root/projects/Fantasy-KL` |
| Web root | `/srv/www` |
| Caddy config | `/srv/caddy/Caddyfile` |

## What runs here

### Docker containers

| Container | Purpose | Public port |
|---|---|---|
| `caddy-caddy-1` | Reverse proxy + TLS (nip.io) | 80, 443 |
| `portainer` | Docker UI | 9443 (https), 9444 (http→8000) |
| `dev-site-1` | Dev site | 4321 |
| `supabase_*_Fantasy-KL` (db, kong, auth, rest, realtime, storage, pg_meta, edge_runtime) | Self-hosted Supabase (rollback / legacy source) | 54321 (Kong), 54322 (Postgres) |

Supabase containers are `restart=unless-stopped`. Volumes kept:
`supabase_db_Fantasy-KL`, `supabase_edge_runtime_Fantasy-KL`, `supabase_storage_Fantasy-KL`.

### Caddy sites (`/srv/caddy/Caddyfile`)

| Host | Upstream / root |
|---|---|
| `51.91.124.82.nip.io` | `/srv/www` (landing + static tools) |
| `supabase.51.91.124.82.nip.io` | `127.0.0.1:54321` |
| `portainer.51.91.124.82.nip.io` | `https://127.0.0.1:9443` (TLS verify off) |
| `kamsa.51.91.124.82.nip.io` | `/srv/www/kamsa-web` (university web app) |
| `kamsa-admin.51.91.124.82.nip.io` | `/srv/www/kamsa-admin` (admin web app) |

### systemd units

| Unit | Status | Notes |
|---|---|---|
| `docker.service` | enabled, running | |
| `kamsa-functions.service` | enabled=**disabled**, active (manually started) | `supabase functions serve` for the self-hosted stack (latest-release proxy etc.) |
| `kamsa-deadline.timer` | disabled, inactive | Old self-hosted deadline-tick timer (superseded by hosted pg_cron) |

## Data: where the truth lives

**Hosted Supabase project `KPL`** — authoritative since 2026-12-19.
- URL: `https://tkcxgnzqnwbzmodpnaeu.supabase.co`
- Region `eu-west-3`, Postgres 17.12, **Free plan** (pauses after 7 days idle; no email-template editing).
- Auth config: `site_url` GitHub Pages, redirects, `mailer_autoconfirm`, `disable_signup`, `jwt_exp=3600`.
- Edge functions deployed: `latest-release`, `publish-gameweek`, `push-send` (secrets set in dashboard/API).
- Deadline tick: **pg_cron** on hosted — extension `pg_cron` + `pg_net`, function `app.deadline_tick()`, job `kamsa-deadline-tick` every 5 min (`*/5 * * * *`). It runs `public.uni_advance_gameweeks()` then POSTs `push-send` (`deadline-scan`, `uni-notify-scan`) with `x-kamsa-secret`.
- Verify: `select jobname, schedule, active from cron.job;` and `select * from cron.job_run_details order by start_time desc limit 5;`

The old self-hosted stack (`supabase_*_Fantasy-KL`) is **only** a rollback/backup source.
Backups/dumps: `/root/migration/hosted/` (also `/tmp/opencode/hosted/` on the old box).

## Start / stop the self-hosted stack

```bash
# Stop (keeps volumes)
docker stop $(docker ps -q --filter name=supabase_.*_Fantasy-KL)
systemctl stop kamsa-functions.service kamsa-deadline.timer

# Start again (rollback)
docker start supabase_db_Fantasy-KL supabase_kong_Fantasy-KL supabase_auth_Fantasy-KL \
  supabase_rest_Fantasy-KL supabase_realtime_Fantasy-KL supabase_storage_Fantasy-KL \
  supabase_pg_meta_Fantasy-KL supabase_edge_runtime_Fantasy-KL
systemctl start kamsa-functions.service
```

**DANGER:** never run `supabase stop --no-backup` (deletes volumes). Do not run
`supabase start` while `kamsa-functions.service` owns an `edge_runtime` container.

## Build & deploy

Heavy builds run on **GitHub Actions** (never on this server — it only has 2 vCPU and OOMs):

```bash
gh workflow run android.yml -f version=2.6.x -f mode=full -f publish=true
gh workflow run web.yml
```

Pull the web/admin builds to this server (fallback hosting):

```bash
cd /root/projects/Fantasy-KL/app
./tool/fetch_web.sh        # downloads kamsa-web + kamsa-admin artifacts into /srv/www
```

Published URLs:
- Web: `https://kamsa.51.91.124.82.nip.io` and GitHub Pages (`/Fantasy-KL/app/`)
- Admin: `https://kamsa-admin.51.91.124.82.nip.io` and GitHub Pages (`/Fantasy-KL/admin/`)

## Security / exposure (current state — review)

- **No host firewall:** `ufw` is absent and `iptables` INPUT policy is `ACCEPT` (only Docker chains exist). Docker publishes bound ports on `0.0.0.0`.
- **Public listeners:** 22 (SSH), 80/443 (Caddy), 4321 (dev-site), 9443/9444 (Portainer), **54321 (Kong), 54322 (Postgres)**.
- **SSH:** `PermitRootLogin yes`, `PasswordAuthentication yes`; `fail2ban` not installed.
- Recommended hardening: install `fail2ban`; restrict 54321/54322 to localhost or firewall them; disable password SSH once keys are confirmed; put `dev-site` behind Caddy or remove its public port; rotate the root password if it was shared.

## Troubleshooting

- **OOM / slowness:** check `free -h`; swap is 4 GB at `/swapfile` (in `/etc/fstab`, `vm.swappiness=10`). Only one heavy build at a time.
- **Containers:** `docker ps -a`; logs `docker logs --tail 100 <name>`.
- **Caddy:** `docker restart caddy-caddy-1`; config `/srv/caddy/Caddyfile`.
- **Time:** both VPS and hosted Supabase are UTC-backed; VPS display is `Africa/Tripoli`. Gameweek `deadline` values are stored as UTC timestamps.

## Secrets (not in git)

- `/root/projects/Fantasy-KL/supabase/.env` (mode 600): `FCM_SERVICE_ACCOUNT`, `SMTP_USER`, `SMTP_PASS`, `PUSH_SHARED_SECRET`, `GITHUB_TOKEN`.
- `/root/projects/Fantasy-KL/app/.env` (mode 600, gitignored): local dev Supabase URL/key (stale after cutover).
- GitHub repo secrets: `DEBUG_KEYSTORE_BASE64`, `APP_ENV`, `SUPABASE_PUBLISHABLE_KEY`.
- Hosted Supabase edge-function secrets are managed in the hosted project, not here.
