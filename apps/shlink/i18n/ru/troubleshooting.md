## Контейнер не становится здоровым

Выполните `docker compose ps --all` и `docker compose logs --tail=200 shlink database`. Ошибка проверки пароля означает, что `SHLINK_DB_PASSWORD` изменили после создания базы; верните прежнее значение. Адрес проверки здоровья — `/rest/health`.

## API-ключ не принимается

`SHLINK_API_KEY` читается, только когда база пуста. Чтобы создать ещё один ключ, выполните `docker compose exec shlink shlink api-key:generate`.

## Веб-клиент не подключается к серверу

Введённый адрес использует ваш браузер, а не контейнер: указывайте `http://localhost:8080` или короткий домен, но не `http://shlink:8080`. Страница, открытая по HTTPS, не может обращаться к серверу по HTTP.

## В коротких ссылках не тот хост

Задайте `SHLINK_DEFAULT_DOMAIN` и `SHLINK_HTTPS` и пересоздайте контейнер. Короткие коды сохраняются, меняется только показываемый адрес.

## У переходов нет местоположения

Геолокация выключена, пока в `SHLINK_GEOLITE_LICENSE_KEY` нет лицензионного ключа MaxMind.

Источники: [Docker-образ](https://shlink.io/documentation/install-docker-image/), [README](https://github.com/shlinkio/shlink/blob/v5.2.1/README.md).
