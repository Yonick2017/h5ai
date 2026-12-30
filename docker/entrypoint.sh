#!/usr/bin/env bash
set -euo pipefail

mkdir -p \
    /h5ai \
    /usr/share/h5ai/_h5ai/public/cache \
    /usr/share/h5ai/_h5ai/private/cache

chown -R www-data:www-data \
    /usr/share/h5ai/_h5ai/public/cache \
    /usr/share/h5ai/_h5ai/private/cache

php-fpm -F &
PHP_FPM_PID=$!

nginx -g "daemon off;" &
NGINX_PID=$!

terminate() {
    kill -TERM "$NGINX_PID" "$PHP_FPM_PID" 2>/dev/null || true
    wait "$NGINX_PID" "$PHP_FPM_PID" 2>/dev/null || true
    exit 0
}

trap terminate SIGTERM SIGINT SIGQUIT

wait -n "$PHP_FPM_PID" "$NGINX_PID"
EXIT_CODE=$?

kill -TERM "$NGINX_PID" "$PHP_FPM_PID" 2>/dev/null || true
wait "$NGINX_PID" "$PHP_FPM_PID" 2>/dev/null || true
exit "$EXIT_CODE"
