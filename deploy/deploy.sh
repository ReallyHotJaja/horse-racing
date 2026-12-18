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

if [[ "$APP_VERSION" == "latest" || "$APP_IMAGE" == *:latest ]]; then
  echo "ERROR: tag latest is forbidden. Deploy a commit SHA or an explicit version tag."
  exit 1
fi

if [[ ! "$APP_VERSION" =~ ^[A-Za-z0-9_.-]{1,128}$ || "$APP_VERSION" == .* || "$APP_VERSION" == -* ]]; then
  echo "ERROR: invalid version tag."
  exit 1
fi

for key in DB_HOST DB_PORT DB_NAME DB_USER DB_PASSWORD DB_ROOT_PASSWORD; do
  if ! grep -Eq "^[[:space:]]*${key}=.+" "$APP_ENV_FILE"; then
    echo "ERROR: missing or empty ${key} in ${APP_ENV_FILE}"
    exit 1
  fi
done

if grep -Eq '^[[:space:]]*LOG_RAW_BODY=(1|true|yes|TRUE|YES)[[:space:]]*$' "$APP_ENV_FILE"; then
  echo "ERROR: LOG_RAW_BODY is forbidden. Request bodies must not be written to logs."
  exit 1
fi

mkdir -p "$STATE_DIR"
chmod 700 "$STATE_DIR"
exec 9>"$LOCK_FILE"
if ! flock -n 9; then
  echo "ERROR: another deployment is in progress (lock: $LOCK_FILE)"
  exit 1
fi

# Хостовый файл читает только docker daemon (root) и владелец. В контейнер
# пароль попадает через environment, entrypoint пишет .env уже для www-data.
chmod 600 "$APP_ENV_FILE" || true
if [[ "${REQUIRE_DEPLOY_USER:-}" == "1" && "$(id -un)" != "deploy" ]]; then
  echo "ERROR: deployment must run as the deploy account, not $(id -un)."
  exit 1
fi
export APP_IMAGE APP_VERSION GIT_SHA APP_ENV_FILE APP_PORT
if [[ "${USE_SUDO_DOCKER:-}" == "1" ]]; then
  DOCKER=(sudo docker)
else
  DOCKER=(docker)
fi
compose() {
  "${DOCKER[@]}" compose --env-file "$APP_ENV_FILE" -f "$COMPOSE_FILE" "$@"
}

read_state() {
  local file="$1"
  local key="$2"
  local line
  line="$(grep -E "^${key}=" "$file" | head -n 1 || true)"
  printf '%s\n' "${line#*=}"
}

restore_previous() {
  if [[ ! -f "$PREV_FILE" ]]; then
    echo "No previous release to restore."
    return 1
  fi

  local prev_image prev_version prev_sha
  prev_image="$(read_state "$PREV_FILE" APP_IMAGE)"
  prev_version="$(read_state "$PREV_FILE" APP_VERSION)"
  prev_sha="$(read_state "$PREV_FILE" GIT_SHA || true)"

  if [[ -z "$prev_image" || "$prev_image" == "$APP_IMAGE" ]]; then
    echo "Previous release matches the failed candidate; containers were not switched back."
    return 1
  fi

  echo "==> Restoring previous image ${prev_image}"
  "${DOCKER[@]}" pull "$prev_image"
  APP_IMAGE="$prev_image"
  APP_VERSION="$prev_version"
  GIT_SHA="$prev_sha"
  export APP_IMAGE APP_VERSION GIT_SHA
  compose up -d --no-build --remove-orphans
  echo "Previous containers are running again. This release is still FAILED."
}

echo "==> Deploy version=$APP_VERSION image=$APP_IMAGE"
echo "==> Pull image from registry (no build on server)"
"${DOCKER[@]}" pull "$APP_IMAGE"

if [[ -f "$CURR_FILE" ]]; then
  cp "$CURR_FILE" "$PREV_FILE"
  chmod 600 "$PREV_FILE"
  echo "Previous known-good release saved."
fi

echo "==> Start database and application"
compose up -d --no-build --remove-orphans

echo "==> Smoke tests"
SMOKE="${ROOT_DIR}/deploy/smoke-test.sh"
chmod +x "$SMOKE"
if ! "$SMOKE" --base-url "$BASE_URL" --expected-version "$APP_VERSION" --expected-image "$APP_IMAGE"; then
  echo "ERROR: post-deploy checks FAILED — release is NOT successful."
  restore_previous || echo "Automatic restore was not possible. Run the rollback workflow if a previous release exists."
  exit 2
fi

TMP_FILE="${CURR_FILE}.tmp"
cat >"$TMP_FILE" <<EOT
APP_IMAGE=$APP_IMAGE
APP_VERSION=$APP_VERSION
GIT_SHA=$GIT_SHA
APP_ENV_FILE=$APP_ENV_FILE
APP_PORT=$APP_PORT
BASE_URL=$BASE_URL
EOT
chmod 600 "$TMP_FILE"
mv "$TMP_FILE" "$CURR_FILE"
echo "==> Deploy OK: version $APP_VERSION"
