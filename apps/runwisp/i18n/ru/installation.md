### 1. Проверьте сервер

Нужен Ubuntu 22.04+ или Debian 12+ с Docker Engine и Docker Compose v2.24+.
Выделите 1 ядро, 128 МБ RAM и 1 ГБ диска для самого RunWisp и добавьте столько,
сколько нужно вашим задачам: они работают в том же контейнере. RunWisp хранит
данные в SQLite и не требует отдельной БД.

```bash
docker --version
docker compose version
```

### 2. Подготовьте файлы и переменные

Положите `compose.yaml`, `.env.example`, `config/`, `backup.sh`, `restore.sh` и
`proxy/` в отдельный каталог:

```bash
mkdir -p ~/services/runwisp
cd ~/services/runwisp
cp .env.example .env
chmod 600 .env
openssl rand -hex 24
```

Запишите полученную строку в `RUNWISP_PASSWORD`. Переменные:

- `RUNWISP_VERSION`: закреплённая версия образа;
- `RUNWISP_PORT`: локальный порт веб-интерфейса и API;
- `RUNWISP_PASSWORD`: пароль для них обоих;
- `TZ`: часовой пояс расписаний, например `Europe/Berlin`. Со значением по
  умолчанию `0 3 * * *` означает 03:00 UTC;
- `RUNWISP_CONFIG_DIR`: каталог с `runwisp.toml`;
- `RUNWISP_DATA_VOLUME`: volume с базой и выводом запусков;
- `RUNWISP_TRUSTED_PROXIES`: сети, чьим заголовкам о клиенте доверяет RunWisp.
  Оставьте значение по умолчанию, если Docker на вашем сервере не использует
  другие адреса.

### 3. Запустите контейнер на VPS

<!-- coverage:deployment-vps -->

```bash
docker compose pull
docker compose up -d --wait
docker compose exec runwisp runwisp list
docker compose exec runwisp runwisp run disk-space
```

`list` покажет задачу `disk-space`, которая входит в рецепт. `run` запустит её и
выведет результат. Она завершается ошибкой, если диск заполнен больше чем на 90%,
поэтому ошибка здесь может быть настоящей.

### 4. Откройте веб-интерфейс и добавьте задачи

До настройки reverse proxy используйте SSH-туннель:

```bash
ssh -L 9477:127.0.0.1:9477 user@server.example
```

Откройте `http://localhost:9477` и войдите с паролем из `RUNWISP_PASSWORD`.
Запуск из предыдущего шага уже есть в истории.

Добавьте задачу или сервис в `config/runwisp.toml`:

```toml
[tasks.clean-tmp]
cron = "0 3 * * *"
run = "find /tmp -type f -mtime +7 -print -delete"

[services.worker]
run = "/etc/runwisp/worker.sh"  # ваш скрипт из config/
```

Задача запускается по расписанию или вручную, а сервис RunWisp держит постоянно
работающим. Примените изменение без перезапуска контейнера:

```bash
docker compose exec runwisp runwisp reload
```

Файл с ошибкой будет отклонён с указанием причины, а действующая конфигурация не
изменится.

### 5. Дайте задачам нужные программы и файлы

Задача, которая вызывает отсутствующую программу, завершается с сообщением
`not found` и кодом 127. Чтобы добавить программы, создайте `Dockerfile` рядом с
`compose.yaml`:

```dockerfile
ARG RUNWISP_VERSION
FROM runwisp/runwisp:${RUNWISP_VERSION}
RUN apk add --no-cache curl restic
```

Затем создайте `compose.override.yaml`, который Docker Compose читает
автоматически. Там же подключите каталоги, с которыми работают задачи:

```yaml
services:
  runwisp:
    image: runwisp-with-tools:${RUNWISP_VERSION}
    build:
      context: .
      args:
        RUNWISP_VERSION: ${RUNWISP_VERSION}
    volumes:
      - /srv/documents:/srv/documents:ro
```

```bash
docker compose build --pull
docker compose up -d --wait
```

Подключайте только то, что нужно задаче, и только для чтения, если этого
достаточно.

### Локальная сеть

<!-- coverage:deployment-lan -->

Сохраните localhost-bind и используйте SSH-туннель. Если веб-интерфейс нужен в
доверенной LAN, замените `127.0.0.1` в `compose.yaml` на LAN-адрес сервера,
например `192.168.1.10`, и закройте порт 9477 на внешнем интерфейсе. Это
соединение идёт по обычному HTTP: сам пароль не передаётся, но cookie сессии и
вывод запусков можно перехватить.

### Домен и HTTPS

<!-- coverage:deployment-domain-https -->

Примеры в `proxy/` направляют `runwisp.example.com` на локальный порт. Замените
домен своим. Caddy получит сертификат автоматически, Nginx ожидает файлы Certbot,
а Traefik использует resolver `letsencrypt`. Если Traefik запущен в контейнере,
замените `127.0.0.1` на адрес host gateway, доступный из него.

Выделите для RunWisp отдельный домен или поддомен. По пути вида
`example.com/runwisp/` он не работает.

RunWisp помечает cookie сессии как `Secure` и считает попытки входа отдельно для
каждого посетителя, только если доверяет proxy. Proxy на хосте виден контейнеру
как шлюз сети Docker, и значение `RUNWISP_TRUSTED_PROXIES` по умолчанию его
охватывает. Если появится уведомление, что заголовки proxy приходят с
недоверенного адреса, узнайте сеть и запишите её в `.env`:

```bash
docker network inspect runwisp_default --format '{{(index .IPAM.Config 0).Subnet}}'
```

### Резервная копия

<!-- coverage:backup -->

```bash
chmod +x backup.sh restore.sh
./backup.sh
```

В volume `runwisp-data` лежат база SQLite и вывод всех запусков. Скрипт
останавливает RunWisp, чтобы файлы базы были согласованы, архивирует volume
вместе с `config/` и снова запускает RunWisp, если он работал. Задачи, которые
выполняются в этот момент, будут остановлены, и это отразится в их истории,
поэтому выберите спокойное время.

Храните зашифрованную копию вне сервера вместе с `.env`: в архив он не входит.
Данные, с которыми работают ваши задачи, в эту копию тоже не попадают.

### Восстановление

<!-- coverage:restore -->

Восстановление заменяет базу, вывод запусков и `config/`:

```bash
./restore.sh ./backups/runwisp-YYYYMMDDTHHMMSS.NNNNNNNNNZ.tar.gz
docker compose exec runwisp runwisp list
```

Скрипт отклоняет всё, что не является копией RunWisp, запоминает, работает ли
RunWisp, и печатает путь страховочной копии текущего состояния. Архив
распаковывается во временное место, и обязательные файлы проверяются до замены.
Если распаковка или замена не удалась, скрипт возвращает прежние файлы и
оставляет службу в том состоянии, в котором она была до восстановления:
запущенный экземпляр снова запускается, остановленный остаётся остановленным.
На новом сервере до запуска подготовьте файлы рецепта и `.env`, затем запустите
службу командой `docker compose up -d --wait`; та же команда нужна после
восстановления остановленного экземпляра. После восстановления войдите и
проверьте, что задачи и их история на месте.

### Обновление

<!-- coverage:update -->

Сделайте backup, прочитайте
[список изменений](https://github.com/runwisp/runwisp/blob/main/CHANGELOG.md),
замените `RUNWISP_VERSION` в `.env` и пересоздайте контейнер:

```bash
./backup.sh
docker compose pull
docker compose up -d --wait
docker compose logs --tail=100 runwisp
```

Если вы добавляли программы на шаге 5, вместо `docker compose pull` выполните
`docker compose build --pull`. RunWisp обновляет схему базы при старте. Запустите
одну задачу вручную и проверьте, что прежняя история открывается.

### Откат

<!-- coverage:rollback -->

Верните прежнюю `RUNWISP_VERSION` в `.env` и выполните `docker compose up -d`.
Если новая версия изменила базу, старая откажется её открывать, и в логе будет
`database schema version … is newer than this binary supports`. Тогда оставьте
прежнюю версию выбранной и восстановите архив, сделанный до обновления:

```bash
./restore.sh ./backups/runwisp-YYYYMMDDTHHMMSS.NNNNNNNNNZ.tar.gz
docker compose up -d --wait
```

Запуски, записанные после этой копии, будут потеряны.

### Полное удаление

<!-- coverage:removal -->

`docker compose down` останавливает RunWisp и сохраняет данные. Чтобы удалить всё,
включая резервные копии в каталоге рецепта:

```bash
docker compose down
docker volume rm runwisp-data
rm -rf ~/services/runwisp
```

Источники: [Docker-образ](https://docs.runwisp.com/getting-started/docker/),
[справочник конфигурации](https://docs.runwisp.com/configuration/overview/),
[аутентификация и reverse proxy](https://docs.runwisp.com/operations/auth/) и
[что включать в backup](https://docs.runwisp.com/operations/autostart/#back-up-and-move).
