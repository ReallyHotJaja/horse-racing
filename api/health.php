<?php

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

try {
    $envFile = __DIR__ . '/../.env';

    if (!is_file($envFile)) {
        throw new RuntimeException('Environment file is missing');
    }

    require_once __DIR__ . '/../config/database.php';
    $pdo->query('SELECT 1');

    $status = [
        'success' => true,
        'status' => 'ok',
        'database' => 'connected',
        'timestamp' => date('c'),
    ];
    http_response_code(200);

} catch (Throwable $e) {
    $status = [
        'success' => false,
        'status' => 'error',
        'database' => 'unavailable',
        'detail' => 'database connection failed',
        'timestamp' => date('c'),
    ];
    http_response_code(503);
}

echo json_encode($status, JSON_UNESCAPED_UNICODE | JSON_PRETTY_PRINT);