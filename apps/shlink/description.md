## Short links under your own name

Shlink turns long addresses into short ones on a domain you control. Each link can have its own code, tags, an expiry date, a visit limit and redirect rules, and every visit is counted with its time, referrer and browser. It suits someone who shares links in newsletters, on printed materials or from scripts and does not want them to depend on a Bitly account. The server itself has no web interface: you work through the REST API, the command line or the separate web client included here.

The recipe runs `docker.io/shlinkio/shlink:5.2.1`, the web client `4.9.1` and PostgreSQL 18 with the data in one named volume. Plan for 1 CPU core, 512 MB of RAM (1 GB recommended) and 2 GB of disk; these are planning estimates, not load benchmarks. amd64 was tested here; the images also declare arm64, which was not. The interface and the documentation are in English.

## Security and privacy

<!-- coverage:security-assessment -->

Both ports are published only on `127.0.0.1`. Redirects are public by nature, and the same port carries the API, which is protected by API keys: the recipe creates the first one from `.env`. There are no user accounts, two-factor login or single sign-on. The web client has no login of its own and stores the key in the browser, so it should not be reachable by strangers.

Visit records are personal data in many jurisdictions. The recipe asks Shlink to drop the last part of each visitor address and leaves geolocation off: it downloads a MaxMind database only if you give it a licence key. This review covers the published configuration and is not a security audit.

## Operations and limits

`backup.sh` stops the server for a moment and saves a PostgreSQL dump with `.env` and `compose.yaml` into a file only you can read; redirects do not work during that time. `restore.sh` checks the archive, makes a safety backup, loads the dump in one transaction and waits for the health check. The amd64 smoke test of 2026-12-24 covers a link created through the API, its redirect, the web client page, backup, volume removal and restore.

The database is migrated on startup. Back up before an update and go back only with the matching backup.

Sources: [README](https://github.com/shlinkio/shlink/blob/v5.2.1/README.md), [Docker image](https://shlink.io/documentation/install-docker-image/), [license](https://github.com/shlinkio/shlink/blob/v5.2.1/LICENSE), [v5.2.1 release](https://github.com/shlinkio/shlink/releases/tag/v5.2.1).
