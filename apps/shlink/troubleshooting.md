## The container does not become healthy

Run `docker compose ps --all` and `docker compose logs --tail=200 shlink database`. A password authentication error means `SHLINK_DB_PASSWORD` was changed after the database was created; put the old value back. The health endpoint is `/rest/health`.

## The API key is refused

`SHLINK_API_KEY` is read only when the database is empty. To make another key, run `docker compose exec shlink shlink api-key:generate`.

## The web client cannot connect to the server

The address you enter is used by your browser, not by the container: use `http://localhost:8080` or your short domain, never `http://shlink:8080`. A page opened over HTTPS cannot call a server over plain HTTP.

## Short links contain the wrong host

Set `SHLINK_DEFAULT_DOMAIN` and `SHLINK_HTTPS` and recreate the container. Links keep their short code; only the printed address changes.

## Visits have no location

Geolocation is off until `SHLINK_GEOLITE_LICENSE_KEY` holds a MaxMind licence key.

Sources: [Docker image](https://shlink.io/documentation/install-docker-image/), [README](https://github.com/shlinkio/shlink/blob/v5.2.1/README.md).
