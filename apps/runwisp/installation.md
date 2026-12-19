### 1. Check the server

You need Ubuntu 22.04+ or Debian 12+ with Docker Engine and Docker Compose
v2.24+. Budget 1 CPU, 128 MB of RAM, and 1 GB of disk for RunWisp itself, then
add what your tasks need: they run in the same container. RunWisp keeps its data
in SQLite and needs no separate database.

```bash
docker --version
docker compose version
```

### 2. Prepare the files and variables

Put `compose.yaml`, `.env.example`, `config/`, `backup.sh`, `restore.sh`, and
`proxy/` in a directory of their own:

```bash
mkdir -p ~/services/runwisp
cd ~/services/runwisp
cp .env.example .env
chmod 600 .env
openssl rand -hex 24
```

Put the generated string in `RUNWISP_PASSWORD`. The variables are:

- `RUNWISP_VERSION`: the pinned image version;
- `RUNWISP_PORT`: the local port of the web UI and API;
- `RUNWISP_PASSWORD`: the password for both;
- `TZ`: the time zone of the schedules, for example `Europe/Berlin`. With the
  default, `0 3 * * *` means 03:00 UTC;
- `RUNWISP_CONFIG_DIR`: the directory with `runwisp.toml`;
- `RUNWISP_DATA_VOLUME`: the volume with the database and run output;
- `RUNWISP_TRUSTED_PROXIES`: the networks whose forwarded headers are trusted.
  Keep the default unless Docker uses other addresses on your server.

### 3. Start the container on a VPS

<!-- coverage:deployment-vps -->

```bash
docker compose pull
docker compose up -d --wait
docker compose exec runwisp runwisp list
docker compose exec runwisp runwisp run disk-space
```

`list` shows the `disk-space` task that ships with the recipe. `run` starts it
and prints its output. It fails when the disk is more than 90% full, so a
failure here can be a true one.

### 4. Open the web UI and add tasks

Use an SSH tunnel before the reverse proxy exists:

```bash
ssh -L 9477:127.0.0.1:9477 user@server.example
```

Open `http://localhost:9477` and sign in with `RUNWISP_PASSWORD`. The run you
started in the previous step is in the history.

Add a task or a service to `config/runwisp.toml`:

```toml
[tasks.clean-tmp]
cron = "0 3 * * *"
run = "find /tmp -type f -mtime +7 -print -delete"

[services.worker]
run = "/etc/runwisp/worker.sh"  # your own script in config/
```

A task runs on a schedule or by hand, and a service is kept running. Apply the
change without restarting the container:

```bash
docker compose exec runwisp runwisp reload
```

An invalid file is rejected with the reason, and the running configuration stays
as it was.

### 5. Give tasks the tools and files they need

A task that calls a missing program fails with `not found` and exit code 127. To
add programs, create a `Dockerfile` next to `compose.yaml`:

```dockerfile
ARG RUNWISP_VERSION
FROM runwisp/runwisp:${RUNWISP_VERSION}
RUN apk add --no-cache curl restic
```

Then create `compose.override.yaml`, which Docker Compose reads automatically.
Mount the directories your tasks work with in the same place:

```yaml
services:
  runwisp:
    image: runwisp-with-tools:${RUNWISP_VERSION}
    build:
      context: .
      args:
        RUNWISP_VERSION: ${RUNWISP_VERSION}
    volumes:
      - /srv/documents:/srv/documents:ro
```

```bash
docker compose build --pull
docker compose up -d --wait
```

Mount only what a task needs, and read-only where that is enough.

### Local network

<!-- coverage:deployment-lan -->

Keep the localhost bind and use an SSH tunnel. If the web UI must be visible on a
trusted LAN, replace `127.0.0.1` in `compose.yaml` with the server's LAN address,
such as `192.168.1.10`, and block port 9477 on the external interface. This
connection is plain HTTP: the password itself is not sent, but the session cookie
and run output can be read on the way.

### Domain and HTTPS

<!-- coverage:deployment-domain-https -->

The examples in `proxy/` forward `runwisp.example.com` to the local port. Replace
that name with your domain. Caddy obtains a certificate automatically; the Nginx
example expects Certbot files; the Traefik example uses a resolver named
`letsencrypt`. For Traefik running in a container, replace `127.0.0.1` with a
host gateway address that its container can reach.

Use a domain or subdomain of its own. RunWisp does not work under a path such as
`example.com/runwisp/`.

RunWisp marks the session cookie as `Secure` and limits login attempts per
visitor only when it trusts the proxy. A proxy on the host reaches the container
as the Docker network gateway, which the default `RUNWISP_TRUSTED_PROXIES`
covers. If a notification says that proxy headers come from an untrusted address,
look the network up and put it in `.env`:

```bash
docker network inspect runwisp_default --format '{{(index .IPAM.Config 0).Subnet}}'
```

### Backup

<!-- coverage:backup -->

```bash
chmod +x backup.sh restore.sh
./backup.sh
```

The `runwisp-data` volume holds the SQLite database and the output of every run.
The script stops RunWisp so that the database files are consistent, archives the
volume together with `config/`, and starts RunWisp again if it was running.
Tasks running at that moment are stopped, and their runs are recorded that way,
so choose a quiet time.

Keep an encrypted copy off the server, along with `.env`, which the archive does
not contain. Data your tasks work with is not part of this backup either.

### Restore

<!-- coverage:restore -->

Restoring replaces the database, the run output, and `config/`:

```bash
./restore.sh ./backups/runwisp-YYYYMMDDTHHMMSS.NNNNNNNNNZ.tar.gz
docker compose exec runwisp runwisp list
```

The script rejects anything that is not a RunWisp backup, records whether
RunWisp is running, and prints the path of a safety backup of the current state.
It extracts the archive into a temporary location and checks the required files
before replacing anything. If extraction or replacement fails, it rolls back to
the previous files and keeps the service in the state it was in before the
restore. A running instance is started again; a stopped instance stays stopped.
On a new server, prepare the recipe files and `.env` before running it, then
start the service with `docker compose up -d --wait`; use the same command after
a restore when the instance was stopped. Afterward, sign in and check that your
tasks and their history are there.

### Update

<!-- coverage:update -->

Back up the instance, read the
[changelog](https://github.com/runwisp/runwisp/blob/main/CHANGELOG.md), change
`RUNWISP_VERSION` in `.env`, then recreate the container:

```bash
./backup.sh
docker compose pull
docker compose up -d --wait
docker compose logs --tail=100 runwisp
```

If you added tools in step 5, run `docker compose build --pull` instead of
`docker compose pull`. RunWisp migrates the database on startup. Start one task
by hand and check that the old history opens.

### Rollback

<!-- coverage:rollback -->

Put the previous `RUNWISP_VERSION` back in `.env` and run `docker compose up -d`.
If the newer version changed the database, the older one refuses to open it and
the log says `database schema version … is newer than this binary supports`. In
that case keep the older version selected and restore the pre-update archive:

```bash
./restore.sh ./backups/runwisp-YYYYMMDDTHHMMSS.NNNNNNNNNZ.tar.gz
docker compose up -d --wait
```

Runs recorded after that backup are lost.

### Complete removal

<!-- coverage:removal -->

`docker compose down` stops RunWisp and keeps its data. To remove everything,
including backups stored in the recipe directory:

```bash
docker compose down
docker volume rm runwisp-data
rm -rf ~/services/runwisp
```

Sources: [Docker image](https://docs.runwisp.com/getting-started/docker/),
[configuration reference](https://docs.runwisp.com/configuration/overview/),
[authentication and reverse proxies](https://docs.runwisp.com/operations/auth/),
and [what to back up](https://docs.runwisp.com/operations/autostart/#back-up-and-move).
