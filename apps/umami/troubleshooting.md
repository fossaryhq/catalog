## Startup or healthcheck failure

Run `docker compose ps --all` and `docker compose logs --tail=200 umami db`. Check free disk and RAM with `df -h` and `free -m`. Confirm `.env` sets all three secrets (`APP_SECRET`, `TWO_FACTOR_ENCRYPTION_KEY`, `UMAMI_DB_PASSWORD`) and that the database password contains only letters and digits. `docker compose config --quiet` checks interpolation; avoid sharing the full rendered configuration because it contains secrets.

## Sign-in fails or sessions end on restart

Sessions are signed with `APP_SECRET`. If you changed or lost it, everyone is signed out and must sign in again — that is expected, not data loss. The sign-in page answering while the API rejects the seeded password usually means the password was already changed, or the database volume is a different one than you think (`docker volume ls`). Behind HTTPS the cookies are secure: open the exact public origin, not `http://` on the host port.

## Statistics stay empty

Page views arrive only from websites whose HTML loads `script.js` from this Umami origin with the correct `data-website-id`. Check the browser network tab on a tracked site: blocked scripts, a wrong hostname, or an ad-blocker hiding the request all look like "Umami is down". Open the dashboard for the website and confirm the domain matches. Bot traffic is filtered by Umami, so your own test visits with a normal browser user-agent are the reliable check. There may be a minute of delay before a fresh event appears in charts.

## Tracker script blocked or wrong origin

`script.js` is served from the same origin as the dashboard. If you moved Umami to a new hostname, update the snippet on every website; old snippets keep reporting to the old address. Behind a proxy, forward `Host` and `X-Forwarded-Proto` so Umami builds correct URLs, and confirm the public URL ends at this instance (`curl -fsS https://umami.example.com/api/heartbeat`).

## Two-factor codes rejected after a restore

TOTP secrets are encrypted with `TWO_FACTOR_ENCRYPTION_KEY` from the `.env` that was active when they were enrolled. Restoring a database dump without the matching `.env` (the archived `configuration.env` in the backup) makes valid codes fail. Restore the matching key, or have an administrator reset two-factor authentication for the affected account.

## Backup or restore failed

Read the error before retrying: restore validates the archive first and changes nothing on a malformed archive. If the dump is truncated, take a new backup while Umami is stopped (`docker compose stop umami`, then `./backup.sh` still works through the stopped app service). If replacement failed midway, keep Umami stopped, verify the archive with `tar -tf`, and restore again from a known-good copy. Do not delete the safety backup until sign-in and statistics are verified.
