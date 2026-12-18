#!/usr/bin/env bash
# Сборка локального окружения и проверка API, журналов и метрик.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

docker_cmd=(docker)
if ! docker info >/dev/null 2>&1; then
  docker_cmd=(sudo docker)
fi

env_file="$root/.local/e2e.env"
mkdir -p "$root/.local"
cat >"$env_file" <<'EOF'
DB_HOST=db
DB_PORT=3306
DB_NAME=horse_racing
DB_USER=horse_app
DB_PASSWORD=e2e-app-password
DB_ROOT_PASSWORD=e2e-root-password
APP_VERSION=local
APP_PORT=8080
GIT_SHA=local
EOF
chmod 600 "$env_file"

"${docker_cmd[@]}" compose --env-file "$env_file" -f docker-compose.yml up -d --build

cleanup() {
  "${docker_cmd[@]}" compose --env-file "$env_file" -f docker-compose.yml down -v
}
trap cleanup EXIT

chmod +x deploy/smoke-test.sh deploy/release-state.sh
if [[ "${docker_cmd[0]}" == "sudo" ]]; then
  export USE_SUDO_DOCKER=1
fi
RETRIES=40 SLEEP_SEC=5 BASE_URL=http://127.0.0.1:8080 \
  deploy/smoke-test.sh \
    --base-url http://127.0.0.1:8080 \
    --expected-version local \
    --expected-image horse-racing:local \
    --container horse-racing-local \
    --db-container horse-racing-local-db

if "${docker_cmd[@]}" logs horse-racing-local 2>&1 | grep -q 'Smoke-'; then
  echo "FAIL registration password leaked into logs"
  exit 1
fi
echo "OK  smoke password is not in logs"

python3 - <<'PY'
import json, urllib.error, urllib.request
base = "http://127.0.0.1:8080"

def request(method, path, payload=None):
    data = None if payload is None else json.dumps(payload).encode()
    req = urllib.request.Request(base + path, data=data, method=method)
    if payload is not None:
        req.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(req, timeout=10) as response:
        return response.status, json.loads(response.read().decode())

_, owner = request("POST", "/api/owners.php", {"name": "E2E Owner", "contact": "owner@example.test"})
_, jockey = request("POST", "/api/jockeys.php", {"name": "E2E Jockey", "experience_years": 3})
_, horse = request("POST", "/api/horses.php", {"name": "E2E Horse", "breed": "арабская", "birth_year": 2018, "owner_id": owner["id"]})
_, race = request("POST", "/api/races.php", {"name": "Московский приз", "race_date": "2026-06-01", "location": "Москва", "status": "Завершена"})
status, result = request("POST", "/api/results.php", {
    "race_id": race["id"],
    "horse_id": horse["id"],
    "jockey_id": jockey["id"],
    "place": 1,
    "finish_time": "65.20",
})
assert status == 201, result
try:
    request("POST", "/api/results.php", {
        "race_id": race["id"],
        "horse_id": horse["id"],
        "jockey_id": jockey["id"],
        "place": 1,
        "finish_time": "70.00",
    })
    raise SystemExit("duplicate result was accepted")
except urllib.error.HTTPError as error:
    if error.code != 409:
        raise

_, stats = request("GET", "/api/stats.php")
assert stats["data"]["results"] >= 1
version = json.loads(urllib.request.urlopen(base + "/api/version.php", timeout=10).read().decode())
assert version["variant"] == 26
assert version["version"] == "local"
metrics = urllib.request.urlopen(base + "/api/metrics.php", timeout=10).read().decode()
assert "horse_racing_results_total " in metrics
assert 'variant="26"' in metrics
assert "horse_racing_app_up 1" in metrics
print("OK  domain flow, stats and metrics")
PY

if "${docker_cmd[@]}" logs horse-racing-local 2>&1 | grep -q 'e2e-app-password'; then
  echo "FAIL database password leaked into logs"
  exit 1
fi

mkdir -p state
BASE_URL=http://127.0.0.1:8080 deploy/release-state.sh --out state/e2e-release.json
python3 -c 'import json,sys; data=json.load(open(sys.argv[1])); assert "health" in data' state/e2e-release.json
echo "E2E PASSED"
