<?php

$failed = 0;

function check(bool $condition, string $message): void
{
    global $failed;
    if ($condition) {
        echo "OK  $message\n";
        return;
    }
    echo "FAIL $message\n";
    $failed++;
}

$root = dirname(__DIR__);
require $root . '/lib/logger.php';
require $root . '/lib/metrics.php';
require $root . '/lib/env.php';
require $root . '/lib/race_search.php';

$app = require $root . '/config/app.php';
check((int) $app['student_variant'] === 26, 'student variant is 26');
$common = file_get_contents($root . '/ansible/vars/common.yml');
check(is_string($common) && str_contains($common, 'student_variant: 26'), 'ansible variant matches');

$logFile = tempnam(sys_get_temp_dir(), 'hr-log-');
putenv('LOG_PATH=' . $logFile);
hr_log('info', 'http_request', 'POST /api/auth.php', 'rejected', [
    'password' => 'plain-secret',
    'authorization' => 'Bearer abc.def',
    'nested' => ['db_password' => 'db-secret', 'note' => 'token=abc123'],
    'status' => 401,
]);
$log = file_get_contents($logFile);
check(is_string($log) && str_contains($log, '"event":"http_request"'), 'log has event');
check(is_string($log) && str_contains($log, '"operation":"POST /api/auth.php"'), 'log has operation');
check(is_string($log) && str_contains($log, '"result":"rejected"'), 'log has result');
check(is_string($log) && str_contains($log, '"request_id"'), 'log has request id');
check(is_string($log) && str_contains($log, '"level":"info"'), 'log has level');
check(is_string($log) && str_contains($log, '"time"'), 'log has time');
check(is_string($log) && !str_contains($log, 'plain-secret'), 'password is redacted');
check(is_string($log) && !str_contains($log, 'db-secret'), 'nested secret is redacted');
check(is_string($log) && !str_contains($log, 'Bearer abc.def'), 'bearer token is redacted');
check(is_string($log) && !str_contains($log, 'abc123'), 'token assignment is redacted');
check(is_string($log) && str_contains($log, '[REDACTED]'), 'redaction marker is present');
unlink($logFile);

$metricsFile = tempnam(sys_get_temp_dir(), 'hr-metrics-');
putenv('METRICS_PATH=' . $metricsFile);
hr_metrics_observe('GET', '/api/health.php', 200, 0.05);
hr_metrics_observe('POST', '/api/auth.php', 401, 0.02);
hr_metrics_inc('results_created');
$stored = json_decode((string) file_get_contents($metricsFile), true);
check(is_array($stored) && ($stored['duration_count'] ?? 0) === 2, 'metrics count requests');
$rendered = hr_metrics_render(is_array($stored) ? $stored : [], 1, 4, 'local', '26');
check(str_contains($rendered, 'horse_racing_app_up 1'), 'app up metric');
check(str_contains($rendered, 'variant="26"'), 'variant metric');
check(str_contains($rendered, 'horse_racing_results_total 4'), 'domain metric');
check(str_contains($rendered, 'horse_racing_http_errors_total 1'), 'error metric');
check(str_contains($rendered, 'horse_racing_http_requests_total{method="GET",path="/api/health.php",status="200"} 1'), 'request metric');
check(str_contains($rendered, 'horse_racing_results_created_total 1'), 'created counter');
check(!str_contains($rendered, 'plain-secret'), 'metrics do not contain secrets');
unlink($metricsFile);

$envFile = tempnam(sys_get_temp_dir(), 'hr-env-');
file_put_contents($envFile, "DB_HOST=from-file\nDB_PASSWORD=\"p@ss\\\"word\"\n");
putenv('HR_ENV_FILE=' . $envFile);
putenv('DB_HOST');
check(hr_env('DB_HOST') === 'from-file', 'env file fallback');
putenv('DB_HOST=from-env');
check(hr_env('DB_HOST') === 'from-env', 'environment overrides file');
putenv('DB_HOST');
putenv('HR_ENV_FILE');
unlink($envFile);

check(raceMatchesSearch(['name' => 'Московский ипподром', 'location' => 'Москва', 'status' => 'Запланирована'], '') === true, 'empty search matches');
check(raceMatchesSearch(['name' => 'Московский ипподром', 'location' => 'Москва', 'status' => 'Запланирована'], 'московские') === true, 'stem search matches');
check(raceMatchesSearch(['name' => 'Московский ипподром', 'location' => 'Москва', 'status' => 'Запланирована'], 'казань') === false, 'unrelated search does not match');
check(getWordStem('скачки') === 'скачк', 'stem drops a short ending');

$auth = file_get_contents($root . '/api/auth.php');
check(is_string($auth) && !str_contains($auth, 'hr_log') , 'auth endpoint does not log the request body itself');
$results = file_get_contents($root . '/api/results.php');
check(is_string($results) && str_contains($results, 'race_result_created'), 'result creation is a domain event');
check(
    is_string($results) && !preg_match('/hr_log\([\s\S]{0,400}finish_time/', $results),
    'domain event does not store finish time'
);

$missing = proc_open(
    [PHP_BINARY, '-r', 'try { require "config/database.php"; exit(2); } catch (Throwable $e) { fwrite(STDERR, $e->getMessage()); exit(0); }'],
    [1 => ['pipe', 'w'], 2 => ['pipe', 'w']],
    $pipes,
    $root,
    ['PATH' => getenv('PATH') ?: '/usr/bin']
);
check(is_resource($missing), 'database config subprocess started');
if (is_resource($missing)) {
    $stdout = stream_get_contents($pipes[1]);
    $stderr = stream_get_contents($pipes[2]);
    fclose($pipes[1]);
    fclose($pipes[2]);
    $code = proc_close($missing);
    check($code === 0, 'missing database settings are rejected');
    check(!str_contains($stdout . $stderr, 'password='), 'rejection does not print a password');
}

echo $failed === 0 ? "ALL PHP TESTS PASSED\n" : "PHP TESTS FAILED: $failed\n";
exit($failed === 0 ? 0 : 1);
