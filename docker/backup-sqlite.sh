#!/bin/sh
set -e

php -r '
$database = getenv("DB_DATABASE");
$backup = dirname($database) . "/backup.sqlite";

@unlink($backup);

$pdo = new PDO("sqlite:{$database}");
$pdo->exec("VACUUM INTO " . $pdo->quote($backup));

echo "Backed up to {$backup}\n";
'
