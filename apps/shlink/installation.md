## Install

<!-- coverage:installation -->

You need a Linux host with Docker Engine, Docker Compose 2.24 or newer and `openssl`. Download the recipe files into one directory, then:

```bash
cp .env.example .env
sed -i "s/^SHLINK_API_KEY=.*/SHLINK_API_KEY=$(openssl rand -hex 32)/" .env
sed -i "s/^SHLINK_DB_PASSWORD=.*/SHLINK_DB_PASSWORD=$(openssl rand -hex 24)/" .env
docker compose up -d --wait --wait-timeout 300
```

Short links and the API answer on `http://127.0.0.1:8080`, the web client on `http://127.0.0.1:8081`. Open the web client, add a server with the address `http://localhost:8080` and the `SHLINK_API_KEY` from `.env`. The key is read only at the first start, when the database is empty.

A link can also be created from the command line:

```bash
docker compose exec shlink shlink short-url:create https://example.com/a-long-address
```

## VPS

<!-- coverage:deployment-vps -->

Keep both ports on loopback. To try it from your computer, open an SSH tunnel: `ssh -L 8080:127.0.0.1:8080 -L 8081:127.0.0.1:8081 user@your-server`.

## Home network

<!-- coverage:deployment-lan -->

Put a reverse proxy with a certificate on the same host, set `SHLINK_DEFAULT_DOMAIN` to the name other devices use and `SHLINK_HTTPS=true`. A web client served over HTTPS can only talk to a server that is also on HTTPS.

## Domain and HTTPS

<!-- coverage:deployment-domain-https -->

Choose the short domain first: it ends up in every link you hand out. Set it in `.env`:

```bash
SHLINK_DEFAULT_DOMAIN=s.example.com
SHLINK_HTTPS=true
```

```bash
docker compose up -d --wait --wait-timeout 300
```

Then use one of the examples in `proxy/`: `Caddyfile` gets certificates by itself, `nginx.conf` expects them from Certbot, and `traefik.yaml` is a file-provider configuration. The second host name is for the web client; keep it behind a VPN or an authenticating proxy.

## Back up

<!-- coverage:backup -->

```bash
bash backup.sh
```

The script stops Shlink for a moment and writes `backups/shlink-<time>.tar` with a PostgreSQL dump, `.env` and `compose.yaml`. The archive holds your API key and database password, so encrypt it and copy it off the server.

## Restore

<!-- coverage:restore -->

Start the recipe once, then:

```bash
bash restore.sh backups/shlink-<time>.tar
```

The script checks the archive, makes a safety backup, loads the dump in one transaction and waits until Shlink is healthy. The `.env` from the archive is not applied; compare it with your current one.

## Update

<!-- coverage:update -->

Read the [upgrade notes](https://github.com/shlinkio/shlink/blob/main/UPGRADE.md), then:

```bash
bash backup.sh
# set SHLINK_VERSION in .env to the new release
docker compose pull
docker compose up -d --wait --wait-timeout 300
```

The web client is versioned separately; change `SHLINK_WEB_CLIENT_VERSION` when you update it.

## Roll back

<!-- coverage:rollback -->

Do not start an older version on a database the newer one has migrated. Set `SHLINK_VERSION` back to the previous release, recreate the containers and restore the backup made before the update:

```bash
docker compose up -d
bash restore.sh backups/shlink-<time>.tar
```

## Remove

<!-- coverage:removal -->

```bash
docker compose down
```

This keeps your links. `docker compose down --volumes` deletes them; back up first. Links already handed out stop working when the server is gone.
