<?php

require_once __DIR__ . '/logger.php';
require_once __DIR__ . '/metrics.php';

if (!defined('HR_BOOTSTRAPPED')) {
    define('HR_BOOTSTRAPPED', true);

    $requestId = hr_request_id();
    if (!headers_sent()) {
        header('X-Request-Id: ' . $requestId);
    }

    $startedAt = microtime(true);

    set_exception_handler(static function (Throwable $error) use ($startedAt): void {
        $status = http_response_code();
        if (!is_int($status) || $status < 400) {
            $status = 500;
            http_response_code(500);
        }

        $path = $_SERVER['SCRIPT_NAME'] ?? 'cli';
        hr_log('error', 'unhandled_exception', $path, 'error', [
            'status' => $status,
            'exception' => $error->getMessage(),
            'exception_class' => $error::class,
        ]);

        if (!headers_sent()) {
            header('Content-Type: application/json; charset=utf-8');
        }
        echo json_encode([
            'success' => false,
            'message' => 'Внутренняя ошибка сервера',
            'request_id' => hr_request_id(),
        ], JSON_UNESCAPED_UNICODE);
    });

    register_shutdown_function(static function () use ($startedAt): void {
        $path = parse_url($_SERVER['REQUEST_URI'] ?? ($_SERVER['SCRIPT_NAME'] ?? 'cli'), PHP_URL_PATH);
        if (!is_string($path) || $path === '') {
            $path = $_SERVER['SCRIPT_NAME'] ?? 'cli';
        }
        if ($path === '/api/metrics.php') {
            return;
        }

        $status = http_response_code();
        if (!is_int($status) || $status === 0) {
            $status = 200;
        }

        $method = $_SERVER['REQUEST_METHOD'] ?? 'CLI';
        $duration = microtime(true) - $startedAt;
        if ($status >= 500) {
            $level = 'error';
            $result = 'error';
        } elseif ($status >= 400) {
            $level = 'warning';
            $result = 'rejected';
        } else {
            $level = 'info';
            $result = 'ok';
        }

        hr_metrics_observe($method, $path, $status, $duration);
        hr_log($level, 'http_request', $method . ' ' . $path, $result, [
            'status' => $status,
            'duration_ms' => round($duration * 1000, 2),
        ]);
    });
}
