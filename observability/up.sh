#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
env_file="$root/.local/observability.env"
mkdir -p "$root/.local"

if [[ ! -f "$env_file" ]]; then
  password="$(python3 -c 'import secrets; print(secrets.token_urlsafe(18))')"
  umask 077
  {
    printf 'GRAFANA_ADMIN_USER=admin\n'
    printf 'GRAFANA_ADMIN_PASSWORD=%s\n' "$password"
  } >"$env_file"
  chmod 600 "$env_file"
  echo "Пароль Grafana записан в $env_file"
fi

docker_cmd=(docker)
if ! docker info >/dev/null 2>&1; then
  docker_cmd=(sudo docker)
fi

"${docker_cmd[@]}" compose --env-file "$env_file" -f docker-compose.observability.yml up -d
echo "Prometheus: http://127.0.0.1:9090"
echo "Grafana:    http://127.0.0.1:3000"
