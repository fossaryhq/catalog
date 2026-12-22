## Bookmarks without the extras

linkding is a self-hosted bookmark manager. You save a link with the web form, the REST API or the official browser extension; linkding fetches the title, description, favicon and preview image, and you add tags, notes and an unread flag. Search covers titles, descriptions, notes and tags, and bundles keep saved filters. It suits one person or a small household that wants a private, fast replacement for a hosted bookmark service such as Raindrop.io, with the data in one SQLite file rather than in someone else's account. It deliberately does not copy whole pages by default: the optional HTML snapshots need the separate `latest-plus` image, which this recipe does not use, and linkding is not a read-later reader or a full-text archive like Karakeep, Linkwarden or Wallabag.

The recipe deploys the official `sissbruecker/linkding:1.47.0` image with SQLite in one named volume. Plan for 1 CPU core, 256 MB RAM (512 MB recommended) and 2 GB of disk plus room for previews and favicons; these are planning estimates, not load benchmarks. amd64 was exercised; the image also declares arm64 and armv7, which were not tested here. The interface and the documentation are English only, and there is no official Android or iOS app: the browser extension (Firefox and Chrome) and the API are the supported ways in besides the web interface.

## Privacy and authentication

<!-- coverage:security-assessment -->

The recipe publishes the port only on the host's `127.0.0.1`. There is no public sign-up: the first administrator is created from `LINKDING_SUPERUSER_NAME` and `LINKDING_SUPERUSER_PASSWORD` on the first start, and further users are added by an administrator in the admin area. The password in `.env` only seeds that account, so change it in the interface and keep `.env` private; it is also visible to anyone who can inspect the container. Behind an HTTPS proxy, `LINKDING_PUBLIC_URL` must be the address people open, because linkding treats it as the trusted origin for form posts and otherwise answers 403.

Saving a bookmark makes the server request that page for its title, description and preview image. linkding blocks addresses on internal networks by default, and this recipe does not change that. Favicons are optional per user; when a user turns them on they are requested from a Google service. Nothing else contacts an outside service by default. OIDC, login through an authentication proxy and PostgreSQL exist upstream but are not configured here, there is no SAML and no built-in two-factor authentication, and an authentication proxy must only be enabled behind a reverse proxy that strips the user header from client requests.

The SQLite database, previews and backups contain every bookmark, note and API token and are not encrypted. Protect `.env`, the volume and off-server backups. This review checks the published configuration and is not a security audit.

## Operations and limits

`backup.sh` stops linkding while it archives the whole `/etc/linkding/data` volume together with the active `.env` and Compose file into a mode-600 archive; `restore.sh` validates the archive, makes a safety backup, replaces the volume and waits for the application. The full amd64 smoke test of 2026-12-22 covers health, the environment-created administrator, API-token access, trusted-origin enforcement on the login form, a refused wrong password, archive permissions, volume removal and restore.

The upstream build and this recipe are MIT licensed and the self-hosted build has no paid tier. Database migrations run at startup: keep a pre-update backup and do not start an older image on a migrated database; roll back with the matching backup and previous tag. There is no separate database, monitoring or resource limit, so the reliable level is not claimed. See `assets/NOTICE` for the logo source and copyright and `assets/MEDIA-SOURCES` for the screenshot.

Sources: [linkding README](https://github.com/sissbruecker/linkding/blob/v1.47.0/README.md), [installation](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/installation.md), [options](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/options.md), [backups](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/backups.md), [license](https://github.com/sissbruecker/linkding/blob/v1.47.0/LICENSE.txt), [v1.47.0 release](https://github.com/sissbruecker/linkding/releases/tag/v1.47.0).
