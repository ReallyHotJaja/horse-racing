<?php

/**
 * Версия работающего релиза (лаба 6, п.8).
 * Источник: переменная окружения APP_VERSION (задаётся при деплое / в compose).
 */

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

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
    'image' => $image,
    'git_sha' => $gitSha,
    'timestamp' => date('c'),
], JSON_UNESCAPED_UNICODE | JSON_PRETTY_PRINT);
