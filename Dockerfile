# syntax=docker/dockerfile:1

FROM node:22-slim AS builder

WORKDIR /src

COPY package.json package-lock.json ./
RUN npm ci

COPY gulpfile.js README.md CHANGELOG.md ./
COPY src ./src
COPY test ./test

RUN npm run build && \
    node -e ' \
      const fs = require("fs"); \
      const file = "build/_h5ai/private/php/core/class-setup.php"; \
      let content = fs.readFileSync(file, "utf8"); \
      const target = "$this->set(\x27ROOT_PATH\x27, Util::normalize_path(dirname($this->get(\x27H5AI_PATH\x27)), false));"; \
      const replacement = "$this->set(\x27ROOT_PATH\x27, Util::normalize_path(!empty($_SERVER[\x27DOCUMENT_ROOT\x27]) ? $_SERVER[\x27DOCUMENT_ROOT\x27] : dirname($this->get(\x27H5AI_PATH\x27)), false));"; \
      if (!content.includes(target)) { \
        throw new Error("Target ROOT_PATH line not found in " + file); \
      } \
      fs.writeFileSync(file, content.replace(target, replacement), "utf8"); \
    '


FROM php:8.4-fpm

LABEL org.opencontainers.image.title="h5ai" \
      org.opencontainers.image.description="h5ai HTTP web server index with PHP 8.4, Nginx, and full media/archive dependencies" \
      org.opencontainers.image.version="0.33.0" \
      org.opencontainers.image.source="https://github.com/manti-X/h5ai"

ENV LANG=en_US.UTF-8 \
    LC_ALL=en_US.UTF-8

COPY docker/patch-rar-php84.php /tmp/patch-rar-php84.php

RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
        nginx \
        ffmpeg \
        graphicsmagick \
        ghostscript \
        zip \
        tar \
        coreutils \
        locales \
        libfreetype-dev \
        libjpeg62-turbo-dev \
        libpng-dev \
        libwebp-dev \
        libzip-dev; \
    sed -i 's/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen; \
    locale-gen en_US.UTF-8; \
    docker-php-ext-configure gd --with-freetype --with-jpeg --with-webp; \
    docker-php-ext-install -j"$(nproc)" gd exif zip; \
    cd /tmp; \
    pecl download rar-4.2.0; \
    tar xzf rar-4.2.0.tgz; \
    cd /tmp/rar-4.2.0; \
    php /tmp/patch-rar-php84.php; \
    phpize; \
    ./configure; \
    make -j"$(nproc)"; \
    make install; \
    docker-php-ext-enable rar; \
    cd /; \
    rm -rf /tmp/rar-4.2.0 /tmp/rar-4.2.0.tgz /tmp/patch-rar-php84.php /tmp/pear; \
    # Keep runtime shared libraries used by installed PHP extensions before purging -dev packages
    runtime_libs="$(ldd /usr/local/lib/php/extensions/*/*.so \
        | awk '/=> \// { print $3 }' \
        | xargs -r -n1 realpath \
        | sort -u \
        | while read -r lib; do \
            dpkg-query -S "$lib" 2>/dev/null || dpkg-query -S "${lib#/usr}" 2>/dev/null || true; \
          done \
        | cut -d: -f1 \
        | sort -u)"; \
    if [ -n "$runtime_libs" ]; then apt-mark manual $runtime_libs; fi; \
    apt-get purge -y --auto-remove \
        libfreetype-dev \
        libjpeg62-turbo-dev \
        libpng-dev \
        libwebp-dev \
        libzip-dev; \
    # Verify every required PHP extension loads cleanly with zero startup warnings
    test -z "$(php -m 2>&1 >/dev/null)"; \
    php -r 'foreach (["fileinfo", "sqlite3", "zip", "rar", "gd", "exif"] as $e) { if (!extension_loaded($e)) { exit(1); } } $gd = gd_info(); if (empty($gd["JPEG Support"]) || empty($gd["WebP Support"])) { exit(1); }'; \
    rm -rf /var/lib/apt/lists/*; \
    # Configure nginx logs and disable default Debian site
    rm -f /etc/nginx/sites-enabled/default; \
    ln -sf /dev/stdout /var/log/nginx/access.log; \
    ln -sf /dev/stderr /var/log/nginx/error.log; \
    # Use production PHP defaults as base
    cp "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"

COPY --from=builder /src/build/_h5ai /usr/share/h5ai/_h5ai
COPY docker/nginx.conf /etc/nginx/conf.d/default.conf
COPY docker/php.ini /usr/local/etc/php/conf.d/h5ai.ini
COPY docker/php-fpm-pool.conf /usr/local/etc/php-fpm.d/zz-h5ai.conf
COPY docker/entrypoint.sh /usr/local/bin/docker-entrypoint.sh

RUN set -eux; \
    chmod +x /usr/local/bin/docker-entrypoint.sh; \
    mkdir -p \
        /h5ai \
        /usr/share/h5ai/_h5ai/public/cache \
        /usr/share/h5ai/_h5ai/private/cache; \
    chown -R www-data:www-data \
        /usr/share/h5ai/_h5ai/public/cache \
        /usr/share/h5ai/_h5ai/private/cache

EXPOSE 80

VOLUME ["/h5ai"]

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD php -r '$ctx = stream_context_create(["http" => ["timeout" => 3, "user_agent" => "h5ai-healthcheck/1.0"]]); $b = @file_get_contents("http://127.0.0.1/_h5ai/public/index.php", false, $ctx); exit($b !== false && strpos($b, "h5ai") !== false ? 0 : 1);'

ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
