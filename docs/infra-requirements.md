# Требования к инфраструктурному коду

Инфраструктура описывается Ansible и приводится к одному и тому же состоянию повторным запуском.

## Что обязательно

- Общие параметры лежат в `ansible/vars/common.yml`. Параметры окружения — в `ansible/vars/local.yml`, `staging.yml` и `production.yml`. Параметры узла — в inventory и `host_vars`. Секреты — только в `vault.yml`, зашифрованном Ansible Vault.
- В git хранится `vault.yml.example` с заглушками `CHANGE_ME_*`. Команда `ansible/scripts/encrypt-vault.sh` создаёт `vault.yml`. Пароль vault передаётся через `ANSIBLE_VAULT_PASSWORD` или файл и в репозиторий не записывается.
- Повторный запуск playbook не должен менять уже правильный узел. Проверка: `make ansible-idempotence`.
- Управляемый файл `/etc/horse-racing/horse-racing.conf` (локально `/var/tmp/horse-racing/horse-racing.conf`) восстанавливается следующим запуском, если его изменили вручную.
- Учётная запись поставки — `deploy`, без пароля, с ключом SSH. Служба приложения — системный пользователь `horse` без входа. Приложение в контейнере слушает порт от root только чтобы занять порт 80, рабочие процессы Apache идут от `www-data`.
- Наружу открываются SSH и порт приложения. Порт MySQL 3306 из сети закрыт. Prometheus и Grafana в шаблоне firewall принимаются только с localhost. Политика `INPUT DROP` лежит в шаблоне `rules.v4.j2`; автоматически она применяется лишь при `enforce_drop_policy: true`, чтобы не отрезать SSH до проверки правил.
- Роли используют модули Ansible. Единственная команда `iptables-restore` стоит в обработчике и не запускается, пока явно не включён `enforce_drop_policy`.
- После настройки staging playbook запрашивает `/api/health.php` и принимает ответ только при `"database": "connected"`.
- Критические роли, шаблоны, workflow и каталог `ansible/` указаны в `CODEOWNERS`. Изменение требует ревью владельца.

## Окружения

| | local | staging | production |
| --- | --- | --- | --- |
| Назначение | проверка playbook на машине разработчика | предэксплуатация CD | отдельный контур |
| Docker и systemd | не ставятся | ставятся | ставятся |
| Firewall применяется | нет, только шаблон | да | да |
| Секреты | не нужны | vault | vault |
| Порт приложения | 8080 | 8080 | 80 |

Адреса `203.0.113.10` и `203.0.113.20` — документационные. Перед реальным запуском их заменяют через `-e ansible_host=...`.

## Запуск

```text
cd ansible
ansible-playbook -i inventories/local/hosts.yml playbooks/site.yml
```

Staging из pipeline включается вручную: workflow Infrastructure, вход `apply`, секреты окружения `STAGING_SSH_KEY`, `ANSIBLE_VAULT_PASSWORD` и при необходимости `STAGING_HOST`.
