.PHONY: setup lint test quality ansible-check ansible-idempotence verify up down obs-up obs-down container-check e2e release-state

DOCKER ?= docker

setup:
	test -f .env || cp .env.example .env
	@echo "Отредактируйте .env и выполните make up"

lint:
	find api config lib public tests -name '*.php' -print0 | xargs -0 -n1 php -l
	php -l index.php

test: lint
	php tests/run.php
	bash tests/deploy_validation_test.sh
	bash tests/observability_static_test.sh

quality: test
	bash scripts/secret-scan.sh
	shellcheck deploy/*.sh scripts/*.sh tests/*.sh docker/entrypoint.sh ansible/scripts/*.sh

ansible-check:
	cd ansible && ansible-playbook --syntax-check -i inventories/local/hosts.yml playbooks/site.yml
	cd ansible && ansible-playbook --syntax-check -i inventories/staging/hosts.yml playbooks/site.yml
	cd ansible && ansible-playbook --syntax-check -i inventories/production/hosts.yml playbooks/site.yml
	cd ansible && ansible-playbook --syntax-check -i inventories/local/hosts.yml playbooks/verify.yml
	bash tests/ansible_vault_test.sh
	yamllint -c .yamllint.yml ansible observability .github/workflows docker-compose.yml docker-compose.staging.yml docker-compose.observability.yml

ansible-idempotence:
	bash ansible/scripts/idempotence.sh

verify: quality ansible-check

up:
	$(DOCKER) compose --env-file .env -f docker-compose.yml up -d --build

down:
	$(DOCKER) compose --env-file .env -f docker-compose.yml down

obs-up:
	bash observability/up.sh

obs-down:
	$(DOCKER) compose -f docker-compose.observability.yml down

container-check:
	bash tests/observability_static_test.sh
	envfile=$$(mktemp); \
	printf '%s\n' 'GRAFANA_ADMIN_PASSWORD=local-check' > "$$envfile"; \
	$(DOCKER) compose --env-file "$$envfile" -f docker-compose.observability.yml config >/dev/null; \
	rm -f "$$envfile"
	envfile=$$(mktemp); \
	printf '%s\n' 'DB_NAME=horse_racing' 'DB_USER=horse_app' 'DB_PASSWORD=local-check' 'DB_ROOT_PASSWORD=local-check' 'APP_PORT=8080' > "$$envfile"; \
	$(DOCKER) compose --env-file "$$envfile" -f docker-compose.yml config >/dev/null; \
	rm -f "$$envfile"
	envfile=$$(mktemp); \
	printf '%s\n' 'APP_IMAGE=example/app:abc' 'APP_VERSION=abc' 'DB_HOST=db' 'DB_PORT=3306' 'DB_NAME=horse_racing' 'DB_USER=horse_app' 'DB_PASSWORD=local-check' 'DB_ROOT_PASSWORD=local-check' 'APP_PORT=8080' > "$$envfile"; \
	$(DOCKER) compose --env-file "$$envfile" -f docker-compose.staging.yml config >/dev/null; \
	rm -f "$$envfile"

e2e:
	bash tests/e2e.sh

release-state:
	bash deploy/release-state.sh --base-url "$${BASE_URL:-http://127.0.0.1:8080}" --out "$${OUT:-state/release-state.json}"
