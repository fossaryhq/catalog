## Container does not become healthy

Run `docker compose ps --all`, `docker compose logs --tail=200 kavita`, and `docker compose config --quiet`. Check the exact image tag (`0.9.2.0` for release `v0.9.2`), free disk space, and that port 5000 is not used by another process. On macOS Monterey and later, AirPlay uses port 5000; choose another `KAVITA_PORT`. The native health endpoint is `/api/health` and answers the plain text `Ok` with HTTP 200. The image needs write access to `/kavita` on first start for its initialization files; do not force a non-root user on it.

## First-run page or login is missing

There is no default account. On a fresh volume open `http://127.0.0.1:5000/register` through a tunnel and create the first administrator. If **Admin** already exists, registration is closed and answers an error; sign in at `/login` or use an invitation from **Admin Dashboard → Users**. If you lost the administrator password, restore a backup or use the password reset email flow when SMTP is configured. Keep the loopback port private during setup so nobody else claims the first account.

## A library finds no series or cannot be scanned

Check that the host directory in `KAVITA_LIBRARY_PATH` exists and contains files inside series folders, not only loose files at the root. In **Admin Dashboard → Libraries** verify the library folder is a path under `/library`, such as `/library/comics`, and that its type and file types match the files (for example CBZ under Archive, EPUB under EPub, PDF under Pdf). Run **Scan** and inspect `docker compose logs --tail=200 kavita`. The mount is read-only by design; Kavita only needs to read media and writes covers and metadata to `/kavita/config`. A folder of files directly in the root is not parsed as a series.

## Covers, metadata, or readers fail

Covers are generated with NetVips, which needs a CPU with SSE4.2; very old CPUs may produce black-and-white covers or crash (see the upstream FAQ). Check `df -h` and `free -m` and look for media errors in the admin dashboard. EPUB and ComicInfo.xml metadata are read only when they are valid and enabled for the library. If a book or comic fails to open behind a proxy, keep WebSocket upgrade headers and a longer read timeout as in `proxy/nginx.conf`, and check the browser console. Serve only files you trust.

## Reverse proxy, Kobo Sync, or OPDS problems

The proxy examples only terminate HTTPS and forward to `127.0.0.1:5000`; they do not authenticate. Keep the loopback port closed to the internet and do not publish plain HTTP. If you use a containerized proxy, put it on the same network and forward to the container's port 5000. Kobo Sync and OPDS use account-specific URLs from **Settings**; use the external HTTPS address in those pages. If a proxy rewrites Host or forwarded headers unexpectedly, check that `Host` and `X-Forwarded-Proto` reach Kavita.

## Data or settings are missing after recovery

Use the same application version and the complete archive from `backup.sh`. A bare `kavita.db` copy taken while the app was writing, or the built-in database zip alone, is not a complete backup of covers, settings, and the JWT `TokenKey`. Compare active `.env` and `compose.yaml`; archived configuration is not applied automatically. If the container cannot write `/kavita/config`, inspect the volume with `docker inspect`, check `df -h` and `free -m`, and preserve the volume before retrying.

## Kavita+, telemetry, or unexpected requests

Kavita+ is an optional paid external subscription. Without a license, metadata matching, scrobbling, recommendations, and reviews are unavailable and are not configured by this recipe. Anonymized usage statistics are sent after 24 hours unless **Send Data** is disabled in **Admin Dashboard → General**; no other cloud service is required for the local library. OIDC, Kobo Sync, theme downloads, and update checks exist upstream but may contact external services when enabled. Do not paste the output of `docker compose config` or logs with tokens into a public issue.

Sources: [Kavita wiki](https://wiki.kavitareader.com/), [Docker Hub image](https://wiki.kavitareader.com/installation/docker/dockerhub/), [FAQ](https://wiki.kavitareader.com/troubleshooting/faq/), [libraries](https://wiki.kavitareader.com/guides/admin-settings/libraries/), [Kavita+](https://wiki.kavitareader.com/kavita+/), [OpenID Connect](https://wiki.kavitareader.com/guides/admin-settings/open-id-connect/).
