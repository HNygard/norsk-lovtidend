#!/bin/sh
# Run the Norsk Lovtidend fetcher (get.php) in a container, so PHP and the
# composer dependencies do not need to be installed on the host.
# Works with both podman and docker.
#
# Usage:
#   ./run.sh                                full update (all years; fresh cache
#                                           pages are reused, see README).
#                                           Runs `php -d memory_limit=512M
#                                           get.php`: PHP's default 128M is too
#                                           small for a full run (it dies around
#                                           year 1994); 512M is enough.
#   ./run.sh php get.php 2025               update one year only
#   ./run.sh php get.php 2025 2024-06-03    only announcements whose URL
#                                           contains the given text
#   ./run.sh php -v                         any other command in the container
#                                           (passed through as-is; add your own
#                                           -d memory_limit=... if it needs more
#                                           than PHP's default 128M)
#
# The repo is mounted at /app, so the cache and the generated files land in
# this working tree, owned by your user (no root-owned files). The composer
# dependencies are copied into vendor/ on first run; vendor/ is gitignored.
#
# Environment:
#   CONTAINER_ENGINE=podman|docker   force which engine to use
#   IMAGE=<name>                     override the image name
#
# Rebuild the image after changing Dockerfile or composer.lock:
#   podman build -t norsk-lovtidend:local .     (or: docker build ...)

set -e

cd "$(dirname "$0")"

IMAGE=${IMAGE:-norsk-lovtidend:local}

if [ -n "${CONTAINER_ENGINE:-}" ]; then
  ENGINE=$CONTAINER_ENGINE
  if ! command -v "$ENGINE" >/dev/null 2>&1; then
    echo "run.sh: CONTAINER_ENGINE='$ENGINE' not found on PATH" >&2
    exit 1
  fi
elif command -v podman >/dev/null 2>&1; then
  ENGINE=podman
elif command -v docker >/dev/null 2>&1; then
  ENGINE=docker
else
  echo "run.sh: neither podman nor docker found on PATH; install one or set CONTAINER_ENGINE" >&2
  exit 1
fi

if ! "$ENGINE" image inspect "$IMAGE" >/dev/null 2>&1; then
  echo "run.sh: building image $IMAGE (first run) ..." >&2
  "$ENGINE" build -t "$IMAGE" -f Dockerfile .
fi

# Run as the host user so generated files are owned by you.
# podman (including a docker shim that is really podman) maps the host user
# with --userns=keep-id; a real docker daemon uses --user.
if "$ENGINE" --version 2>/dev/null | grep -qi podman; then
  USER_ARGS="--userns=keep-id"
else
  USER_ARGS="--user $(id -u):$(id -g)"
fi

# On SELinux hosts (Fedora/RHEL) the bind mount must be relabeled or the
# container cannot read or write it.
MOUNT_SUFFIX=""
if command -v selinuxenabled >/dev/null 2>&1 && selinuxenabled; then
  MOUNT_SUFFIX=":z"
fi

if [ $# -gt 0 ]; then
  # Warn when get.php is invoked with a year or filter argument: such a
  # partial run overwrites the output files with only the fetched subset.
  partial=0
  prev=""
  for a in "$@"; do
    case "$prev" in
      get.php|*/get.php) partial=1 ;;
    esac
    prev=$a
  done
  if [ "$partial" -eq 1 ]; then
    echo "run.sh: note: a partial run overwrites norsk-lovtidend.json and the CSV/HTML files with only the fetched subset; restore them with git checkout or do a full run afterwards" >&2
  fi
  exec "$ENGINE" run --rm $USER_ARGS -v "$PWD:/app$MOUNT_SUFFIX" "$IMAGE" "$@"
else
  # Full update: pass the command explicitly instead of relying on the image
  # CMD, so the PHP memory limit can be raised (see the usage note above).
  exec "$ENGINE" run --rm $USER_ARGS -v "$PWD:/app$MOUNT_SUFFIX" "$IMAGE" php -d memory_limit=512M get.php
fi
