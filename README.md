# Horse Racing

Веб-приложение для учета информации о скачках.

## Назначение

Система предназначена для хранения и обработки информации о:

- скачках;
- лошадях;
- владельцах;
- жокеях;
- результатах скачек.

Приложение предоставляет веб-интерфейс и HTTP API для работы с данными.

## Пользователи

### Администратор

Администратор может:

- авторизоваться в системе;
- просматривать данные;
- добавлять записи;
- работать с лошадьми;
- работать с владельцами;
- работать с жокеями;
- создавать скачки;
- добавлять результаты скачек.

## Технологии

- PHP 8.2
- MySQL
- HTML5
- CSS3
- JavaScript
- Apache
- XAMPP
- Git
- GitHub
- Docker Compose
- Ansible
- Prometheus и Grafana

## Структура проекта

```text
horse-racing/
├── api/
│   ├── auth.php
│   ├── health.php
│   ├── horses.php
│   ├── jockeys.php
│   ├── owners.php
│   ├── races.php
│   └── results.php
├── config/
│   └── database.php
├── database/
│   └── schema.sql
├── public/
│   ├── css/
│   │   └── style.css
│   ├── index.php
│   ├── login.html
│   ├── register.html
│   ├── horses.html
│   ├── jockeys.html
│   ├── owners.html
│   ├── races.html
│   ├── results.html
│   └── test-api.html
├── lib/
├── deploy/
├── ansible/
├── observability/
├── docs/
├── .env.example
├── .gitignore
├── Makefile
├── index.php
└── README.md

## Вариант

Предметная область — «Скачки» (проект 12 из методички). Отдельных нумерованных вариантов реализации внутри лабораторных 7 и 8 в методичке нет. Номер варианта студента **26** записан в `config/app.php`, отдаётся `GET /api/version.php` и попадает в метрику `horse_racing_build_info{variant="26"}`.

## Проверки

```text
make test                 # модульные проверки и проверки скриптов поставки
make quality              # тесты, поиск секретов и shellcheck
make ansible-check        # синтаксис Ansible, vault и yamllint
make ansible-idempotence  # повторный запуск и восстановление конфигурации
make verify               # quality + ansible-check
make up                   # локальные контейнеры приложения и базы
make e2e                  # сборка, smoke-тест, сценарий результата, журналы и метрики
make obs-up               # Prometheus, Grafana, node_exporter, cAdvisor, Alertmanager
```

Секреты, тесты, Makefile, pipeline, роли Ansible и конфигурация наблюдаемости перечислены в `CODEOWNERS`.

## Лабораторная 6. Поставка

Предэксплуатационное окружение описано в `docker-compose.staging.yml`. Образ забирается из registry (`docker pull`), на сервере не собирается (`pull_policy: never`, `compose up --no-build`). Настройки лежат в файле окружения вне образа; корневой пароль базы не попадает в процесс PHP.

- Автоматический выпуск: `.github/workflows/cd-deploy.yml` после успешного CI на `main`.
- Ручной выпуск конкретного тега: `workflow_dispatch`, подтверждение словом `deploy`. Тег `latest` запрещён.
- После запуска `deploy/smoke-test.sh` проверяет контейнеры приложения и базы, healthcheck, `/api/health.php`, `/api/version.php` и сценарий регистрации, входа и сессии.
- Если проверка не прошла, выпуск не считается успешным: `current.env` не обновляется, предыдущий образ поднимается обратно, workflow завершается с ошибкой.
- Ручной возврат: `.github/workflows/cd-rollback.yml`, подтверждение словом `rollback`.
- Одновременные выпуски сериализуются группой `staging-deploy` и файловой блокировкой.
- Учётная запись поставки — `deploy`. Её создаёт Ansible. Раннер staging должен работать от этого пользователя; жёсткая проверка включается `REQUIRE_DEPLOY_USER=1`.

Подробности сбоев: неверный тег, пустая переменная, неготовый healthcheck, живой процесс с сломанным сценарием входа, недоступный registry, возврат предыдущей версии. Все эти случаи останавливают приёмку релиза.

## Лабораторная 7. Конфигурация

Ansible приводит чистый Debian-подобный узел к одному состоянию: пользователи `deploy` и `horse`, SSH без входа root, пакеты, Docker, каталоги, права, firewall (SSH и порт приложения открыты, MySQL из сети закрыт), шаблоны конфигурации и systemd-unit. Окружения `local`, `staging` и `production` разделены. Секреты шифруются `ansible-vault` и в git не коммитятся: в репозитории только `vault.yml.example`.

```text
ansible-playbook -i ansible/inventories/local/hosts.yml ansible/playbooks/site.yml
ANSIBLE_VAULT_PASSWORD=... bash ansible/scripts/encrypt-vault.sh
```

Отдельный pipeline — `.github/workflows/infra.yml`. Требования к инфраструктурному коду и диагностика описаны в `docs/infra-requirements.md` и `docs/diagnostics.md`.

## Лабораторная 8. Наблюдаемость

Каждый запрос пишет одну JSON-строку: время, уровень, событие, адрес операции, результат и `request_id`. Пароли, токены и заголовок Authorization в журнал не попадают. `GET /api/metrics.php` отдаёт число запросов, ошибок, время ответа, доступность базы и предметную метрику `horse_racing_results_total`. `GET /api/stats.php` возвращает количества сущностей.

Панель Grafana «Скачки: доступность и нагрузка» показывает доступность, нагрузку, ошибки, время ответа, CPU, память, диск и число результатов. Правила Prometheus поднимают оповещение, если приложение недоступно, база не отвечает, растёт доля ошибок, заканчивается диск или память.

Снимок состояния до и после выпуска: `make release-state`. Разбор инцидента с утечкой секрета в журнал и последовавшее изменение процесса — в `docs/incident.md`.
