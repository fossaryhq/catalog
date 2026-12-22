# Install linkding

<!-- coverage:installation -->
## Prepare the Linux server

Use 64-bit Ubuntu 22.04+ or Debian 12+ with Docker Engine and Docker Compose 2.24 or newer. Plan for 1 CPU core, 256 MB RAM (512 MB recommended) and 2 GB of disk plus room for previews and favicons.

```bash
mkdir -p ~/services/linkding
cd ~/services/linkding
# Copy all recipe files, including proxy/, backup.sh, and restore.sh here.
cp .env.example .env
chmod 600 .env
openssl rand -hex 24        # put the result in LINKDING_SUPERUSER_PASSWORD
```

| Parameter | Meaning |
| --- | --- |
| `LINKDING_VERSION` | Exact Docker tag, initially `1.47.0`. |
| `LINKDING_PORT` | Loopback host port, default `9090`. |
| `LINKDING_PUBLIC_URL` | Address people open in the browser, for example `https://links.example.com`. linkding trusts it for form posts; a mismatch makes login answer 403. |
| `LINKDING_SUPERUSER_NAME` | Username of the first administrator, default `admin`. |
| `LINKDING_SUPERUSER_PASSWORD` | Required. Password of the first administrator, used only when no user with that name exists; this is checked at every start. |
| `LINKDING_DATA_VOLUME` | Named volume holding the SQLite database, favicons, previews and the session signing key. |
| `TZ` | IANA time zone for the container, default `Etc/UTC`. |
| `LINKDING_BACKUP_DIR` | Optional absolute backup directory; empty uses `backups/` beside the recipe. |

The scripts source `.env` as trusted shell configuration; keep it private. The data volume holds the whole application state, including `secretkey.txt`, which signs sessions.

## Start and sign in

```bash
docker compose config --quiet
docker compose pull
docker compose up -d --wait --wait-timeout 300
curl --fail http://127.0.0.1:9090/health
```

The health endpoint answers `{"version": "1.47.0", "status": "healthy"}`. From another computer, first run `ssh -L 9090:127.0.0.1:9090 user@server`, open `http://localhost:9090/` and sign in with the name and password from `.env`; with `LINKDING_PUBLIC_URL` left at `http://localhost:9090` the tunnel works as is. There is no default account and no public registration. Change the password under **Settings → General → Change password**; the value in `.env` is then ignored, but linkding re-checks the user name at every start, so do not rename or delete that user without also changing `LINKDING_SUPERUSER_NAME`, or the next restart creates `admin` again with the old password.

Add more people in the admin area (`/admin` → **Users**), or from the command line:

```bash
docker compose exec linkding python manage.py createsuperuser --username=anna --email=anna@example.com
```

Create an API token under **Settings → Integrations** and install the official browser extension for [Firefox](https://addons.mozilla.org/firefox/addon/linkding-extension/) or [Chrome](https://chrome.google.com/webstore/detail/linkding-extension/beakmhbijpdhipnjhnclmhgjlddhidpe), pointing it at the server address and the token. The API takes `Authorization: Token <token>`.

## VPS

<!-- coverage:deployment-vps -->

Sign in through the tunnel first and change the password. Set `LINKDING_PUBLIC_URL=https://links.example.com`, configure an HTTPS proxy, and allow only SSH and your intended HTTPS ports through the host firewall. Keep port 9090 bound to loopback. Encrypt backups and store a copy off the server.

## Trusted local network

<!-- coverage:deployment-lan -->

Use the SSH tunnel for personal access. For shared LAN access, put an HTTPS reverse proxy in front of the loopback port and set `LINKDING_PUBLIC_URL` to the address people open. If you change the published address to a specific private IP, restrict it with the firewall and do not expose the plain-HTTP port widely. linkding refuses to save bookmarks that point at internal addresses; to bookmark LAN pages, allow chosen hosts with the upstream `LD_ALLOWED_INTERNAL_HOSTS` option, which the recipe leaves unset.

## Domain and HTTPS

<!-- coverage:deployment-domain-https -->

Point your DNS name at the server and use one sample from `proxy/`: Caddy obtains certificates automatically, Nginx expects certificate paths, and Traefik uses the `websecure` entry point and `letsencrypt` resolver. The samples forward to `127.0.0.1:9090`; containerized proxies need a shared network and internal port 9090.

Set the external address before recreating the container:

```dotenv
LINKDING_PUBLIC_URL=https://links.example.com
```

```bash
docker compose up -d --wait --wait-timeout 300
curl --fail https://links.example.com/health
```

Open the address, sign in, and confirm that saving a bookmark works: a wrong `LINKDING_PUBLIC_URL` shows up as a 403 on every form.

## Backup

<!-- coverage:backup -->

```bash
./backup.sh
```

The script stops linkding while it archives the whole `/etc/linkding/data` volume, the active `.env` and the Compose file into one mode-600 archive at `backups/linkding-<timestamp>.tar` (or `LINKDING_BACKUP_DIR`). A running app is restarted; an already stopped app stays stopped. Encrypt the archive and copy it off the server: it contains every bookmark and note, API tokens and the deployment secrets. A bookmark export from **Settings → General** is not a server backup.

## Restore

<!-- coverage:restore -->

**Restore replaces the entire data volume.** Use only trusted archives and the matching application version. On a fresh host, copy the recipe and compare the archived `configuration.env` and `compose.yaml` with the active files; archived configuration is not activated automatically.

```bash
docker compose up -d --wait --wait-timeout 300
./restore.sh ./backups/linkding-TIMESTAMP.tar
curl --fail http://127.0.0.1:9090/health
```

The script validates the payload before replacement, creates a safety backup, stops the app, replaces the volume and waits for health. An invalid or incomplete archive is rejected. Sign in, check that bookmarks, tags and notes are present, and confirm that an API token still works. The amd64 smoke test removes the original volume before restoring and verifies a bookmark, its tags and notes, and the administrator login.

## Update

<!-- coverage:update -->

Read the [release notes](https://github.com/sissbruecker/linkding/releases), create a backup and copy it off the server. Set `LINKDING_VERSION` to the reviewed exact tag (the Docker tag has no leading `v`), then:

```bash
docker compose pull
docker compose up -d --wait --wait-timeout 300
docker compose logs --tail=100 linkding
```

Database migrations run at startup. Check the health endpoint, sign in and save a test bookmark after either a version change or a database migration. Never use `latest`; keep the previous archive and tag for rollback.

## Rollback

<!-- coverage:rollback -->

Do not start an older image on a migrated database. Keep the pre-update backup, stop the app, set `LINKDING_VERSION` back to the previous exact tag, pull, and create the container without starting it on the new data:

```bash
docker compose stop linkding
# Edit LINKDING_VERSION to the previous exact tag.
docker compose pull linkding
docker compose create linkding
./restore.sh ./backups/linkding-BEFORE-UPDATE.tar
```

The restore script creates a safety backup, replaces the data with the matching pre-update state, and starts the old image on that restored database. Verify login, the bookmark list and an API call.

## Stop and remove

<!-- coverage:removal -->

`docker compose down` removes containers and keeps the data volume. After verifying an encrypted off-server backup, `docker compose down --volumes` removes every bookmark, note and token. Deleting the recipe directory also removes the local `.env` and backups.

Sources: [linkding installation](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/installation.md), [options](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/options.md), [backups](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/backups.md), [admin](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/admin.md), [API](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/api.md), [browser extension](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/browser-extension.md), [v1.47.0 release](https://github.com/sissbruecker/linkding/releases/tag/v1.47.0).
