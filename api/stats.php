<?php

require_once __DIR__ . '/../lib/bootstrap.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

try {
    require_once __DIR__ . '/../config/database.php';

    $counts = [
        'owners' => (int) $pdo->query('SELECT COUNT(*) FROM owners')->fetchColumn(),
        'jockeys' => (int) $pdo->query('SELECT COUNT(*) FROM jockeys')->fetchColumn(),
        'horses' => (int) $pdo->query('SELECT COUNT(*) FROM horses')->fetchColumn(),
        'races' => (int) $pdo->query('SELECT COUNT(*) FROM races')->fetchColumn(),
        'results' => (int) $pdo->query('SELECT COUNT(*) FROM results')->fetchColumn(),
    ];

    http_response_code(200);
    echo json_encode([
        'success' => true,
        'data' => $counts,
    ], JSON_UNESCAPED_UNICODE | JSON_PRETTY_PRINT);
} catch (Throwable $e) {
    http_response_code(503);
    echo json_encode([
        'success' => false,
        'message' => 'Ошибка базы данных',
    ], JSON_UNESCAPED_UNICODE);
}
