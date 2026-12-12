<?php

$envFile = __DIR__ . '/../.env';

if (!file_exists($envFile)) {
    throw new PDOException('Файл .env не найден');
}

$env = parse_ini_file($envFile);
if ($env === false) {
    throw new PDOException('Не удалось прочитать файл .env');
}

$host = $env['DB_HOST'] ?? 'localhost';
$db = $env['DB_NAME'] ?? 'horse_racing';
$port = $env['DB_PORT'] ?? '3306';
$user = $env['DB_USER'] ?? 'root';
$password = $env['DB_PASSWORD'] ?? '';

try {
    $pdo = new PDO(
        "mysql:host=$host;port=$port;dbname=$db;charset=utf8mb4",
        $user,
        $password
    );

    $pdo->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
    $pdo->setAttribute(PDO::ATTR_DEFAULT_FETCH_MODE, PDO::FETCH_ASSOC);

} catch (PDOException $e) {
    // Вызывающий endpoint сам задаёт корректный HTTP-статус и безопасное сообщение.
    throw $e;
}
