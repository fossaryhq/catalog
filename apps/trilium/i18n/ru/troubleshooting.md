## Контейнер не становится healthy

Выполните `docker compose ps --all` и `docker compose logs --tail=200 trilium`. `invalid IP address` в логе означает, что в `TRILIUM_TRUSTED_PROXY` указан не список адресов; используйте `loopback` или `loopback,uniquelocal`, а не `false` или `true`. Эндпоинт здоровья — `/api/health-check`.

## Снова появляется экран настройки

Том с данными новый или пустой. Проверьте `TRILIUM_DATA_VOLUME` в `.env` и имя проекта Compose, затем восстановите копию вместо создания новой базы.

## Пароль не принимается после нескольких попыток

Число попыток входа ограничено. Подождите несколько минут и повторите.

## Настольное приложение не синхронизируется

Используйте одну или совместимую версию с обеих сторон, указывайте полный адрес с `https://` и проверьте, что прокси передаёт заголовки WebSocket.

## Крупные вложения не загружаются через прокси

Увеличьте или снимите ограничение размера загрузки в прокси, как это сделано в `proxy/nginx.conf` строкой `client_max_body_size 0`.

Источники: [установка в Docker](https://docs.triliumnotes.org/user-guide/setup/server/installation/docker), [README](https://github.com/TriliumNext/Trilium/blob/v0.108.1/README.md).
