<?php

/**
 * Счётчики запросов хранятся в файле с блокировкой: PHP-процессы Apache
 * не разделяют память. Предметная метрика и признак доступности считаются
 * в момент отдачи /api/metrics.php.
 */

function hr_metrics_path(): string
{
    $path = getenv('METRICS_PATH');
    if (is_string($path) && $path !== '') {
        return $path;
    }

    return sys_get_temp_dir() . '/horse-racing-metrics.json';
}

function hr_metrics_empty(): array
{
    return [
        'requests' => [],
        'errors' => [],
        'duration_sum' => 0.0,
        'duration_count' => 0,
        'results_created' => 0,
    ];
}

function hr_metrics_update(callable $mutator): array
{
    $path = hr_metrics_path();
    $directory = dirname($path);
    if (!is_dir($directory)) {
        mkdir($directory, 0775, true);
    }

    $handle = fopen($path, 'c+');
    if ($handle === false) {
        return hr_metrics_empty();
    }

    flock($handle, LOCK_EX);
    $raw = stream_get_contents($handle);
    $data = json_decode($raw === false ? '' : $raw, true);
    if (!is_array($data)) {
        $data = hr_metrics_empty();
    }
    $data = array_merge(hr_metrics_empty(), $data);

    $data = $mutator($data);

    rewind($handle);
    ftruncate($handle, 0);
    fwrite($handle, json_encode($data));
    fflush($handle);
    flock($handle, LOCK_UN);
    fclose($handle);

    return $data;
}

function hr_metrics_observe(string $method, string $path, int $status, float $durationSeconds): void
{
    hr_metrics_update(function (array $data) use ($method, $path, $status, $durationSeconds) {
        $key = $method . '|' . $path . '|' . $status;
        $data['requests'][$key] = ($data['requests'][$key] ?? 0) + 1;
        if ($status >= 400) {
            $data['errors'][$key] = ($data['errors'][$key] ?? 0) + 1;
        }
        $data['duration_sum'] += $durationSeconds;
        $data['duration_count'] += 1;
        return $data;
    });
}

function hr_metrics_inc(string $name): void
{
    hr_metrics_update(function (array $data) use ($name) {
        $data[$name] = ($data[$name] ?? 0) + 1;
        return $data;
    });
}

function hr_prom_label(string $value): string
{
    return str_replace(['\\', "\n", '"'], ['\\\\', '\\n', '\\"'], $value);
}

function hr_metrics_render(
    array $data,
    int $appUp,
    int $resultsTotal,
    string $version,
    string $variant
): string {
    $lines = [];
    $lines[] = '# HELP horse_racing_app_up Application process can reach the database (1) or not (0).';
    $lines[] = '# TYPE horse_racing_app_up gauge';
    $lines[] = 'horse_racing_app_up ' . ($appUp === 1 ? '1' : '0');

    $lines[] = '# HELP horse_racing_build_info Build and student variant.';
    $lines[] = '# TYPE horse_racing_build_info gauge';
    $lines[] = sprintf(
        'horse_racing_build_info{version="%s",variant="%s"} 1',
        hr_prom_label($version),
        hr_prom_label($variant)
    );

    $lines[] = '# HELP horse_racing_http_requests_total HTTP requests by method, path and status.';
    $lines[] = '# TYPE horse_racing_http_requests_total counter';
    foreach ($data['requests'] as $key => $count) {
        [$method, $path, $status] = array_pad(explode('|', (string) $key, 3), 3, '');
        $lines[] = sprintf(
            'horse_racing_http_requests_total{method="%s",path="%s",status="%s"} %d',
            hr_prom_label($method),
            hr_prom_label($path),
            hr_prom_label($status),
            (int) $count
        );
    }

    $lines[] = '# HELP horse_racing_http_errors_total HTTP responses with status 400 or higher.';
    $lines[] = '# TYPE horse_racing_http_errors_total counter';
    $errorCount = 0;
    foreach ($data['errors'] as $count) {
        $errorCount += (int) $count;
    }
    $lines[] = 'horse_racing_http_errors_total ' . $errorCount;

    $lines[] = '# HELP horse_racing_http_request_duration_seconds Request duration in seconds.';
    $lines[] = '# TYPE horse_racing_http_request_duration_seconds summary';
    $lines[] = 'horse_racing_http_request_duration_seconds_sum ' . (float) $data['duration_sum'];
    $lines[] = 'horse_racing_http_request_duration_seconds_count ' . (int) $data['duration_count'];

    $lines[] = '# HELP horse_racing_results_total Stored race results (domain metric).';
    $lines[] = '# TYPE horse_racing_results_total gauge';
    $lines[] = 'horse_racing_results_total ' . $resultsTotal;

    $lines[] = '# HELP horse_racing_results_created_total Results created since the metrics file was reset.';
    $lines[] = '# TYPE horse_racing_results_created_total counter';
    $lines[] = 'horse_racing_results_created_total ' . (int) ($data['results_created'] ?? 0);

    return implode("\n", $lines) . "\n";
}
