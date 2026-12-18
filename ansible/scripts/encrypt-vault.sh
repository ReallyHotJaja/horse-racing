#!/usr/bin/env bash
# Шифрует vault.yml.example в vault.yml. Пароль берётся из ANSIBLE_VAULT_PASSWORD
# или из файла, переданного первым аргументом. Пароль в репозиторий не записывается.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PASSWORD_FILE="${1:-}"

if [[ -z "$PASSWORD_FILE" ]]; then
  if [[ -z "${ANSIBLE_VAULT_PASSWORD:-}" ]]; then
    echo "Pass a password file or set ANSIBLE_VAULT_PASSWORD." >&2
    exit 1
  fi
  PASSWORD_FILE="$(mktemp)"
  chmod 600 "$PASSWORD_FILE"
  printf '%s\n' "$ANSIBLE_VAULT_PASSWORD" >"$PASSWORD_FILE"
  trap 'rm -f "$PASSWORD_FILE"' EXIT
fi

for env_name in staging production; do
  src="$ROOT/inventories/${env_name}/group_vars/vault.yml.example"
  dest="$ROOT/inventories/${env_name}/group_vars/vault.yml"
  cp "$src" "$dest"
  ansible-vault encrypt "$dest" --vault-password-file "$PASSWORD_FILE"
  echo "Encrypted $dest"
done
