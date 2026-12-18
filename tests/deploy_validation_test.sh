#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
chmod +x deploy/deploy.sh deploy/cd-gate.sh deploy/smoke-test.sh deploy/release-state.sh docker/entrypoint.sh

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

cat >"$tmp/full.env" <<'EOF'
DB_HOST=db
DB_PORT=3306
DB_NAME=horse_racing
DB_USER=horse_app
DB_PASSWORD=test-password
DB_ROOT_PASSWORD=test-root
EOF

cat >"$tmp/missing.env" <<'EOF'
DB_HOST=db
DB_PORT=3306
DB_NAME=horse_racing
DB_USER=horse_app
DB_ROOT_PASSWORD=test-root
EOF

cat >"$tmp/raw.env" <<'EOF'
DB_HOST=db
DB_PORT=3306
DB_NAME=horse_racing
DB_USER=horse_app
DB_PASSWORD=test-password
DB_ROOT_PASSWORD=test-root
LOG_RAW_BODY=true
EOF

expect_fail() {
  local needle="$1"
  shift
  local output code
  set +e
  output="$("$@" 2>&1)"
  code=$?
  set -e
  if [[ "$code" -eq 0 ]]; then
    echo "FAIL expected non-zero: $*"
    exit 1
  fi
  if ! printf '%s\n' "$output" | grep -q "$needle"; then
    echo "FAIL output did not contain: $needle"
    printf '%s\n' "$output"
    exit 1
  fi
  echo "OK  $needle"
}

expect_fail "missing or empty DB_PASSWORD" \
  deploy/deploy.sh --image example/app:abc --version abc --env-file "$tmp/missing.env"
expect_fail "tag latest is forbidden" \
  deploy/deploy.sh --image example/app:latest --version abc --env-file "$tmp/full.env"
expect_fail "LOG_RAW_BODY is forbidden" \
  deploy/deploy.sh --image example/app:abc --version abc --env-file "$tmp/raw.env"
expect_fail "invalid version tag" \
  deploy/deploy.sh --image example/app:.hidden --version .hidden --env-file "$tmp/full.env"

gate() {
  env -u GITHUB_OUTPUT bash deploy/cd-gate.sh
}

output="$(EVENT_NAME=workflow_dispatch REF=refs/heads/main CONFIRM=deploy IMAGE_TAG_INPUT=abc123 GITHUB_SHA=deadbeef gate)"
printf '%s\n' "$output" | grep -q '^ok=true$'
printf '%s\n' "$output" | grep -q '^tag=abc123$'
echo "OK  manual tag gate"

output="$(EVENT_NAME=workflow_run CI_CONCLUSION=success CI_BRANCH=main CI_SHA=abc123def gate)"
printf '%s\n' "$output" | grep -q '^ok=true$'
printf '%s\n' "$output" | grep -q '^tag=abc123def$'
echo "OK  successful CI gate"

output="$(EVENT_NAME=workflow_run CI_CONCLUSION=failure CI_BRANCH=main CI_SHA=abc123def gate)"
printf '%s\n' "$output" | grep -q '^ok=false$'
echo "OK  failed CI does not deploy"

expect_fail "Invalid image tag" \
  env EVENT_NAME=workflow_dispatch REF=refs/heads/main CONFIRM=deploy IMAGE_TAG_INPUT=latest \
  bash deploy/cd-gate.sh
expect_fail "Type deploy to confirm" \
  env EVENT_NAME=workflow_dispatch REF=refs/heads/main CONFIRM=no IMAGE_TAG_INPUT=abc \
  bash deploy/cd-gate.sh
expect_fail "only from main" \
  env EVENT_NAME=workflow_dispatch REF=refs/heads/feature CONFIRM=deploy IMAGE_TAG_INPUT=abc \
  bash deploy/cd-gate.sh

dest="$tmp/app.env"
HORSE_ENTRYPOINT_WRITE_ONLY=1 HORSE_ENV_DEST="$dest" \
  DB_HOST=db DB_PORT=3306 DB_NAME=horse_racing DB_USER=horse_app \
  DB_PASSWORD='p@ss"w\ord#1' \
  bash docker/entrypoint.sh
php tests/check_env_roundtrip.php "$dest" 'p@ss"w\ord#1'
mode="$(stat -c '%a' "$dest")"
if [[ "$mode" != "640" && "$mode" != "600" ]]; then
  echo "FAIL env file mode is $mode"
  exit 1
fi
echo "OK  entrypoint writes a quoted env file"

echo "ALL DEPLOY TESTS PASSED"
