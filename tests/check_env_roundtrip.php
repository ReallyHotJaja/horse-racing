<?php

$values = parse_ini_file($argv[1]);
$expected = $argv[2];

if (!is_array($values) || ($values['DB_PASSWORD'] ?? '') !== $expected) {
    fwrite(STDERR, 'got=[' . (is_array($values) ? ($values['DB_PASSWORD'] ?? '') : '') . "]\n");
    exit(1);
}
