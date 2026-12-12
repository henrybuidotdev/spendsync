#!/bin/sh
set -e

if [ "$AUTORUN_ENABLED" != "true" ]; then
    exit 0
fi

php /var/www/html/artisan db:seed --force
