# Ghost troubleshooting

Start with the container state and recent logs:

```bash
docker compose ps --all
docker compose logs --tail=200 ghost db
df -h
free -m
```

Never paste the output of `docker compose config` into a chat or issue: it contains the database passwords from `.env`.

## The first page or admin panel does not open

Check that port 2368 is bound to `127.0.0.1` with `docker compose port ghost 2368`. Ghost starts after MySQL passes its health check and may need up to a minute for migrations on the first boot. If the health check is failing, look for database connection errors in `docker compose logs ghost`: the password in `.env` must match the one MySQL was initialized with. Changing `GHOST_DB_PASSWORD` after the MySQL volume exists does not change the database password.

## The site uses the wrong host or links leave the domain

`GHOST_URL` is the canonical address Ghost puts into links, API responses and admin sign-in. Set it to the final URL without a trailing slash (`https://ghost.example.com`) and restart Ghost. A reverse proxy must forward the `Host` and `X-Forwarded-Proto` headers as in `proxy/nginx.conf`; otherwise Ghost may generate `http://127.0.0.1:2368` links.

## Sign-in asks for an email code and no mail arrives

Staff device verification is enabled when `GHOST_STAFF_DEVICE_VERIFICATION=true`. Without working SMTP, Ghost cannot deliver the code. For a single-owner instance without mail, set the variable to `false`, restart Ghost, and sign in through an SSH tunnel. Once SMTP is configured, turn verification back on. The same applies to password resets and staff invitations.

## Newsletters or password resets are not delivered

The recipe uses `mail__transport: Direct`, which sends mail straight from the container and is frequently blocked by hosting providers or spam filters. Configure an SMTP provider (for example the provider's host, port, user and password through a `compose.override.yaml`) and check the logs for `mail` errors. Newsletters do not go through SMTP at all: Ghost sends bulk email only through Mailgun, whose domain and API key are entered in the email newsletter settings of Ghost Admin.

## Database container restarts or reports authentication errors

Inspect `docker compose logs db`. The MySQL health check uses the application user from `.env`. If you changed database names or passwords after the first start, the existing MySQL volume keeps the old credentials; restore the `.env` values used at initialization or restore a matching backup instead of recreating only the database blindly.

## Backup or restore failed

`backup.sh` stops Ghost for the dump and restarts it afterwards. Make sure `docker compose ps` shows the database running and that the backup directory is writable. `restore.sh` rejects archives with absolute paths or links and creates a safety backup before replacing data. Restore needs both volumes free: check `docker volume ls` if a volume with the selected name is still attached to another project.
