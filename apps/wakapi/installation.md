# Install Wakapi

<!-- coverage:installation -->
## Prepare the Linux server

Use 64-bit Ubuntu 22.04+ or Debian 12+ with Docker Engine and Docker Compose 2.24 or newer. Plan for 1 CPU core, 256 MB RAM (512 MB recommended), and 2 GB of disk plus room for heartbeat history.

```bash
mkdir -p ~/services/wakapi
cd ~/services/wakapi
# Copy all recipe files, including proxy/, backup.sh, and restore.sh here.
cp .env.example .env
chmod 600 .env
openssl rand -hex 32        # put the result in WAKAPI_PASSWORD_SALT
openssl rand -base64 32     # put the result in WAKAPI_COOKIE_KEY
```

Keep both generated values secret. `WAKAPI_PASSWORD_SALT` peppers stored passwords: changing it later breaks existing local logins. `WAKAPI_COOKIE_KEY` keeps sessions valid across restarts. Save both with your offline backup material.

| Parameter | Meaning |
| --- | --- |
| `WAKAPI_VERSION` | Exact Docker tag, initially `2.19.1`. |
| `WAKAPI_PORT` | Loopback host port, default `3000`. |
| `WAKAPI_PUBLIC_URL` | Canonical browser URL used in links and OIDC callbacks; use the external HTTPS URL behind a proxy. |
| `WAKAPI_PASSWORD_SALT` | Required password pepper; generate once with `openssl rand -hex 32`. |
| `WAKAPI_COOKIE_KEY` | Required base64 session key; generate once with `openssl rand -base64 32`. |
| `WAKAPI_ALLOW_SIGNUP` | Keep `false`; enable only for the brief first-account setup. |
| `WAKAPI_INSECURE_COOKIES` | `true` for direct `http://localhost` access; set `false` behind HTTPS. |
| `WAKAPI_LEADERBOARD_ENABLED` | Public leaderboard; disabled by default. |
| `WAKAPI_DATA_VOLUME` | Named volume holding the SQLite database at `/data/wakapi.db`. |
| `TZ` | IANA time zone for the container, default `Etc/UTC`. |
| `WAKAPI_BACKUP_DIR` | Optional absolute backup directory; empty uses `backups/` beside the recipe. |

The scripts source `.env` as trusted shell configuration; keep it private. The data volume contains the whole application state: accounts, API keys, heartbeats, summaries, and settings.

## Start and create the administrator

Create the first account through a short setup window. Set `WAKAPI_ALLOW_SIGNUP=true` in `.env`, then:

```bash
docker compose config --quiet
docker compose pull
docker compose up -d --wait --wait-timeout 300
curl --fail http://127.0.0.1:3000/api/health
```

The health endpoint answers `app=1` and `db=1` on two lines. From another computer, first run `ssh -L 3000:127.0.0.1:3000 user@server`, open `http://localhost:3000/signup`, and create the account. The username cannot contain spaces or be `current`; the password needs at least six characters. An email address is optional, but when supplied its domain must have an MX record. The first user is an administrator; there is no default account or password.

Close registration immediately afterwards by setting `WAKAPI_ALLOW_SIGNUP=false` and recreating the container:

```bash
docker compose up -d --wait --wait-timeout 300
```

A second signup attempt now answers HTTP 403. Sign in and copy the API key from the account menu or **Settings → API Keys**. Configure a WakaTime-compatible editor plugin with:

```ini
[settings]
api_url = http://localhost:3000/api
api_key = YOUR_API_KEY
```

Installations exposed on the internet use the HTTPS address and a trailing `/api` in `api_url`. The application API accepts `Authorization: Basic <base64(api_key)>`, without a colon or password, and also accepts `?api_key=` for API routes.

## VPS

<!-- coverage:deployment-vps -->

Complete account creation through the tunnel first. Set `WAKAPI_PUBLIC_URL=https://wakapi.example.com`, configure an HTTPS proxy, and allow only SSH and your intended HTTPS ports through the host firewall. Keep port 3000 bound to loopback. Encrypt backups and store a copy off the server.

## Trusted local network

<!-- coverage:deployment-lan -->

Use the SSH tunnel for personal access. For shared LAN access, put an HTTPS reverse proxy in front of the loopback port and set `WAKAPI_PUBLIC_URL` to the address users open. If you change the published address to a specific private IP, restrict it with the firewall and do not expose the plain-HTTP port widely. Keep registration closed after the first account.

## Domain and HTTPS

<!-- coverage:deployment-domain-https -->

Point your DNS name at the server and use one sample from `proxy/`: Caddy obtains certificates automatically, Nginx expects certificate paths, and Traefik uses the `websecure` entry point and `letsencrypt` resolver. The samples forward to `127.0.0.1:3000`; containerized proxies need a shared network and internal port 3000.

Set the external values before recreating the container:

```dotenv
WAKAPI_PUBLIC_URL=https://wakapi.example.com
WAKAPI_INSECURE_COOKIES=false
```

```bash
docker compose up -d --wait --wait-timeout 300
curl --fail https://wakapi.example.com/api/health
```

`WAKAPI_PUBLIC_URL` supplies link targets and OIDC callback addresses. Verify that an anonymous request to `/summary` redirects to the login page and a second signup returns 403.

## Backup

<!-- coverage:backup -->

```bash
./backup.sh
```

The script stops writers while it archives `/data`, the active `.env`, and the Compose file into one mode-600 archive at `backups/wakapi-<timestamp>.tar` (or `WAKAPI_BACKUP_DIR`). A running app is restarted; an already stopped app stays stopped. Encrypt the archive and copy it off the server: it contains accounts, API keys, coding history, and the deployment secrets. A CSV export of heartbeats is not a server backup.

## Restore

<!-- coverage:restore -->

**Restore replaces the entire `/data` volume.** Use only trusted archives and the matching application version. On a fresh host, copy the recipe and compare archived `configuration.env` and `compose.yaml` with the active files, especially `WAKAPI_PASSWORD_SALT` and `WAKAPI_COOKIE_KEY`. Archived configuration is not activated automatically.

```bash
docker compose up -d --wait --wait-timeout 300
./restore.sh ./backups/wakapi-TIMESTAMP.tar
curl --fail http://127.0.0.1:3000/api/health
```

The script validates the payload before replacement, creates a safety backup, stops the app, replaces the volume, and waits for health. An invalid or incomplete archive is rejected. Sign in, check that projects and heartbeats are present, and confirm that the stored API key still works. The amd64 smoke test removes the original volume before restoring and verifies those operations.

## Update

<!-- coverage:update -->

Read the [release notes](https://github.com/muety/wakapi/releases), create a backup, and copy it off the server. Set `WAKAPI_VERSION` to the reviewed exact tag, then:

```bash
docker compose pull
docker compose up -d --wait --wait-timeout 300
docker compose logs --tail=100 wakapi
```

Database migrations run at startup. Check the health endpoint, sign in, and send a test heartbeat after either a version change or a database migration. Never use `latest`; keep the previous archive and tag for rollback.

## Rollback

<!-- coverage:rollback -->

Do not start an older image on a migrated database. Keep the pre-update backup, stop the app, set `WAKAPI_VERSION` back to the previous exact tag, pull, and create the container without starting it on the new data:

```bash
docker compose stop wakapi
# Edit WAKAPI_VERSION to the previous exact tag; compare .env secrets with the backup notes.
docker compose pull wakapi
docker compose create wakapi
./restore.sh ./backups/wakapi-BEFORE-UPDATE.tar
```

The restore script creates a safety backup, replaces `/data` with the matching pre-update state, and starts the old image on that restored database. Verify login, the project list, and an API heartbeat.

## Stop and remove

<!-- coverage:removal -->

`docker compose down` removes containers and keeps the data volume. After verifying an encrypted off-server backup, `docker compose down --volumes` removes accounts, API keys, and coding history. Deleting the recipe directory also removes the local `.env` and backups.

Sources: [Wakapi README](https://github.com/muety/wakapi/blob/2.19.1/README.md), [configuration reference](https://github.com/muety/wakapi/blob/2.19.1/config.default.yml), [Dockerfile](https://github.com/muety/wakapi/blob/2.19.1/Dockerfile), [v2.19.1 release](https://github.com/muety/wakapi/releases/tag/2.19.1).
