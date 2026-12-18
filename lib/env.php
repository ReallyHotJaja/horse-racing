<?php

/**
 * Настройки читаются из переменных окружения, затем из .env.
 * Файл .env нужен локальному запуску (XAMPP); в контейнере значения
 * приходят из окружения и не обязаны лежать в каталоге, доступном всем.
 */

function hr_env_file_path(): string
{
    $override = getenv('HR_ENV_FILE');
    if (is_string($override) && $override !== '') {
        return $override;
    }

    return dirname(__DIR__) . '/.env';
}

function hr_env_from_file(): array
{
    $path = hr_env_file_path();
    if (!is_file($path) || !is_readable($path)) {
        return [];
    }

    $parsed = parse_ini_file($path);
    if ($parsed === false) {
        return [];
    }

    return $parsed;
}

function hr_env(string $key, ?string $default = null): ?string
{
    $value = getenv($key);
    if ($value !== false && $value !== '') {
        return $value;
    }

    $file = hr_env_from_file();
    if (array_key_exists($key, $file) && $file[$key] !== '') {
        return (string) $file[$key];
    }

    if ($value === '') {
        return '';
    }

    if (array_key_exists($key, $file)) {
        return (string) $file[$key];
    }

    return $default;
}
