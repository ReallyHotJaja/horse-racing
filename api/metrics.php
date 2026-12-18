<?php

require_once __DIR__ . '/../lib/bootstrap.php';
require_once __DIR__ . '/../lib/env.php';

header('Content-Type: text/plain; version=0.0.4; charset=utf-8');
header('Cache-Control: no-store');

$app = require __DIR__ . '/../config/app.php';
$version = getenv('APP_VERSION');
if ($version === false || $version === '') {
    $version = 'unknown';
}

$appUp = 0;
$resultsTotal = 0;

try {
    require_once __DIR__ . '/../config/database.php';
    $pdo->query('SELECT 1');
    $appUp = 1;
    $resultsTotal = (int) $pdo->query('SELECT COUNT(*) FROM results')->fetchColumn();
} catch (Throwable $e) {
    $appUp = 0;
    $resultsTotal = 0;
}

$data = hr_metrics_empty();
$path = hr_metrics_path();
if (is_file($path)) {
    $decoded = json_decode((string) file_get_contents($path), true);
    if (is_array($decoded)) {
        $data = array_merge($data, $decoded);
    }
}

http_response_code(200);
echo hr_metrics_render(
    $data,
    $appUp,
    $resultsTotal,
    $version,
    (string) $app['student_variant']
);
