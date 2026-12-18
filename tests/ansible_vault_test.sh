#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

pass="$tmp/pass"
printf '%s\n' 'vault-test-password' >"$pass"
chmod 600 "$pass"
cp "$root/ansible/inventories/staging/group_vars/vault.yml.example" "$tmp/vault.yml"
ansible-vault encrypt "$tmp/vault.yml" --vault-password-file "$pass" >/dev/null
vault_header="$(printf '\044ANSIBLE_VAULT')"
head -n 1 "$tmp/vault.yml" | grep -q -F "$vault_header"
if grep -q 'CHANGE_ME_DB_PASSWORD' "$tmp/vault.yml"; then
  echo "FAIL encrypted vault still contains the placeholder in clear text"
  exit 1
fi
ansible-vault view "$tmp/vault.yml" --vault-password-file "$pass" | grep -q 'CHANGE_ME_DB_PASSWORD'
echo "OK  ansible-vault encrypts secrets"

if find "$root/ansible" -name 'vault.yml' -print | grep -q .; then
  echo "FAIL unencrypted or encrypted vault.yml must not be committed; commit only vault.yml.example"
  find "$root/ansible" -name 'vault.yml' -print
  exit 1
fi
echo "OK  vault file is not committed"
