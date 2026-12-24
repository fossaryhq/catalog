## Установка

<!-- coverage:installation -->

Нужен Linux-сервер с Docker Engine, Docker Compose 2.24 или новее и `openssl`. Скачайте файлы рецепта в один каталог и выполните:

```bash
cp .env.example .env
sed -i "s/^SHLINK_API_KEY=.*/SHLINK_API_KEY=$(openssl rand -hex 32)/" .env
sed -i "s/^SHLINK_DB_PASSWORD=.*/SHLINK_DB_PASSWORD=$(openssl rand -hex 24)/" .env
docker compose up -d --wait --wait-timeout 300
```

Короткие ссылки и API отвечают на `http://127.0.0.1:8080`, веб-клиент — на `http://127.0.0.1:8081`. Откройте веб-клиент и добавьте сервер с адресом `http://localhost:8080` и ключом `SHLINK_API_KEY` из `.env`. Ключ читается только при первом запуске, пока база пуста.

Ссылку можно создать и из командной строки:

```bash
docker compose exec shlink shlink short-url:create https://example.com/a-long-address
```

## VPS

<!-- coverage:deployment-vps -->

Оставьте оба порта на loopback. Чтобы попробовать со своего компьютера, откройте SSH-туннель: `ssh -L 8080:127.0.0.1:8080 -L 8081:127.0.0.1:8081 user@your-server`.

## Домашняя сеть

<!-- coverage:deployment-lan -->

Поставьте на том же хосте обратный прокси с сертификатом, задайте в `SHLINK_DEFAULT_DOMAIN` имя, которым пользуются другие устройства, и `SHLINK_HTTPS=true`. Веб-клиент, открытый по HTTPS, может обращаться только к серверу, который тоже работает по HTTPS.

## Домен и HTTPS

<!-- coverage:deployment-domain-https -->

Сначала выберите короткий домен: он попадёт в каждую выданную ссылку. Задайте его в `.env`:

```bash
SHLINK_DEFAULT_DOMAIN=s.example.com
SHLINK_HTTPS=true
```

```bash
docker compose up -d --wait --wait-timeout 300
```

Затем возьмите один из примеров в `proxy/`: `Caddyfile` получает сертификаты сам, `nginx.conf` ждёт их от Certbot, а `traefik.yaml` — конфигурация файлового провайдера. Второе имя хоста — для веб-клиента; держите его за VPN или прокси с авторизацией.

## Резервная копия

<!-- coverage:backup -->

```bash
bash backup.sh
```

Скрипт ненадолго останавливает Shlink и пишет `backups/shlink-<time>.tar` с дампом PostgreSQL, `.env` и `compose.yaml`. В архиве лежат API-ключ и пароль базы, поэтому зашифруйте его и скопируйте с сервера.

## Восстановление

<!-- coverage:restore -->

Один раз запустите рецепт, затем:

```bash
bash restore.sh backups/shlink-<time>.tar
```

Скрипт проверяет архив, делает страховочную копию, загружает дамп одной транзакцией и ждёт, пока Shlink станет здоровым. `.env` из архива не применяется; сравните его с текущим.

## Обновление

<!-- coverage:update -->

Прочитайте [заметки об обновлении](https://github.com/shlinkio/shlink/blob/main/UPGRADE.md), затем:

```bash
bash backup.sh
# укажите в .env новую версию SHLINK_VERSION
docker compose pull
docker compose up -d --wait --wait-timeout 300
```

Веб-клиент версионируется отдельно; при его обновлении меняйте `SHLINK_WEB_CLIENT_VERSION`.

## Откат

<!-- coverage:rollback -->

Не запускайте старую версию на базе, которую уже мигрировала новая. Верните в `SHLINK_VERSION` прежний выпуск, пересоздайте контейнеры и восстановите копию, сделанную перед обновлением:

```bash
docker compose up -d
bash restore.sh backups/shlink-<time>.tar
```

## Удаление

<!-- coverage:removal -->

```bash
docker compose down
```

Ссылки при этом сохраняются. `docker compose down --volumes` удаляет их; сначала сделайте копию. Уже выданные ссылки перестанут работать вместе с сервером.
