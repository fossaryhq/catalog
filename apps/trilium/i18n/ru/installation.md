## Установка

<!-- coverage:installation -->

Нужен Linux-хост с Docker Engine и Docker Compose 2.24 или новее. Скачайте файлы рецепта в один каталог и выполните:

```bash
cp .env.example .env
docker compose up -d --wait --wait-timeout 300
```

Откройте `http://127.0.0.1:8080`. Экран настройки предложит создать новую базу знаний, восстановить копию или синхронизироваться с другим экземпляром. Выберите новую и задайте длинный пароль. Сделайте это раньше, чем до порта доберётся кто-то ещё.

Чтобы подключить настольное приложение, установите его со [страницы релизов](https://github.com/TriliumNext/Trilium/releases), выберите синхронизацию с существующим сервером и укажите адрес и пароль.

## VPS

<!-- coverage:deployment-vps -->

Оставьте порт на loopback и пройдите настройку через SSH-туннель: `ssh -L 8080:127.0.0.1:8080 user@your-server`. Публикуйте сервер только за HTTPS.

## Домашняя сеть

<!-- coverage:deployment-lan -->

Чтобы пользоваться Trilium с других устройств, поставьте на тот же хост обратный прокси с сертификатом, а порт 8080 оставьте на loopback.

## Домен и HTTPS

<!-- coverage:deployment-domain-https -->

Возьмите один из примеров в `proxy/`: `Caddyfile` сам получает сертификат, `nginx.conf` ждёт сертификат от Certbot, `traefik.yaml` — конфигурация для file provider. Живая синхронизация идёт по WebSocket, поэтому собственный прокси должен передавать заголовки upgrade. Затем разрешите Trilium доверять прокси:

```bash
TRILIUM_TRUSTED_PROXY=loopback,uniquelocal
```

```bash
docker compose up -d --wait --wait-timeout 300
```

## Резервное копирование

<!-- coverage:backup -->

```bash
bash backup.sh
```

Скрипт ненадолго останавливает Trilium и пишет `backups/trilium-<время>.tar` с каталогом данных, `.env` и `compose.yaml`. В архиве все ваши заметки, поэтому зашифруйте его и скопируйте на другой сервер.

## Восстановление

<!-- coverage:restore -->

Один раз запустите рецепт, затем:

```bash
bash restore.sh backups/trilium-<время>.tar
```

Скрипт проверяет архив, делает страховочную копию, заменяет данные и ждёт, пока Trilium станет healthy. `.env` из архива не применяется; сравните его с текущим.

## Обновление

<!-- coverage:update -->

Прочитайте [заметки о релизах](https://github.com/TriliumNext/Trilium/releases), затем:

```bash
bash backup.sh
# укажите новый релиз в TRILIUM_VERSION в .env
docker compose pull
docker compose up -d --wait --wait-timeout 300
```

Если настольное приложение перестало синхронизироваться, обновите и его.

## Откат

<!-- coverage:rollback -->

Не запускайте старую версию на базе, которую уже мигрировала новая. Верните в `TRILIUM_VERSION` прежний релиз, пересоздайте контейнер и восстановите копию, сделанную перед обновлением:

```bash
docker compose up -d
bash restore.sh backups/trilium-<время>.tar
```

## Удаление

<!-- coverage:removal -->

```bash
docker compose down
```

Заметки сохраняются. `docker compose down --volumes` удалит их; сначала сделайте копию.
