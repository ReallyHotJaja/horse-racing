#!/usr/bin/env bash
# Post-deploy checks: containers, health, version, image, and a real register/login/session flow.
set -euo pipefail

BASE_URL="${BASE_URL:-http://127.0.0.1:8080}"
EXPECTED_VERSION=""
EXPECTED_IMAGE=""
CONTAINER_NAME="${CONTAINER_NAME:-horse-racing-staging}"
DB_CONTAINER_NAME="${DB_CONTAINER_NAME:-horse-racing-staging-db}"
RETRIES="${RETRIES:-18}"
SLEEP_SEC="${SLEEP_SEC:-5}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --base-url) BASE_URL="$2"; shift 2 ;;
    --expected-version) EXPECTED_VERSION="$2"; shift 2 ;;
    --expected-image) EXPECTED_IMAGE="$2"; shift 2 ;;
    --container) CONTAINER_NAME="$2"; shift 2 ;;
    --db-container) DB_CONTAINER_NAME="$2"; shift 2 ;;
    *) echo "Unknown arg: $1"; exit 1 ;;
  esac
done

fail() { echo "SMOKE FAIL: $*"; exit 1; }
ok() { echo "SMOKE OK: $*"; }

command -v curl >/dev/null 2>&1 || fail "curl is required"
command -v python3 >/dev/null 2>&1 || fail "python3 is required"
if [[ "${USE_SUDO_DOCKER:-}" == "1" ]]; then
  DOCKER=(sudo docker)
else
  DOCKER=(docker)
fi

echo "==> 1. Containers running"
"${DOCKER[@]}" inspect -f '{{.State.Running}}' "$CONTAINER_NAME" 2>/dev/null | grep -q true \
  || fail "container $CONTAINER_NAME is not running"
"${DOCKER[@]}" inspect -f '{{.State.Running}}' "$DB_CONTAINER_NAME" 2>/dev/null | grep -q true \
  || fail "container $DB_CONTAINER_NAME is not running"
ok "app and database containers are running"

if [[ -n "$EXPECTED_IMAGE" ]]; then
  running_image="$("${DOCKER[@]}" inspect -f '{{.Config.Image}}' "$CONTAINER_NAME")"
  [[ "$running_image" == "$EXPECTED_IMAGE" ]] \
    || fail "running image $running_image != expected $EXPECTED_IMAGE"
  ok "running image matches the requested tag"
fi

echo "==> 2. Docker healthcheck"
health="$("${DOCKER[@]}" inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$CONTAINER_NAME" 2>/dev/null || echo none)"
[[ "$health" != "none" ]] || fail "Docker healthcheck is not configured"
for _ in $(seq 1 "$RETRIES"); do
  health="$("${DOCKER[@]}" inspect -f '{{.State.Health.Status}}' "$CONTAINER_NAME" 2>/dev/null || echo missing)"
  [[ "$health" == "healthy" ]] && break
  [[ "$health" == "unhealthy" || "$health" == "missing" ]] && break
  sleep "$SLEEP_SEC"
done
[[ "$health" == "healthy" ]] || fail "container health=$health (expected healthy)"
ok "container healthy"

echo "==> 3. Health endpoint and database"
health_body=""
health_code="000"
for _ in $(seq 1 "$RETRIES"); do
  health_body="$(curl -sS "$BASE_URL/api/health.php" 2>/dev/null || true)"
  health_code="$(curl -s -o /dev/null -w '%{http_code}' "$BASE_URL/api/health.php" 2>/dev/null || echo 000)"
  [[ "$health_code" == "200" ]] && break
  sleep "$SLEEP_SEC"
done
[[ "$health_code" == "200" ]] || fail "health endpoint HTTP $health_code"
printf '%s' "$health_body" | python3 -c 'import json,sys; data=json.load(sys.stdin); assert data.get("database")=="connected"' \
  || fail "database is not connected: $health_body"
ok "health endpoint HTTP 200; database connected"

echo "==> 4. Version endpoint"
version_body="$(curl -fsS "$BASE_URL/api/version.php" 2>/dev/null || fail "version endpoint unreachable")"
if [[ -n "$EXPECTED_VERSION" ]]; then
  printf '%s' "$version_body" | EXPECTED_VERSION="$EXPECTED_VERSION" python3 -c '
import json, os, sys
data = json.load(sys.stdin)
if data.get("version") != os.environ["EXPECTED_VERSION"]:
    sys.exit(1)
' || fail "expected version=$EXPECTED_VERSION in response: $version_body"
else
  printf '%s' "$version_body" | python3 -c 'import json,sys; data=json.load(sys.stdin); assert "version" in data' \
    || fail "version JSON missing version field"
fi
ok "version endpoint responds with expected version"
echo "$version_body"

echo "==> 5. Main page"
index_code="$(curl -s -o /dev/null -w '%{http_code}' "$BASE_URL/" 2>/dev/null || echo 000)"
[[ "$index_code" == "200" || "$index_code" == "301" || "$index_code" == "302" ]] \
  || fail "index HTTP $index_code"
ok "index HTTP $index_code"

echo "==> 6. Real user registration, login and session scenario"
TOKEN="$(date +%s)-${RANDOM}"
USERNAME="cd-smoke-${TOKEN}"
EMAIL="${USERNAME}@example.test"
PASSWORD="Smoke-${TOKEN}-Pass"
COOKIE_JAR="$(mktemp)"
trap 'rm -f "$COOKIE_JAR"' EXIT

register_body="$(curl -sS -X POST "$BASE_URL/api/auth.php?action=register" \
  -H 'Content-Type: application/json' \
  --data "{\"username\":\"$USERNAME\",\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\"}" 2>/dev/null \
  || fail "registration request failed")"
printf '%s' "$register_body" | python3 -c 'import json,sys; data=json.load(sys.stdin); assert data.get("success") is True' \
  || fail "registration scenario failed: $register_body"
ok "test user registration"

login_body="$(curl -sS -X POST "$BASE_URL/api/auth.php?action=login" \
  -H 'Content-Type: application/json' \
  -c "$COOKIE_JAR" -b "$COOKIE_JAR" \
  --data "{\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\"}" 2>/dev/null \
  || fail "login request failed")"
printf '%s' "$login_body" | python3 -c 'import json,sys; data=json.load(sys.stdin); assert data.get("success") is True' \
  || fail "login scenario failed: $login_body"
ok "test user login"

me_body="$(curl -sS "$BASE_URL/api/auth.php?action=me" -b "$COOKIE_JAR" 2>/dev/null \
  || fail "authenticated session request failed")"
printf '%s' "$me_body" | python3 -c 'import json,sys; data=json.load(sys.stdin); assert data.get("success") is True' \
  || fail "authenticated session is not working: $me_body"
ok "authenticated session (/me)"

echo "==> All smoke checks passed — release accepted"
