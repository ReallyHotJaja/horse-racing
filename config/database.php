<?php

require_once __DIR__ . '/../lib/env.php';

$host = hr_env('DB_HOST');
$db = hr_env('DB_NAME');
$port = hr_env('DB_PORT', '3306');
$user = hr_env('DB_USER');
$password = hr_env('DB_PASSWORD', '');

if ($host === null || $host === '' || $db === null || $db === '' || $user === null || $user === '') {
    throw new PDOException('Не заданы параметры подключения к базе данных');
}

try {
    $pdo = new PDO(
        "mysql:host=$host;port=$port;dbname=$db;charset=utf8mb4",
        $user,
        (string) $password
    );

    $pdo->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
    $pdo->setAttribute(PDO::ATTR_DEFAULT_FETCH_MODE, PDO::FETCH_ASSOC);
} catch (PDOException $e) {
    throw $e;
}
