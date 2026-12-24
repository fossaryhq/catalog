## The container does not become healthy

Run `docker compose ps --all` and `docker compose logs --tail=200 trilium`. `invalid IP address` in the log means `TRILIUM_TRUSTED_PROXY` holds something that is not an address list; use `loopback` or `loopback,uniquelocal`, not `false` or `true`. The health endpoint is `/api/health-check`.

## The setup screen appears again

The data volume is new or empty. Check `TRILIUM_DATA_VOLUME` in `.env` and the Compose project name, then restore your backup instead of creating a new knowledge base.

## The password is refused after several attempts

Sign-in is rate limited. Wait a few minutes and try again.

## The desktop app does not sync

Use the same or a compatible version on both sides, give the app the full address with `https://`, and make sure the proxy forwards WebSocket upgrades.

## Large attachments fail behind a proxy

Raise or remove the upload limit of the proxy, as `proxy/nginx.conf` does with `client_max_body_size 0`.

Sources: [Docker installation](https://docs.triliumnotes.org/user-guide/setup/server/installation/docker), [README](https://github.com/TriliumNext/Trilium/blob/v0.108.1/README.md).
