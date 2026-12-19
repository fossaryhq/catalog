### The container keeps restarting

RunWisp does not start with an invalid configuration:

```bash
docker compose ps --all
docker compose logs --tail=50 runwisp
```

Fix `config/runwisp.toml` and check it without starting anything:

```bash
docker compose run --rm runwisp runwisp validate
docker compose up -d --wait
```

If the log says that the database schema is newer than this binary supports, an
older image is reading data from a newer one. Follow the rollback section of the
installation guide.

### A task fails with `not found` and exit code 127

The program is not in the image. Check what the container has:

```bash
docker compose exec runwisp sh -c 'command -v curl'
```

Add the program as described in step 5 of the installation guide. A program
installed on the host is not visible to tasks.

### A task cannot find a file that exists on the server

Tasks see the container's file system. Mount the directory in
`compose.override.yaml`, run `docker compose up -d`, and use the path from inside
the container in `run`.

### A task runs at the wrong hour

Schedules follow `TZ`, which is UTC by default. The startup log names the zone in
use:

```bash
docker compose logs runwisp | grep 'scheduler timezone'
```

Change `TZ` in `.env` and recreate the container with `docker compose up -d`.

### A change in `runwisp.toml` has no effect

RunWisp reads the file again only when asked:

```bash
docker compose exec runwisp runwisp reload
```

The command prints what was added, changed, or removed, or why the file was
rejected.

### Sign-in fails after changing the password

The password comes from `.env` when the container is created, so `docker compose
restart` keeps the old one. Recreate the container:

```bash
docker compose up -d
```

After several wrong attempts RunWisp makes you wait before the next one, up to 90
seconds. Commands through `docker compose exec` need no password and keep
working.

### Port 9477 is taken

Change `RUNWISP_PORT` in `.env`, recreate the container with `docker compose up
-d`, and update the port in the reverse proxy. Leave the bind on `127.0.0.1`.

### The disk fills up

The recipe keeps the last 200 runs of each task. A task that prints a lot can
still use much space. Look at the sizes:

```bash
docker compose exec runwisp du -sh /var/lib/runwisp/logs
```

Lower `keep_runs` in `config/runwisp.toml`, or cap all output with `max_size` in
the [`[storage]` section](https://docs.runwisp.com/configuration/storage/), then
reload.
