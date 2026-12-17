## Container does not become healthy

Run `docker compose ps --all`, `docker compose logs --tail=200 wakapi`, and `docker compose config --quiet`. Check the exact image tag, free disk space, and that `.env` sets both `WAKAPI_PASSWORD_SALT` and `WAKAPI_COOKIE_KEY`; Compose refuses to start when a required variable is empty. The native health endpoint is `/api/health` and answers `app=1` on the first line and `db=1` on the second. The image runs as a non-root user; use a named volume for `/data` rather than a host directory with incompatible ownership.

## Signup is refused or the first account is missing

Registration is closed by default and returns 403. Set `WAKAPI_ALLOW_SIGNUP=true` briefly, recreate with `docker compose up -d --wait --wait-timeout 300`, create the first account through loopback or an SSH tunnel, then set it back to `false` and recreate again. Usernames cannot contain spaces or be `current`; passwords need at least six characters. If you supplied an email address, its domain must have an MX record; leave the field empty to skip the check.

## Login loops or sessions drop behind a proxy

Set `WAKAPI_PUBLIC_URL` to the exact external URL, `WAKAPI_INSECURE_COOKIES=false` behind HTTPS, and keep `WAKAPI_COOKIE_KEY` stable across restarts. Changing `WAKAPI_PASSWORD_SALT` invalidates existing local passwords while API keys keep working; restore the original value from the backup configuration. Check that the proxy forwards `Host`, `X-Forwarded-Proto`, and client address headers, and keep port 3000 on loopback.

## API requests return 401

Send the API key as `Authorization: Basic <base64(api_key)>` — encode the key alone, without a colon or password — or pass `?api_key=` on an API route. Copy the key from **Settings → API Keys** or the account menu. Heartbeat timestamps are Unix epoch seconds, not ISO strings, and must be within the configured maximum age (168 hours by default). The editor plugin's `api_url` must end in `/api`.

## Data or API keys are missing after recovery

Use the same application version and the complete archive from `backup.sh`. A CSV heartbeat export or a bare SQLite file copied while the app was writing is not a complete backup. Check active `.env` and `compose.yaml`; archived configuration is not applied automatically. If the container cannot write `/data`, inspect the volume with `docker inspect`, check `df -h` and `free -m`, and preserve the volume before retrying.

## Features are disabled or unexpected

This recipe leaves the public leaderboard off (`WAKAPI_LEADERBOARD_ENABLED=false`), Sentry off, and registration closed. OIDC, trusted-header authentication, passkeys, SMTP reports, imports, and Prometheus metrics require upstream configuration; they are not configured here. Do not expose the loopback port directly without TLS and do not copy untrusted values into `.env`.

Sources: [Wakapi README](https://github.com/muety/wakapi/blob/2.19.1/README.md), [configuration reference](https://github.com/muety/wakapi/blob/2.19.1/config.default.yml).
