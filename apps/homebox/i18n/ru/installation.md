## Установка

<!-- coverage:installation -->

Нужен Linux-хост с Docker Engine и Docker Compose 2.24 или новее. Скачайте файлы рецепта в один каталог и выполните:

```bash
cp .env.example .env
openssl rand -base64 48
```

Запишите полученное значение в `HOMEBOX_API_KEY_PEPPER` в `.env`, временно задайте `HOMEBOX_ALLOW_REGISTRATION=true` и запустите Homebox:

```bash
docker compose up -d --wait --wait-timeout 300
```

Откройте `http://127.0.0.1:7745` и зарегистрируйте аккаунт. Затем задайте `HOMEBOX_ALLOW_REGISTRATION=false` и повторите команду `up`. Членов семьи потом можно пригласить из настроек.

Начните с мест хранения, затем добавляйте в них предметы. Homebox умеет импортировать и CSV-файл.

## VPS

<!-- coverage:deployment-vps -->

Оставьте порт на loopback и регистрируйтесь через SSH-туннель: `ssh -L 7745:127.0.0.1:7745 user@your-server`. Публикуйте сервис только за HTTPS.

## Домашняя сеть

<!-- coverage:deployment-lan -->

Чтобы пользоваться Homebox с телефона или другого компьютера, поставьте на тот же хост обратный прокси с сертификатом, а порт 7745 оставьте на loopback. Для сканирования QR-этикеток телефоном этот адрес должен быть ему доступен.

## Домен и HTTPS

<!-- coverage:deployment-domain-https -->

Возьмите один из примеров в `proxy/`: `Caddyfile` сам получает сертификат, `nginx.conf` ждёт сертификат от Certbot, `traefik.yaml` — конфигурация для file provider. Затем разрешите Homebox доверять заголовкам прокси:

```bash
HOMEBOX_TRUST_PROXY=true
```

```bash
docker compose up -d --wait --wait-timeout 300
```

## Резервное копирование

<!-- coverage:backup -->

```bash
bash backup.sh
```

Скрипт ненадолго останавливает Homebox и пишет `backups/homebox-<время>.tar` с томом данных, `.env` и `compose.yaml`. Зашифруйте архив и скопируйте на другой сервер.

## Восстановление

<!-- coverage:restore -->

Один раз запустите рецепт, затем:

```bash
bash restore.sh backups/homebox-<время>.tar
```

Скрипт проверяет архив, делает страховочную копию, заменяет данные и ждёт, пока Homebox станет healthy. `.env` из архива не применяется; сохраните прежний `HOMEBOX_API_KEY_PEPPER`, чтобы API-ключи продолжали работать.

## Обновление

<!-- coverage:update -->

Прочитайте [заметки о релизах](https://github.com/sysadminsmedia/homebox/releases), затем:

```bash
bash backup.sh
# укажите новый релиз в HOMEBOX_VERSION в .env
docker compose pull
docker compose up -d --wait --wait-timeout 300
```

## Откат

<!-- coverage:rollback -->

Не запускайте старую версию на базе, которую уже мигрировала новая. Верните в `HOMEBOX_VERSION` прежний релиз, пересоздайте контейнер и восстановите копию, сделанную перед обновлением:

```bash
docker compose up -d
bash restore.sh backups/homebox-<время>.tar
```

## Удаление

<!-- coverage:removal -->

```bash
docker compose down
```

Инвентарь сохраняется. `docker compose down --volumes` удалит его; сначала сделайте копию.
