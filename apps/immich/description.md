Immich is a photo archive for your own server that reproduces the familiar cloud
gallery workflow: the Android and iOS apps upload photos and videos
automatically, and the web interface shows a timeline by date, albums, a map,
memories, and link sharing. It fits a family leaving Google Photos or iCloud, and
a photographer who needs an archive without storage tiers.

A separate machine learning container adds content-based search without manual
tags, face recognition, duplicate detection, and text recognition. All of it runs
on your server: the photos never leave it.

The recipe brings up four containers — the server, machine learning, PostgreSQL
14 with vector extensions, and Valkey. Originals, thumbnails, and transcodes live
in a host directory, the database in a Docker volume. The `reliable` level is
declared partial: the database is a separate service and every container has a
healthcheck, but the recipe sets no resource limits and adds no external
monitoring.

> Immich is under active development and still ships breaking changes regularly.
> Read the release notes and take a backup before every update.

### Check mobile backup before moving your photo library

After starting the Docker Compose recipe, create your administrator account in
the web interface. Connect the Immich phone app, enable backup for one small
album, and confirm the original and a video both open from the web timeline.
Check the server's CPU and memory requirements before enabling machine learning.
Plan backups for both the photo files and PostgreSQL: the database holds
accounts, albums, and library metadata.

### Check the version before you upload photos

The recipe pins Immich 3.3.5. As of 25 December 2026, upstream has fixed security
problems that this version still has:

- [3.4.0](https://github.com/immich-app/immich/releases/tag/v3.4.0) closes several
  [advisories](https://github.com/immich-app/immich/security/advisories) that affect 3.3.6 and earlier,
  including a high-severity account takeover through the OAuth sign-in flow.
- [3.4.3](https://github.com/immich-app/immich/releases/tag/v3.4.3) fixes a critical flaw that allows remote
  code execution through uploaded files.

Set `IMMICH_VERSION=v3.4.3` in `.env` before you start, or update an existing
installation. On 25 December 2026 the recipe's smoke test, including backup and
restore, passed with 3.4.3 on amd64 without other changes; arm64 was not tested.

Immich 4 is a separate major upgrade with
[breaking changes](https://immich.app/blog/v4-migration): for example, version 2
phone apps do not work with a version 4 server. The recipe does not cover it yet.

<!-- coverage:security-assessment -->

### Security assessment

The containers run without `privileged`, host networking, or Docker socket
access, and use `no-new-privileges`; only the web port is published, and only on
`127.0.0.1`. PostgreSQL and Valkey are reachable only inside the Compose network.
Immich has no public sign-up: the administrator creates accounts.

A photo archive is sensitive data: geotags, faces, the shape of your daily life.
Expose Immich over HTTPS only, enable two-factor authentication, update the
images promptly, and encrypt copies that leave the server. The PostgreSQL
password sits in `.env` next to the recipe — keep the file at mode `600` and out
of Git. The recipe sets no CPU or memory limits, so on a small server machine
learning jobs can starve the other services; add `deploy.resources` or disable
machine learning if that matters.

The `immich-server` and `immich-machine-learning` images are scanned with
Trivy; the result and the CVE list are shown on the card. Valkey and PostgreSQL
are pinned by digest and their tags do not follow the application version, so
they are outside the automated check — update them together with the upstream
Compose file.
