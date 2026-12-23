# Image for fetching Norsk Lovtidend with get.php.
# Build:  podman build -t norsk-lovtidend:local .   (or: docker build ...)
# Run:    ./run.sh   (mounts this repo at /app; see run.sh and README)
#
# The image only carries PHP and the composer dependencies. The repo itself
# is mounted at /app at run time so the cache and generated files land in
# the working tree. Base images are pinned by tag and digest.

FROM composer:2.11.4@sha256:e9b7acaf51666397cca0df2e570b7e1bf01a3bb8154737244025b6e215baaa0e AS composer

# PHP 8.3, not 8.4+: the locked symfony/dom-crawler v5.4.21 uses implicitly
# nullable parameters, which PHP 8.4 deprecates, and get.php's error handler
# turns deprecations into fatal exceptions. PHP 8.3 runs the locked
# dependencies cleanly. Base images are pinned by tag and digest.
FROM php:8.3.38-cli-alpine3.25@sha256:b81219eb5ea552160b50778b391694647dd49b75436365358052e1cbb01359a6 AS build
COPY --from=composer /usr/bin/composer /usr/bin/composer
ENV COMPOSER_ALLOW_SUPERUSER=1
WORKDIR /build
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-interaction --no-progress --optimize-autoloader

# php:cli ships with the extensions get.php needs (curl, dom, json, libxml,
# mbstring); tzdata is added so date() stamps output in Norwegian local time,
# like runs on the maintainer's machine.
FROM php:8.3.38-cli-alpine3.25@sha256:b81219eb5ea552160b50778b391694647dd49b75436365358052e1cbb01359a6
RUN apk add --no-cache tzdata
ENV TZ=Europe/Oslo
WORKDIR /app
COPY --from=build /build/vendor /opt/norsk-lovtidend/vendor
COPY composer.lock /opt/norsk-lovtidend/composer.lock
COPY docker/entrypoint.sh /usr/local/bin/entrypoint.sh
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["php", "get.php"]
