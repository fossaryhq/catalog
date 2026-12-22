## Container does not become healthy

Run `docker compose ps --all`, `docker compose logs --tail=200 linkding` and `docker compose config --quiet`. Check the exact image tag, free disk space, and that `.env` sets `LINKDING_SUPERUSER_PASSWORD`; Compose refuses to start when it is empty. The health endpoint is `/health` and answers `{"version": "1.47.0", "status": "healthy"}`; the first start can take a minute while migrations run.

## Login or any form answers 403

linkding checks the origin of every form post. Set `LINKDING_PUBLIC_URL` to the exact address in the browser bar (scheme, host and non-default port, no trailing path), recreate with `docker compose up -d --wait --wait-timeout 300`. linkding accepts a form post when its Origin matches the Host it was sent to, or when it is listed in `LINKDING_PUBLIC_URL`; a reverse proxy that rewrites `Host` therefore needs the second. Once a proxy is in place, open the HTTPS address rather than the loopback one.

## The administrator password does not work

`LINKDING_SUPERUSER_PASSWORD` is used only while no user with `LINKDING_SUPERUSER_NAME` exists, checked at every start; once the account exists, changing the password in `.env` changes nothing. Reset the password from the command line:

```bash
docker compose exec linkding python manage.py changepassword admin
```

Use the name from `LINKDING_SUPERUSER_NAME` instead of `admin` if you changed it.

## A bookmark has no title or preview

linkding fetches each page from the server. Check that the server can reach the site, then retry; a site that answers automated requests with a challenge leaves the title empty. Favicons and preview images are per-user options under **Settings → General**, and favicons come from a Google service. Addresses on internal networks are refused unless you add them to the upstream `LD_ALLOWED_INTERNAL_HOSTS` option, which this recipe leaves unset.

## API requests return 401

Send `Authorization: Token <token>` with a token from **Settings → Integrations**, and call the path with its trailing slash, for example `/api/bookmarks/`. A token is shown once when it is created.

## Data is missing after recovery

Use the same application version and the complete archive from `backup.sh`. A bookmark export or a bare SQLite file copied while the app was writing is not a complete backup. Check the active `.env` and `compose.yaml`; archived configuration is not applied automatically. If the container cannot write the volume, inspect it with `docker inspect`, check `df -h` and `free -m`, and preserve the volume before retrying.

Sources: [linkding options](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/options.md), [troubleshooting](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/troubleshooting.md), [API](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/api.md).
