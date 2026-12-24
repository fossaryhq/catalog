## A knowledge base that grows as a tree

Trilium Notes keeps thousands of notes in a tree where one note can appear in several places. A note can be rich text, Markdown-style code, a Mermaid or canvas diagram, a mind map, a relation map or an attachment, and attributes, search and templates tie them together. It suits one person who wants a long-lived research, project or household archive instead of Evernote or a Notion workspace, with a web interface and a desktop app that syncs to the server.

The recipe runs the official `docker.io/triliumnext/trilium:v0.108.1` image with its SQLite database in one named volume. Plan for 1 CPU core, 512 MB of RAM (1 GB recommended) and 2 GB of disk plus your attachments; these are planning estimates, not load benchmarks. amd64 was tested here; the image also declares arm64, which was not. The interface is translated into more than twenty languages, including Russian; the documentation is in English.

## Security and privacy

<!-- coverage:security-assessment -->

The port is published only on `127.0.0.1`. There is one account protected by one password, which you set in the browser right after the first start. Two-factor login (TOTP) and OpenID Connect exist upstream and are not configured here. Put HTTPS in front before reaching the server from another network.

The database is not encrypted at rest. Trilium can encrypt the notes you mark as protected, but the rest, including titles of the tree around them, can be read by anyone who has the volume or a backup. The server can also run scripts written in notes; upstream leaves backend scripting and the SQL console off, and the recipe does not turn them on. This review covers the published configuration and is not a security audit.

## Operations and limits

Trilium makes its own daily, weekly and monthly copies of the database inside the volume. They do not protect against losing the volume or the server, so `backup.sh` stops the service and archives the whole data directory with `.env` and `compose.yaml` into a file only you can read. `restore.sh` checks the archive, makes a safety backup, replaces the volume and waits for the health check. The amd64 smoke test of 2026-12-24 covers database creation, password setup, a note through the API, backup, volume removal and restore.

The database is migrated on startup. Back up before an update and go back only with the matching backup. Desktop clients must run a compatible version to keep syncing.

Sources: [README](https://github.com/TriliumNext/Trilium/blob/v0.108.1/README.md), [Docker installation](https://docs.triliumnotes.org/user-guide/setup/server/installation/docker), [license](https://github.com/TriliumNext/Trilium/blob/v0.108.1/LICENSE), [v0.108.1 release](https://github.com/TriliumNext/Trilium/releases/tag/v0.108.1).
