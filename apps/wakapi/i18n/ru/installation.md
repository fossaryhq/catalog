# Установка Wakapi

<!-- coverage:installation -->
## Подготовка Linux-сервера

Используйте 64-битные Ubuntu 22.04+ или Debian 12+ с Docker Engine и Docker Compose 2.24 или новее. Планируйте 1 ядро CPU, 256 МБ RAM (рекомендуется 512 МБ) и 2 ГБ диска плюс место под историю heartbeat'ов.

```bash
mkdir -p ~/services/wakapi
cd ~/services/wakapi
# Скопируйте сюда все файлы рецепта, включая proxy/, backup.sh и restore.sh.
cp .env.example .env
chmod 600 .env
openssl rand -hex 32        # результат в WAKAPI_PASSWORD_SALT
openssl rand -base64 32     # результат в WAKAPI_COOKIE_KEY
```

Храните оба сгенерированных значения в секрете. `WAKAPI_PASSWORD_SALT` добавляется к паролям: смена значения позже ломает существующий локальный вход. `WAKAPI_COOKIE_KEY` сохраняет сессии после перезапуска. Сохраните оба значения вместе с внешней резервной копией.

| Параметр | Назначение |
| --- | --- |
| `WAKAPI_VERSION` | Точный тег образа, изначально `2.19.1`. |
| `WAKAPI_PORT` | Локальный порт на loopback, по умолчанию `3000`. |
| `WAKAPI_PUBLIC_URL` | Канонический URL в браузере для ссылок и callback OIDC; за прокси укажите внешний HTTPS-адрес. |
| `WAKAPI_PASSWORD_SALT` | Обязательная соль паролей; сгенерируйте один раз командой `openssl rand -hex 32`. |
| `WAKAPI_COOKIE_KEY` | Обязательный base64-ключ сессий; сгенерируйте один раз командой `openssl rand -base64 32`. |
| `WAKAPI_ALLOW_SIGNUP` | Оставляйте `false`; включайте только на короткое время создания первого аккаунта. |
| `WAKAPI_INSECURE_COOKIES` | `true` для прямого доступа `http://localhost`; за HTTPS ставьте `false`. |
| `WAKAPI_LEADERBOARD_ENABLED` | Публичный leaderboard; по умолчанию выключен. |
| `WAKAPI_DATA_VOLUME` | Именованный том с базой SQLite в `/data/wakapi.db`. |
| `TZ` | Часовой пояс контейнера в формате IANA, по умолчанию `Etc/UTC`. |
| `WAKAPI_BACKUP_DIR` | Необязательный абсолютный каталог копий; пустое значение использует `backups/` рядом с рецептом. |

Скрипты читают `.env` как доверенную shell-конфигурацию; держите файл закрытым. Том данных содержит всё состояние приложения: аккаунты, API-ключи, heartbeat'ы, сводки и настройки.

## Запуск и создание администратора

Создайте первый аккаунт через короткое окно настройки. Поставьте `WAKAPI_ALLOW_SIGNUP=true` в `.env`, затем:

```bash
docker compose config --quiet
docker compose pull
docker compose up -d --wait --wait-timeout 300
curl --fail http://127.0.0.1:3000/api/health
```

Endpoint здоровья отвечает `app=1` и `db=1` на двух строках. С другого компьютера сначала выполните `ssh -L 3000:127.0.0.1:3000 user@server`, откройте `http://localhost:3000/signup` и создайте аккаунт. Имя пользователя не может содержать пробелы и быть `current`; паролю нужно минимум шесть символов. Email необязателен, но если он указан, у домена должна быть MX-запись. Первый пользователь становится администратором; учётной записи или пароля по умолчанию нет.

Сразу закройте регистрацию: поставьте `WAKAPI_ALLOW_SIGNUP=false` и пересоздайте контейнер:

```bash
docker compose up -d --wait --wait-timeout 300
```

Повторная регистрация теперь отвечает HTTP 403. Войдите и скопируйте API-ключ из меню аккаунта или **Settings → API Keys**. Настройте плагин редактора, совместимый с WakaTime:

```ini
[settings]
api_url = http://localhost:3000/api
api_key = YOUR_API_KEY
```

Для доступа из интернета используйте HTTPS-адрес с `/api` в конце `api_url`. API приложения принимает `Authorization: Basic <base64(api_key)>` без двоеточия и пароля, а для API-маршрутов также `?api_key=`.

## VPS

<!-- coverage:deployment-vps -->

Сначала создайте аккаунт через туннель. Укажите `WAKAPI_PUBLIC_URL=https://wakapi.example.com`, настройте HTTPS-прокси и пропускайте через firewall хоста только SSH и нужные HTTPS-порты. Порт 3000 оставьте на loopback. Шифруйте резервные копии и храните их вне сервера.

## Доверенная локальная сеть

<!-- coverage:deployment-lan -->

Для личного доступа используйте SSH-туннель. Для общего доступа из LAN поставьте перед loopback-портом HTTPS-прокси и задайте `WAKAPI_PUBLIC_URL` равным адресу, который открывают пользователи. Если переносите публикацию на конкретный приватный IP, ограничьте его firewall и не открывайте широко обычный HTTP-порт. После первого аккаунта регистрация остаётся закрытой.

## Домен и HTTPS

<!-- coverage:deployment-domain-https -->

Направьте DNS-имя на сервер и возьмите один пример из `proxy/`: Caddy автоматически получает сертификаты, Nginx ждёт пути к сертификатам, а Traefik использует точку входа `websecure` и resolver `letsencrypt`. Примеры проксируют на `127.0.0.1:3000`; контейнерному прокси нужна общая сеть и внутренний порт 3000.

Перед пересозданием контейнера задайте внешние значения:

```dotenv
WAKAPI_PUBLIC_URL=https://wakapi.example.com
WAKAPI_INSECURE_COOKIES=false
```

```bash
docker compose up -d --wait --wait-timeout 300
curl --fail https://wakapi.example.com/api/health
```

`WAKAPI_PUBLIC_URL` задаёт адреса ссылок и callback OIDC. Проверьте, что анонимный запрос к `/summary` перенаправляется на страницу входа, а повторная регистрация возвращает 403.

## Резервное копирование

<!-- coverage:backup -->

```bash
./backup.sh
```

Скрипт останавливает запись и упаковывает `/data`, рабочий `.env` и Compose-файл в один архив с правами 600 в `backups/wakapi-<timestamp>.tar` (или в `WAKAPI_BACKUP_DIR`). Запущенное приложение снова стартует; остановленное остаётся остановленным. Шифруйте архив и копируйте его вне сервера: внутри аккаунты, API-ключи, история программирования и секреты развёртывания. CSV-экспорт heartbeat'ов не заменяет серверную копию.

## Восстановление

<!-- coverage:restore -->

**Восстановление заменяет весь том `/data`.** Используйте только доверенные архивы и соответствующую версию приложения. На новом хосте скопируйте рецепт и сравните архивные `configuration.env` и `compose.yaml` с рабочими файлами, особенно `WAKAPI_PASSWORD_SALT` и `WAKAPI_COOKIE_KEY`. Архивная конфигурация автоматически не применяется.

```bash
docker compose up -d --wait --wait-timeout 300
./restore.sh ./backups/wakapi-TIMESTAMP.tar
curl --fail http://127.0.0.1:3000/api/health
```

Скрипт проверяет содержимое до замены, создаёт страховочную копию, останавливает приложение, заменяет том и ждёт готовности. Неполный или неверный архив отклоняется. Войдите, проверьте наличие проектов и heartbeat'ов и убедитесь, что сохранённый API-ключ всё ещё работает. Smoke-тест на amd64 удаляет исходный том перед восстановлением и проверяет эти операции.

## Обновление

<!-- coverage:update -->

Прочитайте [примечания к релизу](https://github.com/muety/wakapi/releases), создайте копию и перенесите её вне сервера. Поставьте в `WAKAPI_VERSION` проверенный точный тег, затем:

```bash
docker compose pull
docker compose up -d --wait --wait-timeout 300
docker compose logs --tail=100 wakapi
```

Миграции базы данных выполняются при старте. После смены версии или миграции проверьте endpoint здоровья, войдите и отправьте тестовый heartbeat. Никогда не используйте `latest`; сохраняйте предыдущий архив и тег для отката.

## Откат

<!-- coverage:rollback -->

Не запускайте старый образ на мигрированной базе. Сохраните копию до обновления, остановите приложение, верните в `WAKAPI_VERSION` прежний точный тег, скачайте образ и создайте контейнер, не запуская его на новых данных:

```bash
docker compose stop wakapi
# Укажите в WAKAPI_VERSION прежний точный тег; сверьте секреты .env с заметками к копии.
docker compose pull wakapi
docker compose create wakapi
./restore.sh ./backups/wakapi-BEFORE-UPDATE.tar
```

Скрипт восстановления создаёт страховочную копию, заменяет `/data` подходящим состоянием до обновления и запускает старый образ на восстановленной базе. Проверьте вход, список проектов и API-heartbeat.

## Остановка и удаление

<!-- coverage:removal -->

`docker compose down` удаляет контейнеры и сохраняет том данных. После проверки зашифрованной внешней копии `docker compose down --volumes` удаляет аккаунты, API-ключи и историю программирования. Удаление каталога рецепта также удаляет локальный `.env` и резервные копии.

Источники: [README Wakapi](https://github.com/muety/wakapi/blob/2.19.1/README.md), [справочник конфигурации](https://github.com/muety/wakapi/blob/2.19.1/config.default.yml), [Dockerfile](https://github.com/muety/wakapi/blob/2.19.1/Dockerfile), [релиз v2.19.1](https://github.com/muety/wakapi/releases/tag/2.19.1).
