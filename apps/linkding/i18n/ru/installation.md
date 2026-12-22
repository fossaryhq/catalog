# Установка linkding

<!-- coverage:installation -->
## Подготовка Linux-сервера

Используйте 64-разрядный Ubuntu 22.04+ или Debian 12+ с Docker Engine и Docker Compose 2.24 или новее. Рассчитывайте на 1 ядро CPU, 256 МБ RAM (рекомендуется 512 МБ) и 2 ГБ диска плюс место под превью и значки.

```bash
mkdir -p ~/services/linkding
cd ~/services/linkding
# Скопируйте сюда все файлы рецепта, включая proxy/, backup.sh и restore.sh.
cp .env.example .env
chmod 600 .env
openssl rand -hex 24        # результат запишите в LINKDING_SUPERUSER_PASSWORD
```

| Параметр | Значение |
| --- | --- |
| `LINKDING_VERSION` | Точный тег Docker, сначала `1.47.0`. |
| `LINKDING_PORT` | Порт хоста на loopback, по умолчанию `9090`. |
| `LINKDING_PUBLIC_URL` | Адрес, который люди открывают в браузере, например `https://links.example.com`. linkding считает его доверенным для форм; при несовпадении вход отвечает 403. |
| `LINKDING_SUPERUSER_NAME` | Имя первого администратора, по умолчанию `admin`. |
| `LINKDING_SUPERUSER_PASSWORD` | Обязателен. Пароль первого администратора; используется, только если пользователя с таким именем нет, и это проверяется при каждом запуске. |
| `LINKDING_DATA_VOLUME` | Именованный том с базой SQLite, значками, превью и ключом подписи сессий. |
| `TZ` | Часовой пояс контейнера в формате IANA, по умолчанию `Etc/UTC`. |
| `LINKDING_BACKUP_DIR` | Необязательный абсолютный каталог копий; пусто — `backups/` рядом с рецептом. |

Скрипты подключают `.env` как доверенную shell-конфигурацию, поэтому держите его закрытым. В томе лежит всё состояние приложения, включая `secretkey.txt`, которым подписываются сессии.

## Запуск и вход

```bash
docker compose config --quiet
docker compose pull
docker compose up -d --wait --wait-timeout 300
curl --fail http://127.0.0.1:9090/health
```

Эндпоинт здоровья отвечает `{"version": "1.47.0", "status": "healthy"}`. С другого компьютера сначала выполните `ssh -L 9090:127.0.0.1:9090 user@server`, откройте `http://localhost:9090/` и войдите с именем и паролем из `.env`; пока `LINKDING_PUBLIC_URL` равен `http://localhost:9090`, туннель работает как есть. Учётной записи по умолчанию и публичной регистрации нет. Смените пароль в **Settings → General → Change password**; значение в `.env` после этого игнорируется, но linkding проверяет имя пользователя при каждом запуске, поэтому не переименовывайте и не удаляйте этого пользователя, не изменив `LINKDING_SUPERUSER_NAME`: иначе следующий перезапуск снова создаст `admin` со старым паролем.

Других людей добавляйте в разделе администрирования (`/admin` → **Users**) или из командной строки:

```bash
docker compose exec linkding python manage.py createsuperuser --username=anna --email=anna@example.com
```

API-токен создаётся в **Settings → Integrations**. Официальное расширение для [Firefox](https://addons.mozilla.org/firefox/addon/linkding-extension/) или [Chrome](https://chrome.google.com/webstore/detail/linkding-extension/beakmhbijpdhipnjhnclmhgjlddhidpe) нужно направить на адрес сервера и этот токен. API принимает `Authorization: Token <токен>`.

## VPS

<!-- coverage:deployment-vps -->

Сначала войдите через туннель и смените пароль. Задайте `LINKDING_PUBLIC_URL=https://links.example.com`, настройте HTTPS-прокси и пропустите через брандмауэр хоста только SSH и нужные порты HTTPS. Порт 9090 оставьте на loopback. Шифруйте копии и храните одну вне сервера.

## Доверенная локальная сеть

<!-- coverage:deployment-lan -->

Для личного доступа используйте SSH-туннель. Для общего доступа в локальной сети поставьте перед loopback-портом HTTPS-прокси и задайте `LINKDING_PUBLIC_URL` равным адресу, который открывают люди. Если вы меняете публикуемый адрес на конкретный частный IP, ограничьте его брандмауэром и не открывайте обычный HTTP-порт широко. linkding не сохраняет закладки на внутренние адреса; чтобы сохранять страницы из локальной сети, разрешите нужные хосты параметром upstream `LD_ALLOWED_INTERNAL_HOSTS`, который рецепт не задаёт.

## Домен и HTTPS

<!-- coverage:deployment-domain-https -->

Направьте DNS-имя на сервер и возьмите один пример из `proxy/`: Caddy сам получает сертификаты, Nginx ждёт пути к сертификатам, а Traefik использует точку входа `websecure` и резолвер `letsencrypt`. Примеры проксируют на `127.0.0.1:9090`; прокси в контейнере нужны общая сеть и внутренний порт 9090.

Перед пересозданием контейнера задайте внешний адрес:

```dotenv
LINKDING_PUBLIC_URL=https://links.example.com
```

```bash
docker compose up -d --wait --wait-timeout 300
curl --fail https://links.example.com/health
```

Откройте адрес, войдите и убедитесь, что закладка сохраняется: неверный `LINKDING_PUBLIC_URL` проявляется как 403 на каждой форме.

## Резервное копирование

<!-- coverage:backup -->

```bash
./backup.sh
```

Скрипт останавливает linkding и архивирует весь том `/etc/linkding/data`, действующий `.env` и файл Compose в один архив с правами 600 в `backups/linkding-<метка времени>.tar` (или в `LINKDING_BACKUP_DIR`). Работавшее приложение запускается снова, уже остановленное остаётся остановленным. Зашифруйте архив и скопируйте его с сервера: в нём все закладки и заметки, API-токены и секреты развёртывания. Экспорт закладок из **Settings → General** резервной копией сервера не является.

## Восстановление

<!-- coverage:restore -->

**Восстановление заменяет весь том данных.** Используйте только доверенные архивы и ту же версию приложения. На новом хосте скопируйте рецепт и сравните `configuration.env` и `compose.yaml` из архива с действующими файлами; настройки из архива автоматически не применяются.

```bash
docker compose up -d --wait --wait-timeout 300
./restore.sh ./backups/linkding-МЕТКА.tar
curl --fail http://127.0.0.1:9090/health
```

Скрипт проверяет содержимое до замены, делает страховочную копию, останавливает приложение, заменяет том и ждёт здоровья. Неверный или неполный архив отклоняется. Войдите, проверьте закладки, теги и заметки и убедитесь, что API-токен по-прежнему работает. Проверка на amd64 удаляет исходный том перед восстановлением и сверяет закладку с тегами и заметкой, а также вход администратора.

## Обновление

<!-- coverage:update -->

Прочитайте [заметки о выпуске](https://github.com/sissbruecker/linkding/releases), сделайте копию и сохраните её вне сервера. Задайте в `LINKDING_VERSION` проверенный точный тег (в теге Docker нет ведущей `v`), затем:

```bash
docker compose pull
docker compose up -d --wait --wait-timeout 300
docker compose logs --tail=100 linkding
```

Миграции базы выполняются при запуске. После смены версии или миграции проверьте эндпоинт здоровья, войдите и сохраните тестовую закладку. Не используйте `latest`; держите прежний архив и тег для отката.

## Откат

<!-- coverage:rollback -->

Не запускайте старый образ на уже мигрированной базе. Сохраните копию перед обновлением, остановите приложение, верните в `LINKDING_VERSION` предыдущий точный тег, скачайте образ и создайте контейнер, не запуская его на новых данных:

```bash
docker compose stop linkding
# Верните в LINKDING_VERSION предыдущий точный тег.
docker compose pull linkding
docker compose create linkding
./restore.sh ./backups/linkding-ДО-ОБНОВЛЕНИЯ.tar
```

Скрипт восстановления делает страховочную копию, заменяет данные состоянием перед обновлением и запускает старый образ на восстановленной базе. Проверьте вход, список закладок и вызов API.

## Остановка и удаление

<!-- coverage:removal -->

`docker compose down` удаляет контейнеры, но оставляет том данных. После проверки зашифрованной копии вне сервера `docker compose down --volumes` удаляет все закладки, заметки и токены. Удаление каталога рецепта убирает и локальные `.env` с копиями.

Источники: [установка linkding](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/installation.md), [параметры](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/options.md), [резервные копии](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/backups.md), [администрирование](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/admin.md), [API](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/api.md), [расширение для браузера](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/browser-extension.md), [релиз v1.47.0](https://github.com/sissbruecker/linkding/releases/tag/v1.47.0).
