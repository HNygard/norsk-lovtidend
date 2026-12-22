#!/bin/sh
# Container entry point for norsk-lovtidend.
#
# The repo is mounted at /app (see run.sh). The image carries the composer
# dependencies built from composer.lock; they are copied into the mounted
# working tree on first run so get.php finds vendor/autoload.php next to
# itself. Everything runs as the host user (run.sh maps the user), so the
# copied files are owned by you.
#
# Environment (mainly for tests):
#   APP_DIR         working tree mount point   (default /app)
#   VENDOR_SOURCE   vendor/ baked into image   (default /opt/norsk-lovtidend/vendor)
#   IMAGE_LOCK      composer.lock the image's vendor was built from
#                   (default /opt/norsk-lovtidend/composer.lock)

set -e

APP_DIR=${APP_DIR:-/app}
VENDOR_SOURCE=${VENDOR_SOURCE:-/opt/norsk-lovtidend/vendor}
IMAGE_LOCK=${IMAGE_LOCK:-/opt/norsk-lovtidend/composer.lock}

if [ ! -f "$APP_DIR/vendor/autoload.php" ]; then
  echo "entrypoint: copying composer dependencies into $APP_DIR/vendor (first run) ..." >&2
  mkdir -p "$APP_DIR/vendor"
  cp -r "$VENDOR_SOURCE/." "$APP_DIR/vendor/"
fi

if [ -f "$APP_DIR/composer.lock" ] && [ -f "$IMAGE_LOCK" ] && ! cmp -s "$APP_DIR/composer.lock" "$IMAGE_LOCK"; then
  echo "entrypoint: warning: composer.lock differs from the one the image's vendor/ was built from; rebuild the image or delete $APP_DIR/vendor" >&2
fi

exec "$@"
