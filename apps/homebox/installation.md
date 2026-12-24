## Install

<!-- coverage:installation -->

You need a Linux host with Docker Engine and Docker Compose 2.24 or newer. Download the recipe files into one directory, then:

```bash
cp .env.example .env
openssl rand -base64 48
```

Put the generated value into `HOMEBOX_API_KEY_PEPPER` in `.env`, set `HOMEBOX_ALLOW_REGISTRATION=true` for now and start Homebox:

```bash
docker compose up -d --wait --wait-timeout 300
```

Open `http://127.0.0.1:7745` and register your account. Then set `HOMEBOX_ALLOW_REGISTRATION=false` and run the `up` command again. To add family members later, invite them from the settings.

Start with the locations, then add items into them. Homebox can also import a CSV file.

## VPS

<!-- coverage:deployment-vps -->

Keep the loopback port and register through an SSH tunnel: `ssh -L 7745:127.0.0.1:7745 user@your-server`. Publish it only behind HTTPS.

## Home network

<!-- coverage:deployment-lan -->

To use Homebox from a phone or another computer, put a reverse proxy with a certificate on the same host and keep port 7745 on loopback. Scanning QR labels with a phone needs that address to be reachable.

## Domain and HTTPS

<!-- coverage:deployment-domain-https -->

Use one of the examples in `proxy/`: `Caddyfile` gets a certificate by itself, `nginx.conf` expects one from Certbot, and `traefik.yaml` is a file-provider configuration. Then tell Homebox to trust the proxy headers:

```bash
HOMEBOX_TRUST_PROXY=true
```

```bash
docker compose up -d --wait --wait-timeout 300
```

## Back up

<!-- coverage:backup -->

```bash
bash backup.sh
```

The script stops Homebox for a moment and writes `backups/homebox-<time>.tar` with the data volume, `.env` and `compose.yaml`. Encrypt it and copy it off the server.

## Restore

<!-- coverage:restore -->

Start the recipe once, then:

```bash
bash restore.sh backups/homebox-<time>.tar
```

The script checks the archive, makes a safety backup, replaces the data and waits until Homebox is healthy. The `.env` from the archive is not applied; keep the same `HOMEBOX_API_KEY_PEPPER` so that API keys keep working.

## Update

<!-- coverage:update -->

Read the [release notes](https://github.com/sysadminsmedia/homebox/releases), then:

```bash
bash backup.sh
# set HOMEBOX_VERSION in .env to the new release
docker compose pull
docker compose up -d --wait --wait-timeout 300
```

## Roll back

<!-- coverage:rollback -->

Do not start an older version on a database the newer one has migrated. Set `HOMEBOX_VERSION` back to the previous release, recreate the container and restore the backup made before the update:

```bash
docker compose up -d
bash restore.sh backups/homebox-<time>.tar
```

## Remove

<!-- coverage:removal -->

```bash
docker compose down
```

This keeps your inventory. `docker compose down --volumes` deletes it; back up first.
