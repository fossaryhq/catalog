## Prepare the server

Use 64-bit Ubuntu 22.04+ or Debian 12+, Docker Engine, and Compose v2.24+. Allow 1 CPU core and 1 GB RAM minimum (2 GB recommended) for Umami and PostgreSQL together, plus disk for collected events. These are planning estimates, not a capacity benchmark.

```bash
mkdir -p ~/services/umami
cd ~/services/umami
# Copy every recipe file, including proxy/ and the scripts, here.
cp .env.example .env
chmod 600 .env
openssl rand -hex 32
openssl rand -hex 32
openssl rand -hex 32
```

Put the three different generated values in `APP_SECRET`, `TWO_FACTOR_ENCRYPTION_KEY`, and `UMAMI_DB_PASSWORD` (alphanumeric only, since it is interpolated into `DATABASE_URL`). The scripts source `.env` as trusted shell configuration. Use shell-safe values and protect it from other users.

| Parameter | Meaning |
| --- | --- |
| `UMAMI_VERSION` | Exact application tag, initially `3.5.1`, without `v`. |
| `UMAMI_PORT` | Loopback host port, default `3000`. |
| `APP_SECRET` | Random session secret; keep it with the backup. Changing it ends all sessions. |
| `TWO_FACTOR_ENCRYPTION_KEY` | Key encrypting TOTP secrets: exactly 64 hex digits, as `openssl rand -hex 32` prints them. With any other value Umami refuses to enable two-factor authentication. Losing it locks out users with 2FA enabled. |
| `UMAMI_DB_PASSWORD` | PostgreSQL password, alphanumeric only: `openssl rand -hex 32`. |
| `UMAMI_DB_NAME`, `UMAMI_DB_USER` | Database and role names; change only before the first start. |
| `UMAMI_DB_VOLUME` | Docker volume holding PostgreSQL data. |
| `TZ` | IANA time zone for reports, default `Etc/UTC`. |
| `UMAMI_BACKUP_DIR` | Optional backup directory; empty uses `backups/` beside the recipe. |

The `umami-database` named volume holds all of PostgreSQL under `/var/lib/postgresql/data`: accounts, websites, sessions and every collected event. Compose scopes it to the project; keep the project name stable. The database port is never published.

## Start and sign in

Keep the reverse proxy disabled. On the first start the container applies the PostgreSQL migrations and seeds one administrator:

```bash
docker compose config --quiet
docker compose pull
docker compose up -d --wait --wait-timeout 600
curl --fail http://127.0.0.1:3000/api/heartbeat
```

From your computer run `ssh -L 3000:127.0.0.1:3000 user@server`. Open `http://localhost:3000` and sign in as `admin` with password `umami`. Umami requires a new password at this first sign-in — change it immediately, then test the sign-out and sign-in once more. There are no other committed credentials, and self-registration is not offered. Additional users are created by an administrator in the dashboard. Only publish the proxy after the password change.

To start collecting: in the dashboard add each website (name and domain), then paste its tracker snippet into the site HTML:

```html
<script defer src="https://umami.example.com/script.js" data-website-id="…"></script>
```

The script is served from your Umami origin, so the public hostname must be the one browsers reach. There is no separate tracker host to publish.

## VPS

<!-- coverage:deployment-vps -->

Complete the password change through the tunnel first. Set DNS for `umami.example.com`, configure an HTTPS proxy, and recreate Umami (`docker compose up -d --wait`). Permit only SSH, HTTP, and HTTPS through the firewall. Keep port 3000 bound to loopback and store encrypted backups off-server.

## Trusted local network

<!-- coverage:deployment-lan -->

Use the SSH tunnel or an HTTPS proxy reachable from your trusted LAN/VPN. Keep the loopback binding when using a host proxy. The dashboard and the tracker script share one origin, so websites on the LAN must load `script.js` from the address people open in the browser. Do not expose the dashboard to untrusted networks.

## Domain and HTTPS

<!-- coverage:deployment-domain-https -->

Choose a sample in `proxy/`. Caddy obtains certificates; Nginx needs your certificate paths; Traefik needs the `websecure` entry point and `letsencrypt` resolver. These host-proxy samples forward to `127.0.0.1:3000`. A container proxy must share a network with Umami and use `umami:3000`; its loopback is not the host loopback.

Replace the example hostname everywhere, including the `data-website-id` snippets already installed on your websites if the origin changes. Forward `Host` and `X-Forwarded-Proto` correctly; an HTTPS origin uses secure cookies. Test sign-in over the final URL and confirm a page view from a real website reaches the dashboard. Do not publish the PostgreSQL port.

## Backup

<!-- coverage:backup -->

```bash
./backup.sh
```

The script stops Umami, dumps PostgreSQL with `pg_dump`, and archives the dump plus the active `.env` and Compose as `backups/umami-<timestamp>.tar` (mode `600`), then restarts Umami if it was running. Keep `APP_SECRET` and `TWO_FACTOR_ENCRYPTION_KEY` from that same `.env` with the archive: without them sessions end and TOTP secrets cannot be read.

Encrypt and copy this archive off-server. It contains accounts, sessions, website statistics and secrets. An export from the dashboard does not replace this backup.

## Restore

<!-- coverage:restore -->

**Restore replaces the database volume.** Use a trusted archive and the matching application version. On a fresh server, copy the recipe, inspect the archived `compose.yaml` and `configuration.env`, and recreate compatible active configuration first. Archived configuration is not activated automatically.

```bash
docker compose up -d --wait --wait-timeout 600
./restore.sh ./backups/umami-TIMESTAMP.tar
curl --fail http://127.0.0.1:3000/api/heartbeat
```

The script validates the archive members, creates a safety backup of the current state, replaces the volume, reloads the dump, and waits for health. If replacement fails, keep Umami stopped until you restore a verified archive. Sign in, open a known website, and check that statistics are present. The smoke test verifies recovery of a marker table and a website record after the volume was dropped; it does not prove recovery across versions.

## Update

<!-- coverage:update -->

1. Read the [release notes](https://github.com/umami-software/umami/releases) and create an off-server backup.
2. Change `UMAMI_VERSION` to the reviewed exact version (without `v`).
3. Run `docker compose pull`, then `docker compose up -d --wait --wait-timeout 600`. Check logs, sign-in, and a website's statistics.
4. Treat a PostgreSQL major-version change as a separate migration; do not point a new major version at an old data directory.

Database migrations run at container start. Never use `latest` as a deployment tag. A successful healthcheck alone does not prove that collected events survived; open the dashboard and compare recent statistics.

## Rollback

<!-- coverage:rollback -->

Do not run an older Umami on a migrated database.

1. Keep the pre-update archive and the matching recipe/configuration.
2. Restore the old exact application version in active Compose and `.env`; retain matching secrets. Pull that image.
3. Run `./restore.sh ./backups/umami-BEFORE-UPDATE.tar`, then verify sign-in and statistics. The script's safety backup archives the current (newer) state first; keep it until the rollback is verified.

## Stop and remove

<!-- coverage:removal -->

`docker compose down` keeps the volume. After verifying an encrypted off-server backup, `docker compose down --volumes` permanently removes the database with all statistics. Deleting the recipe directory also deletes local configuration and backups. Do not use global Docker pruning commands.

Sources: [getting started](https://umami.is/docs), [Docker installation](https://umami.is/docs/install), [environment variables](https://umami.is/docs/environment-variables), [release v3.5.1](https://github.com/umami-software/umami/releases/tag/v3.5.1).
