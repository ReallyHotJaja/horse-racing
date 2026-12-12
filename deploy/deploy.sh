#!/usr/bin/env bash
# Deploy immutable image from registry to staging. Never builds on the server.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
COMPOSE_FILE="${ROOT_DIR}/docker-compose.staging.yml"
STATE_DIR="${DEPLOY_STATE_DIR:-${ROOT_DIR}/state}"
LOCK_FILE="${STATE_DIR}/deploy.lock"
PREV_FILE="${STATE_DIR}/previous.env"
CURR_FILE="${STATE_DIR}/current.env"

usage() {
  echo "Usage: $0 --image IMAGE --version VERSION [--git-sha SHA] [--env-file PATH] [--base-url URL] [--port PORT]"
  exit 1
}

APP_IMAGE=""
APP_VERSION=""
GIT_SHA=""
APP_ENV_FILE="${ROOT_DIR}/deploy/env/staging.env"
BASE_URL="${BASE_URL:-http://127.0.0.1:8080}"
APP_PORT="${APP_PORT:-8080}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --image) [[ $# -ge 2 ]] || usage; APP_IMAGE="$2"; shift 2 ;;
    --version) [[ $# -ge 2 ]] || usage; APP_VERSION="$2"; shift 2 ;;
    --git-sha) [[ $# -ge 2 ]] || usage; GIT_SHA="$2"; shift 2 ;;
    --env-file) [[ $# -ge 2 ]] || usage; APP_ENV_FILE="$2"; shift 2 ;;
    --base-url) [[ $# -ge 2 ]] || usage; BASE_URL="$2"; shift 2 ;;
    --port) [[ $# -ge 2 ]] || usage; APP_PORT="$2"; shift 2 ;;
    *) usage ;;
  esac
done

[[ -n "$APP_IMAGE" && -n "$APP_VERSION" ]] || usage
[[ -f "$APP_ENV_FILE" ]] || { echo "ERROR: env file not found: $APP_ENV_FILE"; exit 1; }
APP_ENV_FILE="$(realpath "$APP_ENV_FILE")"

# Validate required database settings before touching the running release.
for key in DB_HOST DB_PORT DB_NAME DB_USER DB_PASSWORD DB_ROOT_PASSWORD; do
  if ! grep -Eq "^[[:space:]]*${key}=.+" "$APP_ENV_FILE"; then
    echo "ERROR: missing or empty ${key} in ${APP_ENV_FILE}"
    exit 1
  fi
done

mkdir -p "$STATE_DIR"
# Serialize all deploy and rollback operations.
exec 9>"$LOCK_FILE"
if ! flock -n 9; then
  echo "ERROR: another deployment is in progress (lock: $LOCK_FILE)"
  exit 1
fi

# Keep the MySQL root password on the host; expose only application DB credentials to PHP.
APP_RUNTIME_ENV_FILE="${STATE_DIR}/app-runtime.env"
grep -E '^[[:space:]]*(DB_HOST|DB_PORT|DB_NAME|DB_USER|DB_PASSWORD)=' "$APP_ENV_FILE" > "$APP_RUNTIME_ENV_FILE"
chmod 600 "$APP_RUNTIME_ENV_FILE"
export APP_IMAGE APP_VERSION GIT_SHA APP_ENV_FILE APP_RUNTIME_ENV_FILE APP_PORT
compose() {
  docker compose --env-file "$APP_ENV_FILE" -f "$COMPOSE_FILE" "$@"
}

echo "==> Deploy version=$APP_VERSION image=$APP_IMAGE"
echo "==> Pull image from registry (no build on server)"
docker pull "$APP_IMAGE"

# Preserve the last known-good release. Do not mark the candidate current until smoke passes.
if [[ -f "$CURR_FILE" ]]; then
  cp "$CURR_FILE" "$PREV_FILE"
  echo "Previous known-good release saved."
fi

echo "==> Start database and application"
compose up -d --remove-orphans

echo "==> Smoke tests"
SMOKE="${ROOT_DIR}/deploy/smoke-test.sh"
chmod +x "$SMOKE"
if ! "$SMOKE" --base-url "$BASE_URL" --expected-version "$APP_VERSION"; then
  echo "ERROR: post-deploy checks FAILED — release is NOT successful."
  echo "The previous known-good version is preserved for manual rollback."
  exit 2
fi

# Commit release state only after every post-deploy check has passed.
TMP_FILE="${CURR_FILE}.tmp"
cat > "$TMP_FILE" <<EOT
APP_IMAGE=$APP_IMAGE
APP_VERSION=$APP_VERSION
GIT_SHA=$GIT_SHA
APP_ENV_FILE=$APP_ENV_FILE
APP_PORT=$APP_PORT
BASE_URL=$BASE_URL
EOT
mv "$TMP_FILE" "$CURR_FILE"
echo "==> Deploy OK: version $APP_VERSION"
