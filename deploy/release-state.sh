#!/usr/bin/env bash
# Снимок состояния релиза: health, version и ключевые метрики.
# Используется до и после выпуска (ЛР8, п.12).
set -euo pipefail

BASE_URL="${BASE_URL:-http://127.0.0.1:8080}"
OUT=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --base-url) BASE_URL="$2"; shift 2 ;;
    --out) OUT="$2"; shift 2 ;;
    *)
      if [[ -z "$OUT" ]]; then
        OUT="$1"
        shift
      else
        echo "Unknown arg: $1" >&2
        exit 1
      fi
      ;;
  esac
done

if [[ -z "$OUT" ]]; then
  OUT="state/release-$(date +%Y%m%dT%H%M%S).json"
fi

mkdir -p "$(dirname "$OUT")"

python3 - "$BASE_URL" "$OUT" <<'PY'
import json, sys, urllib.request
base, out = sys.argv[1], sys.argv[2]

def fetch(path):
    try:
        with urllib.request.urlopen(base + path, timeout=5) as response:
            body = response.read().decode("utf-8", "replace")
            return {"status": response.status, "body": body}
    except Exception as error:
        return {"status": 0, "error": str(error)}

health = fetch("/api/health.php")
version = fetch("/api/version.php")
metrics = fetch("/api/metrics.php")
interesting = []
for line in metrics.get("body", "").splitlines():
    if line.startswith("horse_racing_app_up") or line.startswith("horse_racing_results_total") or line.startswith("horse_racing_build_info") or line.startswith("horse_racing_http_errors_total"):
        interesting.append(line)

snapshot = {
    "captured_at": __import__("datetime").datetime.now().astimezone().isoformat(),
    "base_url": base,
    "health": health,
    "version": version,
    "metrics": interesting,
}
with open(out, "w", encoding="utf-8") as handle:
    json.dump(snapshot, handle, ensure_ascii=False, indent=2)
    handle.write("\n")
print(out)
PY
