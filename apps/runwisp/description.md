RunWisp runs cron jobs and long-running services from one TOML file and keeps
the exit code, duration, and output of every run. The web UI shows what ran,
what failed, and what it printed, follows live output, and starts or stops a
task by hand. The same daemon also has a terminal UI and a REST API.

It suits anyone whose crontab grew past the point where failures get noticed,
and people who run cron next to supervisord and want one tool for both. Failed
runs can be retried and reported to Slack, Discord, Telegram, email, ntfy,
Gotify, or a webhook. Tasks are independent of each other: a pipeline with
dependencies between steps is a job for a workflow engine instead.

> Tasks run inside the RunWisp container, not on the host. The image has a
> shell, BusyBox tools, `bash`, and time zone data. Anything else a task calls,
> such as `curl`, `restic`, or `pg_dump`, has to be added to the image. The
> installation guide shows how.

Tasks are defined only in `config/runwisp.toml`. The web UI cannot edit them, so
the file can live in Git and a change is a reviewable diff.

<!-- coverage:security-assessment -->

### Security assessment

The recipe publishes RunWisp on `127.0.0.1`, requires a password, sets
`no-new-privileges`, and adds no capabilities beyond Docker's default set, no
host networking, and no Docker socket. Public access belongs behind an HTTPS reverse proxy.

RunWisp executes shell commands by design. The web UI and the API start only
tasks that already exist in `runwisp.toml`, but anyone who can write to
`config/` can run any command inside the container. The container runs as root,
which RunWisp needs to run a task as another user. Limit write access to the
recipe directory.

Run output is stored as printed. A task that prints a token leaves it in the
history and in every backup.

RunWisp asks its vendor for a newer release every few hours and sends its
version, operating system, CPU architecture, and installation type. Set
`check_updates = false` under `[daemon]` in `runwisp.toml` to turn that off.

The official image also has a `-docker` variant for running commands in other
containers through the Docker socket. This recipe does not use it: access to
the socket is equivalent to root on the host.
