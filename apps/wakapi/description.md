## Coding statistics on your own server

Wakapi is a self-hosted, WakaTime-compatible backend for coding statistics. WakaTime plugins in editors and IDEs send heartbeats to its API, and the web dashboard groups them into projects, languages, editors, operating systems, machines, branches, and files. It suits a developer or a small team that wants long-term coding history without sending it to a hosted service. WakaTime is the cloud service it replaces; compatibility is partial, and there is no official Wakapi Android, iOS, or desktop app — editors talk to it through WakaTime-compatible plugins.

The recipe deploys the official `ghcr.io/muety/wakapi:2.19.1` image with SQLite in one named volume. Plan for 1 CPU core, 256 MB RAM (512 MB recommended), and 2 GB of disk plus room for heartbeat history; these are planning estimates, not load benchmarks. amd64 was exercised; the image also declares arm64 and armv7, which were not tested here. The web interface and upstream documentation are English only; the Russian page and screenshots localize project data while the interface stays English.

## Privacy and authentication

<!-- coverage:security-assessment -->

The container binds only to `127.0.0.1` and the recipe disables the public leaderboard. Registration is closed by default: enable it briefly through loopback or an SSH tunnel to create the first account, then turn it off before opening a reverse proxy. While it is enabled, anyone who can reach the port can register. Passwords are stored with Argon2id and the configured `WAKAPI_PASSWORD_SALT`; changing that salt breaks existing local logins. `WAKAPI_COOKIE_KEY` signs session cookies, and the supplied proxy examples terminate HTTPS.

OIDC providers, trusted-header authentication (`Remote-User`), WebAuthn passkey login, SMTP reports, WakaTime import/relay, and Prometheus metrics exist upstream, but this recipe configures password login only and leaves those features disabled or unconfigured. There is no SAML and no native two-factor authentication; passkeys are an alternative login method, not a second factor. Registration with an email address performs a DNS MX lookup for that domain. The image uses local assets, Sentry is off without a DSN, and no cloud service is contacted by default.

The SQLite database and backups contain accounts, API keys, project and file names, and coding history; they are not end-to-end encrypted. Protect `.env`, the volume, and off-server backups. This review checks the published configuration and is not a security audit.

## Operations and limits

`backup.sh` stops the writer and archives the complete `/data` volume with the active `.env` and Compose file into a mode-600 archive; `restore.sh` validates the archive, makes a safety backup, replaces the volume, and waits for the application. The full amd64 smoke test covers health, first-account setup, closed registration, API-key heartbeat ingestion, summary queries, archive permissions, volume removal, and restore. Tests also ran on amd64 on 2026-12-17.

The upstream build is MIT licensed and this recipe is MIT licensed. Migrations run at startup: keep a pre-update backup and do not start an older image on a migrated database; roll back with the matching backup and previous tag. The SQLite volume has no separate database, monitoring, or resource limits, so the reliable level is not claimed. See `assets/NOTICE` for the logo source and copyright.

Sources: [Wakapi README](https://github.com/muety/wakapi/blob/2.19.1/README.md), [configuration reference](https://github.com/muety/wakapi/blob/2.19.1/config.default.yml), [Dockerfile](https://github.com/muety/wakapi/blob/2.19.1/Dockerfile), [license](https://github.com/muety/wakapi/blob/2.19.1/LICENSE), [v2.19.1 release](https://github.com/muety/wakapi/releases/tag/2.19.1).
