## Install

<!-- coverage:installation -->

You need a Linux host with Docker Engine and Docker Compose 2.24 or newer. Download the recipe files into one directory, then:

```bash
cp .env.example .env
docker compose up -d --wait --wait-timeout 300
```

Open `http://127.0.0.1:8080`. The setup screen offers to create a new knowledge base, restore a backup or sync from another instance. Choose a new one, then set a long password. Do this before anyone else can reach the port.

To connect the desktop app, install it from the [releases page](https://github.com/TriliumNext/Trilium/releases), choose sync from an existing server and give it the server address and password.

## VPS

<!-- coverage:deployment-vps -->

Keep the loopback port and do the setup through an SSH tunnel: `ssh -L 8080:127.0.0.1:8080 user@your-server`. Publish it only behind HTTPS.

## Home network

<!-- coverage:deployment-lan -->

To use Trilium from other devices, put a reverse proxy with a certificate on the same host and keep port 8080 on loopback.

## Domain and HTTPS

<!-- coverage:deployment-domain-https -->

Use one of the examples in `proxy/`: `Caddyfile` gets a certificate by itself, `nginx.conf` expects one from Certbot, and `traefik.yaml` is a file-provider configuration. Live synchronisation uses a WebSocket, so a proxy of your own must forward the upgrade headers. Then tell Trilium to trust the proxy:

```bash
TRILIUM_TRUSTED_PROXY=loopback,uniquelocal
```

```bash
docker compose up -d --wait --wait-timeout 300
```

## Back up

<!-- coverage:backup -->

```bash
bash backup.sh
```

The script stops Trilium for a moment and writes `backups/trilium-<time>.tar` with the data directory, `.env` and `compose.yaml`. The archive holds all your notes, so encrypt it and copy it off the server.

## Restore

<!-- coverage:restore -->

Start the recipe once, then:

```bash
bash restore.sh backups/trilium-<time>.tar
```

The script checks the archive, makes a safety backup, replaces the data and waits until Trilium is healthy. The `.env` from the archive is not applied; compare it with your current one.

## Update

<!-- coverage:update -->

Read the [release notes](https://github.com/TriliumNext/Trilium/releases), then:

```bash
bash backup.sh
# set TRILIUM_VERSION in .env to the new release
docker compose pull
docker compose up -d --wait --wait-timeout 300
```

Update the desktop app too if it stops syncing.

## Roll back

<!-- coverage:rollback -->

Do not start an older version on a database the newer one has migrated. Set `TRILIUM_VERSION` back to the previous release, recreate the container and restore the backup made before the update:

```bash
docker compose up -d
bash restore.sh backups/trilium-<time>.tar
```

## Remove

<!-- coverage:removal -->

```bash
docker compose down
```

This keeps your notes. `docker compose down --volumes` deletes them; back up first.
