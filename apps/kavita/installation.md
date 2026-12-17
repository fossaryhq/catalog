# Install Kavita

<!-- coverage:installation -->
## Prepare the Linux server

Use 64-bit Ubuntu 22.04+ or Debian 12+ with Docker Engine and Docker Compose 2.24 or newer. Plan for 1 CPU core, 1 GB RAM (2 GB recommended), and at least 5 GB of disk plus room for your comics, manga, and books.

```bash
mkdir -p ~/services/kavita/library
cd ~/services/kavita
# Copy all recipe files, including proxy/, backup.sh, and restore.sh here.
cp .env.example .env
chmod 600 .env
```

Put your comics, manga, and books in subfolders of the directory named by `KAVITA_LIBRARY_PATH`. The default is `./library` beside the recipe, mounted read-only at `/library`. Use one subfolder per series or book when your files rely on folder names; Kavita reads file metadata such as `ComicInfo.xml` and EPUB metadata when present.

| Parameter | Meaning |
| --- | --- |
| `KAVITA_VERSION` | Exact Docker tag, initially `0.9.2.0` for upstream release `v0.9.2`. |
| `KAVITA_PORT` | Loopback host port, default `5000`. |
| `KAVITA_LIBRARY_PATH` | Host directory with media, mounted read-only at `/library`; default `./library`. |
| `KAVITA_CONFIG_VOLUME` | Named Docker volume for `/kavita/config`: SQLite database, `appsettings.json`, covers, and logs. |
| `TZ` | IANA time zone for the container, default `Etc/UTC`. |
| `KAVITA_BACKUP_DIR` | Optional absolute backup directory; empty uses `backups/` beside the recipe. |

The scripts source `.env` as trusted shell configuration; keep it private. The configuration volume contains the whole application state: accounts, password hashes, reading progress, settings, covers, and the JWT `TokenKey`.

## Start and create the administrator

```bash
docker compose config --quiet
docker compose pull
docker compose up -d --wait --wait-timeout 300
curl --fail http://127.0.0.1:5000/api/health
```

The health endpoint answers `Ok` with HTTP 200. From another computer, first run `ssh -L 5000:127.0.0.1:5000 user@server` and open `http://localhost:5000`. On a fresh installation Kavita redirects to the registration page: create the first account with a unique password of at least 12 characters. That first account is the administrator and there are no default credentials. Registration for additional public accounts closes as soon as the administrator exists; create further users with invitations in **Admin Dashboard → Users**.

Create a library in **Admin Dashboard → Libraries → Add Library**. Give it a name, choose its type (for example Manga, Comic (Flexible), or Book), select the file types, and pick a folder under `/library`. Use **Scan** if the first scan has not started. Add only folders you own or are allowed to read.

## VPS

<!-- coverage:deployment-vps -->

Complete administrator and library setup through the tunnel or before opening the firewall. Set `KAVITA_PORT` to a local port, configure an HTTPS proxy, and allow only SSH and your intended HTTPS ports through the host firewall. Keep port 5000 bound to loopback. Encrypt backups and store a copy off the server.

## Trusted local network

<!-- coverage:deployment-lan -->

Use the SSH tunnel for personal access. For shared LAN access, put an HTTPS reverse proxy in front of the loopback port, or publish a specific private IP only if the network is trusted and the firewall restricts it. Do not expose plain HTTP widely. Keep the first-run registration window on loopback and create additional accounts with invitations.

## Domain and HTTPS

<!-- coverage:deployment-domain-https -->

Point your DNS name at the server and use one sample from `proxy/`: Caddy obtains certificates automatically, Nginx expects certificate paths, and Traefik uses the `websecure` entry point and `letsencrypt` resolver. The samples forward to `127.0.0.1:5000`; containerized proxies need a shared network and internal port 5000. The Nginx sample keeps WebSocket upgrades and a longer read timeout for readers.

```bash
docker compose up -d --wait --wait-timeout 300
curl --fail https://kavita.example.com/api/health
```

Verify that an anonymous request to `/home` redirects to the login page. The proxy only provides TLS; it does not authenticate users. If you enable OIDC later, use the external URL in the OIDC provider and configure it in **Admin Dashboard → OpenID Connect**.

## Backup

<!-- coverage:backup -->

```bash
./backup.sh
```

The script stops the writer while it archives the complete `/kavita/config` volume, the active `.env`, and the Compose file into one mode-600 archive at `backups/kavita-<timestamp>.tar` (or `KAVITA_BACKUP_DIR`). A running app is restarted; an already stopped app stays stopped. Encrypt the archive and copy it off the server: it contains accounts, password hashes, reading history, covers, settings, the SQLite database, and the JWT `TokenKey`. The built-in **Backup DB** task in the admin dashboard only saves a database zip inside the config volume; it is not a substitute for an off-server backup.

## Restore

<!-- coverage:restore -->

**Restore replaces the entire `/kavita/config` volume.** Use only trusted archives and the matching application version. On a fresh host, copy the recipe and compare archived `configuration.env` and `compose.yaml` with the active files; archived configuration is not activated automatically. Keep the restored `appsettings.json` TokenKey, which is inside the data archive.

```bash
docker compose up -d --wait --wait-timeout 300
./restore.sh ./backups/kavita-TIMESTAMP.tar
curl --fail http://127.0.0.1:5000/api/health
```

The script validates the payload before replacement, creates a safety backup, stops the app, replaces the volume, and waits for health. An invalid or incomplete archive is rejected. Sign in, check that libraries and series are present, and confirm reading progress. The amd64 smoke test removes the original volume before restoring and verifies that the admin, library, and scanned series survive.

## Update

<!-- coverage:update -->

Read the [release notes](https://github.com/Kareadita/Kavita/releases), create a backup, and copy it off the server. Check the exact Docker Hub tag for the release: upstream release `v0.9.2` is published as `0.9.2.0`. Set `KAVITA_VERSION` to the reviewed tag, then:

```bash
docker compose pull
docker compose up -d --wait --wait-timeout 300
docker compose logs --tail=100 kavita
```

Database migrations run at startup. Check the health endpoint, sign in, open a series, and scan a library after either a version change or a migration. Upstream warns that Kavita is beta until 1.0.0 and data loss can occur; never use `latest`, and keep the previous archive and tag for rollback.

## Rollback

<!-- coverage:rollback -->

Do not start an older image on a migrated database. Keep the pre-update backup, stop the app, set `KAVITA_VERSION` back to the previous exact tag, pull, and create the container without starting it on the new data:

```bash
docker compose stop kavita
# Edit KAVITA_VERSION to the previous exact tag.
docker compose pull kavita
docker compose create kavita
./restore.sh ./backups/kavita-BEFORE-UPDATE.tar
```

The restore script creates a safety backup, replaces `/kavita/config` with the matching pre-update state, and starts the old image on that restored database. Verify login, libraries, covers, and reading progress.

## Stop and remove

<!-- coverage:removal -->

`docker compose down` removes the container and keeps the data volume and your media directory. After verifying an encrypted off-server backup, `docker compose down --volumes` removes accounts, settings, and reading history. Deleting the recipe directory also removes the local `.env` and backups; your host media directory is separate and is not deleted by Compose.

Sources: [Kavita wiki](https://wiki.kavitareader.com/), [Docker Hub image](https://wiki.kavitareader.com/installation/docker/dockerhub/), [updating Docker](https://wiki.kavitareader.com/installation/updating/updating-docker/), [backup and restore FAQ](https://wiki.kavitareader.com/troubleshooting/faq/), [libraries](https://wiki.kavitareader.com/guides/admin-settings/libraries/), [v0.9.2 release](https://github.com/Kareadita/Kavita/releases/tag/v0.9.2).
