## Контейнер не становится здоровым

Выполните `docker compose ps --all`, `docker compose logs --tail=200 linkding` и `docker compose config --quiet`. Проверьте точный тег образа, свободное место на диске и что в `.env` задан `LINKDING_SUPERUSER_PASSWORD`: при пустом значении Compose не запустится. Эндпоинт здоровья — `/health`, он отвечает `{"version": "1.47.0", "status": "healthy"}`; первый запуск может занять минуту, пока идут миграции. Для `/etc/linkding/data` используйте именованный том, а не каталог хоста с неподходящими правами.

## Вход или любая форма отвечает 403

linkding проверяет origin каждой отправляемой формы. Задайте `LINKDING_PUBLIC_URL` равным адресу из строки браузера (схема, хост и нестандартный порт, без пути), пересоздайте контейнер через `docker compose up -d --wait --wait-timeout 300` и убедитесь, что прокси передаёт `Host` и `X-Forwarded-Proto`. Когда прокси уже стоит, открывайте HTTPS-адрес, а не loopback.

## Не подходит пароль администратора

`LINKDING_SUPERUSER_PASSWORD` создаёт только первую учётную запись; когда она существует, правка `.env` ничего не меняет. Сбросьте пароль из командной строки:

```bash
docker compose exec linkding python manage.py changepassword admin
```

Если вы меняли `LINKDING_SUPERUSER_NAME`, подставьте это имя вместо `admin`.

## У закладки нет заголовка или превью

linkding получает каждую страницу с сервера. Проверьте, что сервер достаёт до сайта, и повторите; сайт, который отвечает автоматическим запросам проверкой, оставит заголовок пустым. Значки и превью включаются для каждого пользователя в **Settings → General**, а значки берутся у сервиса Google. Адреса во внутренних сетях отклоняются, пока вы не добавите их в параметр upstream `LD_ALLOWED_INTERNAL_HOSTS`, который рецепт не задаёт.

## API отвечает 401

Передавайте `Authorization: Token <токен>` с токеном из **Settings → Integrations** и вызывайте путь с завершающим слэшем, например `/api/bookmarks/`. Токен показывается один раз при создании.

## После восстановления нет данных

Используйте ту же версию приложения и полный архив из `backup.sh`. Экспорт закладок или файл SQLite, скопированный во время записи, полной копией не являются. Проверьте действующие `.env` и `compose.yaml`; настройки из архива автоматически не применяются. Если контейнер не может писать в том, осмотрите его через `docker inspect`, проверьте `df -h` и `free -m` и сохраните том, прежде чем повторять.

Источники: [параметры linkding](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/options.md), [устранение неполадок](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/troubleshooting.md), [API](https://github.com/sissbruecker/linkding/blob/v1.47.0/docs/src/content/docs/api.md).
