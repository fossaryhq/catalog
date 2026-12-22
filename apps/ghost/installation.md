# Installing Ghost

This guide installs Ghost 6.85.0 with MySQL 8.0.46 using Docker Compose. It assumes Ubuntu 22.04/24.04 or Debian 12/13 with Docker Engine and the Compose plugin 2.24 or newer. Check the official [configuration reference](https://docs.ghost.org/config/) and [Docker notes](https://docs.ghost.org/install/docker/) when you change options beyond this recipe.

## Prepare the server

1. Install Docker Engine and the Compose plugin from the official Docker instructions for your distribution.
2. Confirm the versions with `docker --version` and `docker compose version`.
3. Copy this recipe directory to the server and create `.env` from `.env.example`:

   ```bash
   cp .env.example .env
   chmod 600 .env
   ```

4. Generate alphanumeric passwords for MySQL, then set them in `.env`:

   ```bash
   openssl rand -hex 32
   openssl rand -hex 32
   ```

## Configuration

Every variable in `.env.example`:

| Variable | Purpose |
|---|---|
| `GHOST_VERSION` | Official Ghost image tag. Keep it pinned to `6.85.0` until you plan an update. |
| `GHOST_PORT` | Host port bound to `127.0.0.1` for Ghost. Default `2368`. |
| `GHOST_URL` | Public base URL used in links, API responses and admin sign-in. Use the final `https://` domain before exposing the site. |
| `GHOST_DB_PASSWORD` | Password of the `ghost` MySQL user. Use letters and digits only, for example from `openssl rand -hex 32`. |
| `GHOST_DB_ROOT_PASSWORD` | Password of the MySQL `root` user. Letters and digits only. |
| `GHOST_DB_NAME` | MySQL database name. Default `ghost`; change only before the first start. |
| `GHOST_DB_USER` | MySQL application user. Default `ghost`; change only before the first start. |
| `GHOST_DB_VOLUME` | Docker volume name for the MySQL data directory. |
| `GHOST_CONTENT_VOLUME` | Docker volume name for `/var/lib/ghost/content`: themes, images, files and logs. |
| `GHOST_STAFF_DEVICE_VERIFICATION` | Requires an email code for staff sign-in from a new device. Off by default because no SMTP server is configured. |
| `TZ` | Time zone inside both containers, for example `Europe/Moscow`. |

Ghost's own options use double underscores: `database__connection__host`, `mail__transport`, or for example `mail__options__host`. This recipe sets the database options and `mail__transport: Direct` in `compose.yaml`. To use SMTP, add a `compose.override.yaml` with `mail__transport: SMTP` and the `mail__options__host`, `mail__options__port`, `mail__options__secure` and `mail__options__auth__user`/`mail__options__auth__pass` values from your mail provider.

## First start and owner account

Run:

```bash
docker compose pull
docker compose up -d --wait --wait-timeout 600
docker compose logs --tail=100 ghost
```

The health check waits for Ghost to answer HTTP on `/`. Then open `http://127.0.0.1:2368/ghost` through an SSH tunnel, for example `ssh -L 2368:127.0.0.1:2368 user@server`, and create the owner account. The first visitor who reaches setup can claim the site, so finish this step before publishing a reverse proxy. Set `GHOST_URL` to the final public URL and restart Ghost after the domain is ready.

## Data

Ghost keeps state in two places:

- MySQL volume `ghost-database` (`${GHOST_DB_VOLUME}`): posts, pages, settings, staff, members, subscriptions and integrations.
- Content volume `ghost-content` (`${GHOST_CONTENT_VOLUME}`): `/var/lib/ghost/content` with themes, uploaded images and files, routes and redirects.

Losing either volume loses part of the site. `.env` holds the database passwords; keep it with your encrypted backups, not in Git.

## VPS deployment

<!-- coverage:deployment-vps -->

On a VPS, put the recipe in a directory owned by your deployment user, keep `.env` mode `600`, and publish only an HTTPS reverse proxy on ports 80 and 443. The recipe does not include monitoring or a separate database host, so treat a single VPS as a best-effort setup and copy backups off the machine.

## Local network

<!-- coverage:deployment-lan -->

The Ghost port is bound to `127.0.0.1` only. From another machine on a trusted LAN or VPN, reach it through an SSH tunnel (`ssh -L 2368:127.0.0.1:2368 user@server`) or put a reverse proxy in front with access restricted to the trusted network. Do not open port 2368 to the internet.

## Domain and HTTPS

<!-- coverage:deployment-domain-https -->

Set `GHOST_URL=https://ghost.example.com` in `.env`, restart Ghost, and place a reverse proxy on the host. Ghost needs the original `Host` and `X-Forwarded-Proto` headers. Example configurations are in `proxy/`:

- Caddy (`proxy/Caddyfile`): automatic certificates and `reverse_proxy 127.0.0.1:2368`.
- Nginx (`proxy/nginx.conf`): TLS certificate paths, `client_max_body_size 50M`, and the `Host`, `X-Forwarded-For`, `X-Forwarded-Host` and `X-Forwarded-Proto` headers.
- Traefik (`proxy/traefik.yaml`): a `websecure` router with a Let's Encrypt resolver.

After the proxy answers on the domain, sign in at `https://ghost.example.com/ghost` and check that links use the HTTPS domain.

## Backup

<!-- coverage:backup -->

The included script stops Ghost briefly, dumps MySQL and archives the content volume together with `.env` and `compose.yaml`:

```bash
bash backup.sh
```

It creates `backups/ghost-YYYYMMDDTHHMMSS.NNNNNNNNNZ.tar` with mode `600` and restarts Ghost if it was running. The archive contains every post, member, uploaded file, database password and root password, so copy it off the server and encrypt it. Without the content volume and `.env`, a database dump alone does not restore the site configuration or themes.

## Restore

<!-- coverage:restore -->

Restoring replaces the current database and content volume with the archive. Stop writing, take a fresh backup if you can, then run:

```bash
bash restore.sh /path/to/ghost-20261222T020000.000000000Z.tar
```

The script validates every archive path, rejects links, saves a safety backup, recreates both volumes, loads the database dump, restores the content volume and starts Ghost. The archived `configuration.env` is not activated automatically; compare it with the current `.env` and keep Ghost on the version recorded in the archive until you verify the site. Check `/`, `/ghost` and a post after restore.

## Update

<!-- coverage:update -->

Ghost runs database migrations when the new container starts. Updates are staged:

1. Create a backup with `bash backup.sh` and read the upstream release notes and breaking changes.
2. Stay within the current major line for routine updates: change `GHOST_VERSION` in `.env` to the new pinned patch or minor tag, then run `docker compose pull` and `docker compose up -d --wait --wait-timeout 600`.
3. Before a new major version, first update to the latest minor release of the current major; Ghost does not support skipping more than two major versions. Update one major at a time and verify `/ghost` after each step.
4. Check `docker compose logs --tail=200 ghost` for migration errors and sign in after the restart.

Do not use `latest`. Ghost requires MySQL 8 in production; keep the pinned MySQL 8.0 image.

## Rollback

<!-- coverage:rollback -->

Database migrations are not reversed by starting an older image. To roll back, stop the stack, set `GHOST_VERSION` back to the version recorded in the archive, and restore the backup made before the update:

```bash
docker compose down --remove-orphans --timeout 60
# edit GHOST_VERSION in .env back to the previous version
bash restore.sh /path/to/ghost-backup-before-update.tar
```

Verify the site and admin panel before resuming publishing. Reverting a migration written after the backup without restoring the archive is not supported.

## Stop and removal

<!-- coverage:removal -->

Stop the containers while keeping data:

```bash
docker compose stop
```

Start them again with `docker compose up -d --wait`.

Remove the containers and both data volumes permanently:

```bash
docker compose down --volumes --remove-orphans --timeout 60
```

This deletes posts, members, themes and uploads. Back up and verify the archive first.
