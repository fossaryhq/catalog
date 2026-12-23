## Container does not become healthy

Run `docker compose ps --all`, `docker compose logs --tail=200 grafana`, `docker compose config --quiet`, `df -h` and `free -m`. Check the exact image tag, free disk space, and that `.env` sets both `GRAFANA_ADMIN_PASSWORD` and `GRAFANA_SECRET_KEY`; Compose refuses to start when either is empty. The health endpoint is `/api/health` and answers a JSON document with `"database": "ok"`; the first start can take a few seconds while migrations run.

## The administrator password does not work

`GRAFANA_ADMIN_PASSWORD` is used only when the database is first created. Changing it in `.env` and restarting does not change an existing account. Reset it from the container:

```bash
printf '%s\n' 'NEW_LONG_PASSWORD' | docker compose exec -T grafana grafana cli admin reset-admin-password --password-from-stdin
```

If the volume was replaced or restored, use the password that was active when that database was created.

## Login redirects to the wrong host or links break behind a proxy

Set `GRAFANA_PUBLIC_URL` to the exact address in the browser bar (scheme, host and non-default port, no trailing path), then recreate the container with `docker compose up -d --wait --wait-timeout 300`. The value becomes Grafana's `root_url` for links and OAuth/login redirects; a reverse proxy that reaches Grafana on a different host or scheme needs the public address here.

## Data source test fails or encrypted secrets stop working

Grafana's server container makes the query, so the data source address must be reachable from that container; `localhost` inside the container is not the host, and host services need a host address or a shared Docker network. Check `docker compose logs --tail=200 grafana`. If data-source secrets became unreadable after a restore or `.env` change, `GRAFANA_SECRET_KEY` does not match the key that encrypted them: put the original key back before restoring secrets, or enter those secrets again.

## Plugins are missing or a plugin install fails

Automatic plugin preinstallation is disabled in this recipe to avoid unexpected downloads at startup. Install plugins explicitly from the web interface or the Grafana CLI while the server can reach grafana.com, and back up the volume afterwards. Plugins execute code with the server's privileges, so install only plugins you trust.

## Data is missing after recovery

Use the same application version and the complete archive from `backup.sh`. A dashboard export or a bare SQLite file copied while the app was writing is not a complete backup. Check the active `.env` and `compose.yaml`; archived configuration is not applied automatically. If the container cannot write the volume, inspect it with `docker inspect`, check `df -h` and `free -m`, and preserve the volume before retrying.

Sources: [Grafana CLI](https://grafana.com/docs/grafana/v13.4.1/administration/cli/), [configuration](https://grafana.com/docs/grafana/v13.4.1/setup-grafana/configure-grafana/), [back up Grafana](https://grafana.com/docs/grafana/v13.4.1/administration/back-up-grafana/), [Docker installation](https://grafana.com/docs/grafana/v13.4.1/setup-grafana/installation/docker/).
