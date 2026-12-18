<?php

/**
 * Структурированный журнал: время, уровень, тип события, адрес операции,
 * результат и идентификатор запроса. Пароли и токены в журнал не попадают.
 */

function hr_request_id(): string
{
    static $id = null;
    if ($id !== null) {
        return $id;
    }

    $incoming = $_SERVER['HTTP_X_REQUEST_ID'] ?? '';
    if (is_string($incoming) && preg_match('/^[A-Za-z0-9._-]{1,64}$/', $incoming)) {
        $id = $incoming;
        return $id;
    }

    $id = bin2hex(random_bytes(8));
    return $id;
}

function hr_secret_key(string $key): bool
{
    $normalized = strtolower($key);
    $names = [
        'password',
        'password_hash',
        'passwd',
        'token',
        'access_token',
        'refresh_token',
        'authorization',
        'secret',
        'db_password',
        'db_root_password',
        'mysql_password',
        'mysql_root_password',
        'api_key',
        'cookie',
        'set-cookie',
        'mysql_pwd',
    ];

    return in_array($normalized, $names, true);
}

function hr_redact_string(string $value): string
{
    $value = preg_replace('/Bearer\s+\S+/i', 'Bearer [REDACTED]', $value) ?? $value;
    $value = preg_replace(
        '/(password|passwd|token|secret|authorization|api_key)\s*([=:])\s*\S+/i',
        '$1$2[REDACTED]',
        $value
    ) ?? $value;

    return $value;
}

function hr_redact(mixed $value, ?string $key = null): mixed
{
    if ($key !== null && hr_secret_key($key)) {
        return '[REDACTED]';
    }

    if (is_array($value)) {
        $out = [];
        foreach ($value as $childKey => $child) {
            $name = is_string($childKey) ? $childKey : null;
            $out[$childKey] = hr_redact($child, $name);
        }
        return $out;
    }

    if (is_string($value)) {
        return hr_redact_string($value);
    }

    return $value;
}

function hr_log(string $level, string $event, string $operation, string $result, array $context = []): void
{
    $record = [
        'time' => date('c'),
        'level' => $level,
        'event' => $event,
        'operation' => $operation,
        'result' => $result,
        'request_id' => hr_request_id(),
    ];

    foreach (hr_redact($context) as $key => $value) {
        if (!array_key_exists($key, $record)) {
            $record[$key] = $value;
        }
    }

    $line = json_encode($record, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    if ($line === false) {
        return;
    }
    $line .= "\n";

    file_put_contents('php://stderr', $line);

    $path = getenv('LOG_PATH');
    if (is_string($path) && $path !== '') {
        file_put_contents($path, $line, FILE_APPEND | LOCK_EX);
    }
}
