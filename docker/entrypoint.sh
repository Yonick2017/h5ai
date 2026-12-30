#!/usr/bin/env bash
set -euo pipefail

if [ -n "${PGID:-}" ]; then
    if ! [[ "$PGID" =~ ^[0-9]+$ ]]; then
        echo "Error: PGID must be a non-negative integer, got: $PGID" >&2
        exit 1
    fi
    groupmod -o -g "$PGID" www-data
fi

if [ -n "${PUID:-}" ]; then
    if ! [[ "$PUID" =~ ^[0-9]+$ ]]; then
        echo "Error: PUID must be a non-negative integer, got: $PUID" >&2
        exit 1
    fi
    usermod -o -u "$PUID" www-data
fi

mkdir -p \
    /h5ai \
    /usr/share/h5ai/_h5ai/public/cache \
    /usr/share/h5ai/_h5ai/private/cache \
    /var/lib/nginx

chown -R www-data:www-data \
    /usr/share/h5ai/_h5ai/public/cache \
    /usr/share/h5ai/_h5ai/private/cache \
    /var/lib/nginx

PHP_FPM_ARGS=(-F)
if [ "${PUID:-}" = "0" ]; then
    PHP_FPM_ARGS+=(-R)
fi

php-fpm "${PHP_FPM_ARGS[@]}" &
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
