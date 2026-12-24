## The container does not become healthy

Run `docker compose ps --all` and `docker compose logs --tail=200 homebox`. A message about `auth.api_key_pepper` means `HOMEBOX_API_KEY_PEPPER` is shorter than 32 characters. The health endpoint is `/api/v1/status`.

## Registration answers that it is disabled

That is the default. Set `HOMEBOX_ALLOW_REGISTRATION=true`, recreate the container, register, then turn it off again.

## Permission errors on the data directory

The rootless image runs as user 65532. Keep the named volume, or make a host directory writable for that user.

## Login or cookies misbehave behind a proxy

Set `HOMEBOX_TRUST_PROXY=true` and forward `X-Forwarded-Proto`, as `proxy/nginx.conf` does.

Sources: [configuration](https://homebox.software/en/quick-start/configure/), [proxy setup](https://homebox.software/en/quick-start/configure/proxy/).
