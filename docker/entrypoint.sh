#!/usr/bin/env bash
# Собирает .env внутри контейнера из переменных окружения.
# Секрет остаётся в окружении процесса и в файле www-data:640,
# а не в образе и не в файле с правами для всех на хосте.
set -euo pipefail

ini_escape() {
  local value="$1"
  value=${value//\\/\\\\}
  value=${value//\"/\\\"}
  printf '%s' "$value"
}

write_env() {
  local dest="${HORSE_ENV_DEST:-/var/www/html/.env}"
  local directory
  directory="$(dirname "$dest")"
  mkdir -p "$directory"
  umask 077
  {
    printf 'DB_HOST="%s"\n' "$(ini_escape "${DB_HOST:-}")"
    printf 'DB_PORT="%s"\n' "$(ini_escape "${DB_PORT:-3306}")"
    printf 'DB_NAME="%s"\n' "$(ini_escape "${DB_NAME:-}")"
    printf 'DB_USER="%s"\n' "$(ini_escape "${DB_USER:-}")"
    printf 'DB_PASSWORD="%s"\n' "$(ini_escape "${DB_PASSWORD:-}")"
  } >"$dest"
  if [[ "$(id -u)" -eq 0 ]] && id www-data >/dev/null 2>&1; then
    chown www-data:www-data "$dest"
  fi
  chmod 640 "$dest" 2>/dev/null || chmod 600 "$dest"
}

write_env

if [[ "${HORSE_ENTRYPOINT_WRITE_ONLY:-}" == "1" ]]; then
  exit 0
fi

exec docker-php-entrypoint "$@"
