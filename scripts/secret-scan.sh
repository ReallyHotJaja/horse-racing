#!/usr/bin/env bash
# Поиск секретов в дереве репозитория. Не ослабляет прежнюю проверку пароля.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

fail() {
  echo "СЕКРЕТ НАЙДЕН! Пайплайн остановлен."
  exit 1
}

if grep -R -n "super_secret_password_123" --include='*.php' --exclude-dir=.git .; then
  fail
fi

if grep -R -n -E 'AKIA[0-9A-Z]{16}|BEGIN (OPENSSH|RSA|EC) PRIVATE KEY' \
  --exclude-dir=.git --exclude-dir=.local .; then
  fail
fi

if find ansible -name 'vault.yml' -print | grep -q .; then
  while IFS= read -r vault; do
    vault_header="$(printf '\044ANSIBLE_VAULT')"
    if ! head -n 1 "$vault" | grep -q -F "$vault_header"; then
      echo "Unencrypted vault file: $vault"
      fail
    fi
  done < <(find ansible -name 'vault.yml' -print)
fi

echo "Секретов не найдено."
