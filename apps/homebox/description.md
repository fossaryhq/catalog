## Know what you own and where it is

Homebox is an inventory for a household. You describe places such as a garage or an office, put items in them and add labels, photos, receipts, serial numbers, purchase prices, warranty dates and maintenance entries. It finds the drill when you need it, shows what a room is worth for an insurance claim and reminds you what is under warranty. It can replace a hosted inventory service such as Sortly for home use.

The recipe runs the official `ghcr.io/sysadminsmedia/homebox:0.27.1-rootless` image with SQLite and attachments in one named volume. Plan for 1 CPU core, 256 MB of RAM (512 MB recommended) and 2 GB of disk plus your photos and documents; these are planning estimates, not load benchmarks. amd64 was tested here; the image also declares arm64, which was not. The interface is translated into many languages, including Russian; the documentation is in English.

## Security and privacy

<!-- coverage:security-assessment -->

The port is published only on `127.0.0.1`, the process runs as an unprivileged user with all Linux capabilities dropped, and registration is closed by default. The recipe also turns off the check for new releases on GitHub. Passwords are stored hashed; OpenID Connect is available upstream and is not configured here, and there is no built-in second factor for password logins.

The database and attachments are not encrypted. They describe what is in your home and what it cost, so protect backups accordingly. This review covers the published configuration and is not a security audit.

## Operations and limits

`backup.sh` stops the service, archives the whole data volume with `.env` and `compose.yaml` into a file only you can read, and starts it again. `restore.sh` checks the archive, makes a safety backup, replaces the volume and waits for the health check. The amd64 smoke test of 2026-12-24 covers registration and its closing, an item through the API, backup, volume removal and restore.

The database is migrated on startup, so back up before an update and go back only with the matching backup.

Sources: [README](https://github.com/sysadminsmedia/homebox/blob/v0.27.1/README.md), [configuration](https://homebox.software/en/quick-start/configure/), [license](https://github.com/sysadminsmedia/homebox/blob/v0.27.1/LICENSE), [v0.27.1 release](https://github.com/sysadminsmedia/homebox/releases/tag/v0.27.1).
