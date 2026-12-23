# Install Grafana

<!-- coverage:installation -->
## Prepare the Linux server

Use 64-bit Ubuntu 22.04+ or Debian 12+ with Docker Engine and Docker Compose 2.24 or newer. Plan for 1 CPU core, 512 MB RAM (1 GB recommended) and 5 GB of disk for the image, database and plugins.

```bash
mkdir -p ~/services/grafana
cd ~/services/grafana
# Copy all recipe files, including proxy/, backup.sh, and restore.sh here.
cp .env.example .env
chmod 600 .env
openssl rand -hex 24        # put the result in GRAFANA_ADMIN_PASSWORD
openssl rand -hex 32        # put the result in GRAFANA_SECRET_KEY
```

| Parameter | Meaning |
| --- | --- |
| `GRAFANA_VERSION` | Exact Docker image tag, initially `13.4.1`. |
| `GRAFANA_PORT` | Loopback host port, default `3000`. |
| `GRAFANA_PUBLIC_URL` | Address people open in the browser, for example `https://grafana.example.com`. Grafana uses it as `root_url` for links and login redirects. |
| `GRAFANA_ADMIN_USER` | Username of the initial administrator, default `admin`. |
| `GRAFANA_ADMIN_PASSWORD` | Required. Password of the initial administrator, used only when the database is first created. |
| `GRAFANA_SECRET_KEY` | Required. Long random string used to encrypt stored data-source secrets; keep it with the database and backups. |
| `GRAFANA_DATA_VOLUME` | Named volume holding the SQLite database, plugins, provisioning files and other Grafana data under `/var/lib/grafana`. |
| `TZ` | IANA time zone for the container, default `Etc/UTC`. |
| `GRAFANA_BACKUP_DIR` | Optional absolute backup directory; empty uses `backups/` beside the recipe. |

The scripts source `.env` as trusted shell configuration; keep it private. The data volume holds the whole application state, including `grafana.db`. The secret key is in `.env` and is required to read encrypted data-source secrets stored in that database.

## Start and sign in

```bash
docker compose config --quiet
docker compose pull
docker compose up -d --wait --wait-timeout 300
curl --fail http://127.0.0.1:3000/api/health
```

The health endpoint answers a JSON document with `"database": "ok"` and the version, for example `{"database":"ok","version":"13.4.1","commit":"..."}`; the first start can take a few seconds while migrations run. From another computer, first run `ssh -L 3000:127.0.0.1:3000 user@server`, open `http://localhost:3000/` and sign in with the user and password from `.env`. The account is created on the first start with an empty database; restarting with new environment values does not change its password. Change it in the profile or reset it from the container:

```bash
printf '%s\n' 'NEW_LONG_PASSWORD' | docker compose exec -T grafana grafana cli admin reset-admin-password --password-from-stdin
```

There is no public sign-up and no anonymous access. Add a data source under **Connections → Data sources**; the recipe ships Grafana alone and has no Prometheus, database or other collector inside. To test a dashboard without external services, you can connect Prometheus or another supported source that the Grafana container can reach over the Docker network or a host address.

## VPS

<!-- coverage:deployment-vps -->

Sign in through the tunnel first and change the password. Set `GRAFANA_PUBLIC_URL=https://grafana.example.com`, configure an HTTPS proxy, and allow only SSH and your intended HTTPS ports through the host firewall. Keep port 3000 bound to loopback. Encrypt backups and store a copy off the server.

## Trusted local network

<!-- coverage:deployment-lan -->

Use the SSH tunnel for personal access. For shared LAN access, put an HTTPS reverse proxy in front of the loopback port and set `GRAFANA_PUBLIC_URL` to the address people open. If you change the published address to a specific private IP, restrict it with the firewall and do not expose the plain-HTTP port widely. Data sources are queried by the Grafana server, so plan its network reach deliberately.

## Domain and HTTPS

<!-- coverage:deployment-domain-https -->

Point your DNS name at the server and use one sample from `proxy/`: Caddy obtains certificates automatically, Nginx expects certificate paths, and Traefik uses the `websecure` entry point and `letsencrypt` resolver. The samples forward to `127.0.0.1:3000`; containerized proxies need a shared network and internal port 3000.

Set the external address before recreating the container:

```dotenv
GRAFANA_PUBLIC_URL=https://grafana.example.com
```

```bash
docker compose up -d --wait --wait-timeout 300
curl --fail https://grafana.example.com/api/health
```

Open the address, sign in, and confirm that the browser stays on the HTTPS host for links and login; a wrong `GRAFANA_PUBLIC_URL` shows up as redirects or links to the wrong address.

## Backup

<!-- coverage:backup -->

```bash
./backup.sh
```

The script stops Grafana while it archives the whole `/var/lib/grafana` volume, the active `.env` and the Compose file into one mode-600 archive at `backups/grafana-<timestamp>.tar` (or `GRAFANA_BACKUP_DIR`). A running app is restarted; an already stopped app stays stopped. Encrypt the archive and copy it off the server: it contains the database, dashboards, users, configured data sources, plugins, deployment secrets and the secret key. A dashboard export from the web interface is not a server backup.

## Restore

<!-- coverage:restore -->

**Restore replaces the entire data volume.** Use only trusted archives and the matching application version. On a fresh host, copy the recipe and compare the archived `configuration.env` and `compose.yaml` with the active files; archived configuration is not activated automatically.

```bash
docker compose up -d --wait --wait-timeout 300
./restore.sh ./backups/grafana-TIMESTAMP.tar
curl --fail http://127.0.0.1:3000/api/health
```

The script validates the payload before replacement, creates a safety backup, stops the app, replaces the volume and waits for health. An invalid or incomplete archive is rejected. Sign in, check that the dashboards, folders and data sources are present, and confirm that a data-source test still works with the matching `GRAFANA_SECRET_KEY`. Keep the same `GRAFANA_SECRET_KEY` in `.env` after restore, or encrypted data-source secrets cannot be read. The amd64 smoke test removes the original volume before restoring and verifies the administrator and a dashboard through the HTTP API.

## Update

<!-- coverage:update -->

Read the [release notes](https://github.com/grafana/grafana/releases) and the [upgrade guide](https://grafana.com/docs/grafana/v13.4.1/upgrade-guide/), create a backup and copy it off the server. Set `GRAFANA_VERSION` to the reviewed exact tag (the Docker tag has no leading `v`), then:

```bash
docker compose pull
docker compose up -d --wait --wait-timeout 300
docker compose logs --tail=100 grafana
```

Database migrations run at startup. Check the health endpoint, sign in and open a dashboard after a version change or migration. Never use `latest`; keep the previous archive and tag for rollback.

## Rollback

<!-- coverage:rollback -->

Do not start an older image on a migrated database. Keep the pre-update backup, stop the app, set `GRAFANA_VERSION` back to the previous exact tag, pull, and create the container without starting it on the new data:

```bash
docker compose stop grafana
# Edit GRAFANA_VERSION to the previous exact tag.
docker compose pull grafana
docker compose create grafana
./restore.sh ./backups/grafana-BEFORE-UPDATE.tar
```

The restore script creates a safety backup, replaces the data with the matching pre-update state, and starts the old image on that restored database. Verify login, a dashboard and a data-source test.

## Stop and remove

<!-- coverage:removal -->

`docker compose down` removes containers and keeps the data volume. After verifying an encrypted off-server backup, `docker compose down --volumes` removes the database, dashboards, users and plugins. Deleting the recipe directory also removes the local `.env` and backups.

Sources: [Grafana Docker installation](https://grafana.com/docs/grafana/v13.4.1/setup-grafana/installation/docker/), [configuration](https://grafana.com/docs/grafana/v13.4.1/setup-grafana/configure-grafana/), [back up Grafana](https://grafana.com/docs/grafana/v13.4.1/administration/back-up-grafana/), [upgrade guide](https://grafana.com/docs/grafana/v13.4.1/upgrade-guide/), [reset administrator password](https://grafana.com/docs/grafana/v13.4.1/administration/cli/#reset-admin-password), [release v13.4.1](https://github.com/grafana/grafana/releases/tag/v13.4.1).
