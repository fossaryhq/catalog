### Start on a VPS
<!-- coverage:deployment-vps -->

Install Docker with Compose 2.24 or newer. Unpack the recipe and run these commands in its directory. Keep the default volume name so the backup scripts find the right data.

```bash
cp .env.example .env
docker compose config --quiet
docker compose up -d --wait
docker compose ps
```

From your workstation run `ssh -N -L 5000:127.0.0.1:5000 user@server`. Open `http://127.0.0.1:5000`, set a password in Settings and confirm that a private window asks you to sign in. Add a public page and check its first snapshot.

### Local network
<!-- coverage:deployment-lan -->

On the Docker host, open the same local address directly. For another device use the tunnel or a private VPN with a reverse proxy. Keep port 5000 off the public network.

### Domain and HTTPS
<!-- coverage:deployment-domain-https -->

After securing the dashboard, point your domain at the host. Replace watch.example.com in one of the proxy examples under `proxy/`. Run the proxy on the host, forward WebSocket upgrades and serve HTTPS. Set the public URL in Settings so alerts link to the right host.

### Backup
<!-- coverage:backup -->

Run `bash backup.sh` during a quiet period. It stops checks briefly and archives the entire /datastore volume under backups/. Encrypt the archive and a separate copy of .env before moving them off the host. The archive contains snapshots and the API key.

### Restore
<!-- coverage:restore -->

Run `bash restore.sh backups/changedetection-TIMESTAMP.tar.gz` with a trusted archive. The script saves the current volume before replacing its contents. Run `docker compose up -d --wait` and check a watch and its history.

### Update
<!-- coverage:update -->

Back up first, record the current tag and review the release notes. Change CHANGEDETECTION_VERSION in .env, then run `docker compose pull && docker compose up -d --wait`. Recheck a page.

### Rollback
<!-- coverage:rollback -->

Stop the service, restore the previous tag in .env and recreate the stopped container with `docker compose up --no-start --force-recreate`. Restore the pre-update archive before using the old version.

### Complete removal
<!-- coverage:removal -->

Keep an off-host backup first. Run `docker compose down --volumes` to permanently delete watches, settings and history. Remove the proxy route and delete local archives only when no longer needed.
