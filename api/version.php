<?php

/**
 * Версия работающего релиза (лаба 6, п.8).
 * Источник: переменная окружения APP_VERSION (задаётся при деплое / в compose).
 */

require_once __DIR__ . '/../lib/bootstrap.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

$app = require __DIR__ . '/../config/app.php';

$version = getenv('APP_VERSION');
if ($version === false || $version === '') {
    $version = 'unknown';
}

$image = getenv('APP_IMAGE');
if ($image === false || $image === '') {
    $image = null;
}

$gitSha = getenv('GIT_SHA');
if ($gitSha === false || $gitSha === '') {
    $gitSha = null;
}

http_response_code(200);
echo json_encode([
    'success' => true,
    'version' => $version,
    'variant' => (int) $app['student_variant'],
    'image' => $image,
    'git_sha' => $gitSha,
    'timestamp' => date('c'),
], JSON_UNESCAPED_UNICODE | JSON_PRETTY_PRINT);
