#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

python3 - <<'PY'
import json
from pathlib import Path
dashboard = json.loads(Path("observability/grafana/dashboards/horse-racing.json").read_text())
titles = [panel["title"] for panel in dashboard["panels"]]
required = [
    "Доступность приложения",
    "Нагрузка, запросов/с",
    "Ошибки, ответов/с",
    "Время ответа",
    "CPU узла",
    "Память узла",
    "Занятость диска",
    "Результаты скачек",
]
missing = [title for title in required if title not in titles]
if missing:
    raise SystemExit("missing panels: " + ", ".join(missing))
if dashboard["uid"] != "horse-racing-overview":
    raise SystemExit("unexpected dashboard uid")
print("OK  grafana dashboard")
PY

alerts="$(cat observability/prometheus/alerts.yml)"
for name in HorseRacingTargetDown HorseRacingUnavailable HorseRacingHighErrorRate DiskSpaceLow MemoryPressure; do
  grep -q "$name" <<<"$alerts"
  echo "OK  alert $name"
done

grep -q 'metrics_path: /api/metrics.php' observability/prometheus/prometheus.yml
grep -q 'node-exporter:9100' observability/prometheus/prometheus.yml
grep -q 'student_variant: 26' ansible/vars/common.yml
grep -q 'hr_metrics_render' api/metrics.php
grep -q 'SELECT COUNT(\*) FROM results' api/stats.php
echo "OK  observability files"

if grep -R -n "latest" Dockerfile docker-compose.yml docker-compose.staging.yml docker-compose.observability.yml; then
  echo "FAIL container configs must not use the latest tag"
  exit 1
fi
grep -q 'HEALTHCHECK' Dockerfile
grep -q 'pull_policy: never' docker-compose.staging.yml
echo "OK  image tags are pinned"

echo "ALL OBSERVABILITY STATIC TESTS PASSED"
