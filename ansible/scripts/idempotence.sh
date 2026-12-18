#!/usr/bin/env bash
# Повторный запуск не должен менять уже приведённый узел.
# Затем вручную портим управляемый параметр и проверяем, что следующий запуск его восстанавливает.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONF="/var/tmp/horse-racing/horse-racing.conf"
RULES="/var/tmp/horse-racing/rules.v4"

run_playbook() {
  (
    cd "$ROOT"
    ANSIBLE_CONFIG="$ROOT/ansible.cfg" ANSIBLE_STDOUT_CALLBACK=default \
      ansible-playbook -i "$ROOT/inventories/local/hosts.yml" "$ROOT/playbooks/site.yml"
  )
}

echo "==> Initial apply"
run_playbook

test -f "$CONF"
test -f "$RULES"
grep -q 'student_variant=26' "$CONF"
grep -q 'log_level=info' "$CONF"
grep -q -- '--dport 3306 -j DROP' "$RULES"
if grep -E -- '--dport 3306' "$RULES" | grep -q ACCEPT; then
  echo "Firewall policy must not accept MySQL."
  exit 1
fi

echo "==> Manual drift"
sudo sed -i 's/log_level=info/log_level=debug/' "$CONF"
grep -q 'log_level=debug' "$CONF"

echo "==> Restore"
run_playbook
grep -q 'log_level=info' "$CONF"

echo "==> Second apply must be idempotent"
output="$(run_playbook)"
printf '%s\n' "$output"
recap="$(printf '%s\n' "$output" | sed -n '/PLAY RECAP/,$p')"
if printf '%s\n' "$recap" | grep -E 'changed=[1-9]'; then
  echo "Idempotence failed: a second apply changed the host."
  exit 1
fi
if printf '%s\n' "$recap" | grep -E 'failed=[1-9]'; then
  echo "Playbook failed."
  exit 1
fi
echo "Idempotence OK"
