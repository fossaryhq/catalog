## Контейнер не становится healthy

Выполните `docker compose ps --all` и `docker compose logs --tail=200 homebox`. Сообщение про `auth.api_key_pepper` означает, что `HOMEBOX_API_KEY_PEPPER` короче 32 символов. Эндпоинт здоровья — `/api/v1/status`.

## При регистрации пишет, что она отключена

Так настроено по умолчанию. Задайте `HOMEBOX_ALLOW_REGISTRATION=true`, пересоздайте контейнер, зарегистрируйтесь и выключите снова.

## Ошибки прав на каталог данных

Rootless-образ работает от пользователя 65532. Оставьте именованный том или дайте каталогу на хосте права на запись этому пользователю.

## За прокси не работает вход или cookie

Задайте `HOMEBOX_TRUST_PROXY=true` и передавайте `X-Forwarded-Proto`, как в `proxy/nginx.conf`.

Источники: [настройка](https://homebox.software/en/quick-start/configure/), [настройка прокси](https://homebox.software/en/quick-start/configure/proxy/).
