#!/bin/sh
# Tests for run.sh and docker/entrypoint.sh.
#
# No real containers are started: fake podman/docker binaries are put first
# on PATH and record their arguments to $FAKE_LOG. run.sh is exercised with
# a minimal PATH (MINBIN) so the real podman/docker on the host cannot
# interfere.
#
# Run from anywhere: sh tests/test-container.sh

set -u

REPO_ROOT=$(cd "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

FAKEBIN="$TMP/fakebin"
MINBIN="$TMP/minbin"
LOG="$TMP/engines.log"
mkdir -p "$FAKEBIN" "$MINBIN"
for tool in dirname id grep mkdir cp cmp; do
  ln -s "$(command -v $tool)" "$MINBIN/$tool"
done

PASS=0
FAIL=0
ok()  { PASS=$((PASS+1)); echo "ok   - $1"; }
bad() { FAIL=$((FAIL+1)); echo "FAIL - $1"; }

# make_engine <name> <version-output>: fake container engine that logs argv.
make_engine() {
  cat > "$FAKEBIN/$1" <<EOF
#!/bin/sh
echo "$1 \$@" >> "\$FAKE_LOG"
if [ "\$1" = "--version" ]; then
  echo "$2"
  exit 0
fi
if [ "\$1" = "image" ] && [ "\$2" = "inspect" ]; then
  if [ "\${FAKE_IMAGE_EXISTS:-1}" = "1" ]; then exit 0; else exit 1; fi
fi
exit 0
EOF
  chmod +x "$FAKEBIN/$1"
}

# recorder: fake command that logs each argument on its own line.
cat > "$FAKEBIN/rec" <<'EOF'
#!/bin/sh
i=1
for a in "$@"; do
  echo "arg$i=$a" >> "$FAKE_LOG"
  i=$((i+1))
done
EOF
chmod +x "$FAKEBIN/rec"

# run_run_sh <args...>: run run.sh with fake engines; output in $TMP/out, $TMP/err.
run_run_sh() {
  : > "$LOG"
  PATH="$FAKEBIN:$MINBIN" FAKE_LOG="$LOG" FAKE_IMAGE_EXISTS="${FAKE_IMAGE_EXISTS:-1}" \
    /bin/sh "$REPO_ROOT/run.sh" "$@" > "$TMP/out" 2> "$TMP/err"
  echo "exit=$?"
}

log_has()    { grep -qF -- "$1" "$LOG"; }
log_lacks()  { ! grep -qF -- "$1" "$LOG"; }
err_has()    { grep -qF -- "$1" "$TMP/err"; }
err_lacks()  { ! grep -qF -- "$1" "$TMP/err"; }

echo "== run.sh =="

# R1: no engine on PATH at all -> clean error, non-zero exit.
rm -f "$FAKEBIN/podman" "$FAKEBIN/docker"
code=$(run_run_sh)
if [ "$code" != "exit=0" ] && err_has "neither podman nor docker"; then
  ok "R1 no engine on PATH: non-zero exit with clear error"
else
  bad "R1 no engine on PATH (code=$code, err=$(cat "$TMP/err"))"
fi

# R2: CONTAINER_ENGINE pointing at a missing binary -> clean error.
: > "$LOG"
code=$(PATH="$FAKEBIN:$MINBIN" FAKE_LOG="$LOG" CONTAINER_ENGINE=bogus \
  /bin/sh "$REPO_ROOT/run.sh" > "$TMP/out" 2> "$TMP/err"; echo "exit=$?")
if [ "$code" != "exit=0" ] && err_has "bogus"; then
  ok "R2 CONTAINER_ENGINE=bogus: non-zero exit naming the engine"
else
  bad "R2 CONTAINER_ENGINE=bogus (code=$code, err=$(cat "$TMP/err"))"
fi

# R3: both engines present -> podman preferred, keep-id user mapping.
make_engine podman "podman version 5.7.0"
make_engine docker "Docker version 27.3.1, build abc"
code=$(run_run_sh)
if [ "$code" = "exit=0" ] && log_has "podman run --rm" && log_has "--userns=keep-id" && log_lacks "--user $(id -u):$(id -g)"; then
  ok "R3 podman preferred over docker, uses --userns=keep-id"
else
  bad "R3 podman preference (code=$code, log=$(cat "$LOG"))"
fi

# R4: only docker (real docker version string) -> --user <uid>:<gid>.
rm -f "$FAKEBIN/podman"
code=$(run_run_sh)
if [ "$code" = "exit=0" ] && log_has "docker run --rm" && log_has "--user $(id -u):$(id -g)"; then
  ok "R4 docker only: uses --user $(id -u):$(id -g)"
else
  bad "R4 docker only (code=$code, log=$(cat "$LOG"))"
fi

# R5: 'docker' that is really a podman shim -> keep-id, not --user.
make_engine docker "podman version 5.7.0"
code=$(run_run_sh)
if [ "$code" = "exit=0" ] && log_has "docker run --rm" && log_has "--userns=keep-id" && log_lacks "--user $(id -u):$(id -g)"; then
  ok "R5 podman shim named docker: detected via --version, uses keep-id"
else
  bad "R5 podman shim (code=$code, log=$(cat "$LOG"))"
fi

# R6: image missing -> build logged before run.
make_engine podman "podman version 5.7.0"
rm -f "$FAKEBIN/docker"
FAKE_IMAGE_EXISTS=0
code=$(run_run_sh)
build_line=$(grep -nF "podman build -t norsk-lovtidend:local" "$LOG" | head -1 | cut -d: -f1)
run_line=$(grep -nF "podman run --rm" "$LOG" | head -1 | cut -d: -f1)
if [ "$code" = "exit=0" ] && [ -n "$build_line" ] && [ -n "$run_line" ] && [ "$build_line" -lt "$run_line" ]; then
  ok "R6 missing image: build runs before run"
else
  bad "R6 build before run (code=$code, log=$(cat "$LOG"))"
fi

# R7: image present -> no build.
FAKE_IMAGE_EXISTS=1
code=$(run_run_sh)
if [ "$code" = "exit=0" ] && log_lacks "podman build"; then
  ok "R7 existing image: no build"
else
  bad "R7 no build when image exists (code=$code, log=$(cat "$LOG"))"
fi

# R8: no args -> full update runs `php -d memory_limit=512M get.php` (the
#     image default CMD is plain `php get.php`; 128M is too small for a full
#     run). With args -> passed through after the image, untouched.
code=$(run_run_sh)
expected_base="podman run --rm --userns=keep-id -v $REPO_ROOT:/app norsk-lovtidend:local"
if [ "$code" = "exit=0" ] && log_has "$expected_base php -d memory_limit=512M get.php"; then
  ok "R8a no args: full update runs php -d memory_limit=512M get.php"
else
  bad "R8a no args (code=$code, log=$(cat "$LOG"))"
fi
code=$(run_run_sh php -v)
if [ "$code" = "exit=0" ] && log_has "$expected_base php -v" && log_lacks "memory_limit"; then
  ok "R8b args: passed through after the image name, no memory flag added"
else
  bad "R8b args passthrough (code=$code, log=$(cat "$LOG"))"
fi

# R9: partial get.php run -> warning about overwritten output files;
#     non-get.php command or a full get.php run -> no warning.
code=$(run_run_sh php get.php 2025)
if [ "$code" = "exit=0" ] && err_has "overwrites"; then
  ok "R9a get.php with year arg: partial-run warning on stderr"
else
  bad "R9a partial-run warning (code=$code, err=$(cat "$TMP/err"))"
fi
code=$(run_run_sh php -v)
if [ "$code" = "exit=0" ] && err_lacks "overwrites"; then
  ok "R9b non-get.php args: no partial-run warning"
else
  bad "R9b no warning for php -v (code=$code, err=$(cat "$TMP/err"))"
fi
code=$(run_run_sh php get.php)
if [ "$code" = "exit=0" ] && err_lacks "overwrites"; then
  ok "R9c full run (php get.php, no args): no partial-run warning"
else
  bad "R9c full run wrongly warned (code=$code, err=$(cat "$TMP/err"))"
fi
code=$(run_run_sh php ./get.php 2025)
if [ "$code" = "exit=0" ] && err_has "overwrites"; then
  ok "R9d partial run via ./get.php path: warning on stderr"
else
  bad "R9d ./get.php partial run not warned (code=$code, err=$(cat "$TMP/err"))"
fi

# R11: SELinux hosts get the :z relabel suffix on the mount; others do not.
cat > "$FAKEBIN/selinuxenabled" <<'EOF'
#!/bin/sh
exit "${FAKE_SELINUX:-1}"
EOF
chmod +x "$FAKEBIN/selinuxenabled"
: > "$LOG"
code=$(PATH="$FAKEBIN:$MINBIN" FAKE_LOG="$LOG" FAKE_IMAGE_EXISTS=1 FAKE_SELINUX=0 \
  /bin/sh "$REPO_ROOT/run.sh" > "$TMP/out" 2> "$TMP/err"; echo "exit=$?")
if [ "$code" = "exit=0" ] && log_has "-v $REPO_ROOT:/app:z"; then
  ok "R11a SELinux enabled: mount gets :z suffix"
else
  bad "R11a SELinux :z (code=$code, log=$(cat "$LOG"))"
fi
: > "$LOG"
code=$(PATH="$FAKEBIN:$MINBIN" FAKE_LOG="$LOG" FAKE_IMAGE_EXISTS=1 FAKE_SELINUX=1 \
  /bin/sh "$REPO_ROOT/run.sh" > "$TMP/out" 2> "$TMP/err"; echo "exit=$?")
if [ "$code" = "exit=0" ] && log_has "-v $REPO_ROOT:/app " && log_lacks ":z"; then
  ok "R11b SELinux disabled: no :z suffix"
else
  bad "R11b no :z when SELinux off (code=$code, log=$(cat "$LOG"))"
fi
rm -f "$FAKEBIN/selinuxenabled"

# R10: IMAGE env overrides the image name.
: > "$LOG"
code=$(PATH="$FAKEBIN:$MINBIN" FAKE_LOG="$LOG" FAKE_IMAGE_EXISTS=1 IMAGE=example.com/x:y \
  /bin/sh "$REPO_ROOT/run.sh" > "$TMP/out" 2> "$TMP/err"; echo "exit=$?")
if [ "$code" = "exit=0" ] && log_has "example.com/x:y"; then
  ok "R10 IMAGE env var overrides image name"
else
  bad "R10 IMAGE override (code=$code, log=$(cat "$LOG"))"
fi

echo "== docker/entrypoint.sh =="

ENTRY="$REPO_ROOT/docker/entrypoint.sh"

# run_entry <appdir> <vendorsource> <imagelock> <args...>
run_entry() {
  appdir=$1; vsrc=$2; ilock=$3; shift 3
  : > "$LOG"
  APP_DIR="$appdir" VENDOR_SOURCE="$vsrc" IMAGE_LOCK="$ilock" FAKE_LOG="$LOG" \
    PATH="$FAKEBIN:$MINBIN" /bin/sh "$ENTRY" "$@" > "$TMP/out" 2> "$TMP/err"
  echo "exit=$?"
}

# E1: no vendor in the working tree -> copied from the image, command run.
rm -rf "$TMP/app" "$TMP/vsrc"
mkdir -p "$TMP/vsrc"
echo "<?php // autoload" > "$TMP/vsrc/autoload.php"
echo "lib" > "$TMP/vsrc/Symfony.php"
code=$(run_entry "$TMP/app" "$TMP/vsrc" "$TMP/no-lock" rec php get.php 2025)
if [ "$code" = "exit=0" ] && [ -f "$TMP/app/vendor/autoload.php" ] && [ -f "$TMP/app/vendor/Symfony.php" ] \
   && err_has "copying" && [ "$(sed -n 1p "$LOG")" = "arg1=php" ] && [ "$(sed -n 3p "$LOG")" = "arg3=2025" ]; then
  ok "E1 missing vendor: copied into working tree, command executed with args"
else
  bad "E1 vendor copy (code=$code, err=$(cat "$TMP/err"), log=$(cat "$LOG"))"
fi

# E2: vendor already present -> left untouched, no copy message.
mkdir -p "$TMP/app/vendor"
echo "sentinel" > "$TMP/app/vendor/autoload.php"
code=$(run_entry "$TMP/app" "$TMP/vsrc" "$TMP/no-lock" rec x)
if [ "$code" = "exit=0" ] && [ "$(cat "$TMP/app/vendor/autoload.php")" = "sentinel" ] && err_lacks "copying"; then
  ok "E2 existing vendor: not overwritten"
else
  bad "E2 existing vendor (code=$code, err=$(cat "$TMP/err"))"
fi

# E3: vendor exists as an empty dir -> filled, no nested vendor/vendor.
rm -rf "$TMP/app"
mkdir -p "$TMP/app/vendor"
code=$(run_entry "$TMP/app" "$TMP/vsrc" "$TMP/no-lock" rec x)
if [ "$code" = "exit=0" ] && [ -f "$TMP/app/vendor/autoload.php" ] && [ ! -e "$TMP/app/vendor/vendor" ]; then
  ok "E3 empty vendor dir: filled without nesting"
else
  bad "E3 empty vendor dir (code=$code, log=$(cat "$LOG"))"
fi

# E4: composer.lock matching the image's -> no warning; differing -> warning.
echo "lock-A" > "$TMP/lockA"
echo "lock-A" > "$TMP/app/composer.lock"
code=$(run_entry "$TMP/app" "$TMP/vsrc" "$TMP/lockA" rec x)
if [ "$code" = "exit=0" ] && err_lacks "differs"; then
  ok "E4a matching composer.lock: no warning"
else
  bad "E4a matching lock (code=$code, err=$(cat "$TMP/err"))"
fi
echo "lock-B" > "$TMP/app/composer.lock"
code=$(run_entry "$TMP/app" "$TMP/vsrc" "$TMP/lockA" rec x)
if [ "$code" = "exit=0" ] && err_has "differs"; then
  ok "E4b differing composer.lock: warning on stderr"
else
  bad "E4b differing lock (code=$code, err=$(cat "$TMP/err"))"
fi

# E5: arguments with spaces survive exec intact.
rm -rf "$TMP/app"
code=$(run_entry "$TMP/app" "$TMP/vsrc" "$TMP/no-lock" rec "echo hi" "a b")
if [ "$code" = "exit=0" ] && [ "$(sed -n 1p "$LOG")" = "arg1=echo hi" ] && [ "$(sed -n 2p "$LOG")" = "arg2=a b" ]; then
  ok "E5 arguments with spaces passed through exactly"
else
  bad "E5 arg passthrough (code=$code, log=$(cat "$LOG"))"
fi

echo
echo "passed: $PASS, failed: $FAIL"
[ "$FAIL" -eq 0 ]
