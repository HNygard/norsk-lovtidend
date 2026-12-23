#!/bin/sh
# Tests for get.php's collect-errors behavior (Hallvard, 2026-12-23): the run
# processes every entry, collects per-entry errors instead of stopping at the
# first one, reports them all at the end, exits 3 and writes no dataset output
# files (main JSON/CSV/HTML and the per-law norway-law-java JSONs, which are
# staged and only flushed when the dataset is complete) when any error
# occurred; a clean run exits 0 and writes the outputs.
#
# Fixtures: four real law documents from the committed cache/2025, copied into
# a scratch working tree, plus a crafted list page linking exactly those four.
# A strip step (run inside the container) removes the Korttittel meta row from
# chosen docs: new laws must be collected as errors, an amending law must get
# the law-id fallback. No network: everything is served from the scratch
# cache, and the test asserts zero live GETs.
#
# Run from anywhere: sh tests/test-error-collection.sh

set -u

REPO_ROOT=$(cd "$(dirname "$0")/.." && pwd)
PASS=0
FAIL=0
ok()  { PASS=$((PASS+1)); echo "ok   - $1"; }
bad() { FAIL=$((FAIL+1)); echo "FAIL - $1"; }

DOC_ERR1=2025-03-28-5     # LOV-2025-03-28-5, new law, stripped -> error
DOC_ERR2=2025-04-10-8     # LOV-2025-04-10-8, new law, stripped -> error
DOC_FALLBACK=2025-02-07-1 # LOV-2025-02-07-1, amending law, stripped -> law-id fallback
DOC_CLEAN=2025-04-10-9    # LOV-2025-04-10-9, new law, kept intact, linked last

make_scratch() {
    T=$1
    rm -rf "$T"
    mkdir -p "$T/cache/2025/paged-list" "$T/cache/2025/LTI-lov"
    cp "$REPO_ROOT/get.php" "$REPO_ROOT/shortname.php" "$REPO_ROOT/composer.json" \
       "$REPO_ROOT/composer.lock" "$REPO_ROOT/run.sh" "$T/"
    for d in $DOC_ERR1 $DOC_ERR2 $DOC_FALLBACK $DOC_CLEAN; do
        cp "$REPO_ROOT/cache/2025/LTI-lov/$d.html" "$T/cache/2025/LTI-lov/$d.html"
    done
    cat > "$T/cache/2025/paged-list/offset-0.html" <<EOF
<!DOCTYPE html>
<html lang="no"><body>
<main id="main-content">
<section>
<div class="documentList">
<a href="/dokument/LTI/lov/$DOC_ERR1">Lov A</a>
<a href="/dokument/LTI/lov/$DOC_ERR2">Lov B</a>
<a href="/dokument/LTI/lov/$DOC_FALLBACK">Lov C</a>
<a href="/dokument/LTI/lov/$DOC_CLEAN">Lov D</a>
</div>
<p class="center-align">Viser 1 - 4 av 4 treff</p>
</section>
</main>
</body></html>
EOF
    cat > "$T/strip.php" <<'EOF'
<?php
foreach (array_slice($argv, 1) as $file) {
    $html = file_get_contents($file);
    $stripped = preg_replace(
        '/<tr[^>]*>(?:(?!<\/tr>).)*?metaField_korttittel(?:(?!<\/tr>).)*?<\/tr>/s',
        '',
        $html
    );
    if ($stripped === $html || strpos($stripped, 'metaField_korttittel') !== false) {
        fwrite(STDERR, "strip failed for $file\n");
        exit(1);
    }
    file_put_contents($file, $stripped);
}
EOF
}

run_get() {
    (cd "$1" && ./run.sh php get.php 2025) > "$1/run.log" 2>&1
    echo $?
}

strip_docs() {
    T=$1
    shift
    (cd "$T" && ./run.sh php strip.php "$@") > "$T/strip.log" 2>&1
}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# --- Scenario A: two new laws without Korttittel must be collected, not fatal ---
A="$TMP/a"
make_scratch "$A"
strip_docs "$A" \
    "cache/2025/LTI-lov/$DOC_ERR1.html" \
    "cache/2025/LTI-lov/$DOC_ERR2.html" \
    "cache/2025/LTI-lov/$DOC_FALLBACK.html" \
    && ok "fixture strip ran" || bad "fixture strip ran"

rc=$(run_get "$A")
[ "$rc" -eq 3 ] && ok "error run exits 3" || bad "error run exits 3 (got $rc)"
grep -q 'ERROR REPORT: 2 entries failed' "$A/run.log" \
    && ok "error report at end counts exactly the two failed entries" \
    || bad "error report at end counts exactly the two failed entries"
grep -q 'LOV-2025-03-28-5' "$A/run.log" \
    && ok "first error law in report" || bad "first error law in report"
grep -q 'LOV-2025-04-10-8' "$A/run.log" \
    && ok "second error law in report (run continued past the first error)" \
    || bad "second error law in report (run continued past the first error)"
grep -q 'LOV-2025-02-07-1' "$A/run.log" \
    && bad "amending fallback law is NOT in the error report" \
    || ok "amending fallback law is NOT in the error report"
grep -q 'LOV-2025-04-10-9' "$A/run.log" \
    && bad "clean law is NOT in the error report" \
    || ok "clean law is NOT in the error report"
for d in $DOC_ERR1 $DOC_ERR2 $DOC_FALLBACK $DOC_CLEAN; do
    [ -f "$A/cache/2025/LTI-lov/$d.html.extracted_text.json" ] \
        && ok "entry $d was processed (extracted_text sidecar written)" \
        || bad "entry $d was processed (extracted_text sidecar written)"
done
[ ! -f "$A/norsk-lovtidend.json" ] \
    && ok "no main output files written when errors occurred" \
    || bad "no main output files written when errors occurred"
[ "$(find "$A/norway-law-java" -name '*.json' 2>/dev/null | wc -l)" -eq 0 ] \
    && ok "no per-law norway-law-java JSONs written when errors occurred" \
    || bad "no per-law norway-law-java JSONs written when errors occurred"
[ ! -d "$A/norway-law-java/.staging" ] \
    && ok "staging dir cleaned up on error" || bad "staging dir cleaned up on error"
[ "$(grep -c 'GET https' "$A/run.log")" -eq 0 ] \
    && ok "error run made no live GETs" || bad "error run made no live GETs"

# --- Scenario B: clean run exits 0 and writes all outputs ---
B="$TMP/b"
make_scratch "$B"
rc=$(run_get "$B")
[ "$rc" -eq 0 ] && ok "clean run exits 0" || bad "clean run exits 0 (got $rc)"
[ -f "$B/norsk-lovtidend.json" ] \
    && ok "clean run writes output files" || bad "clean run writes output files"
grep -q '"itemCountLaws": 4' "$B/norsk-lovtidend.json" 2>/dev/null \
    && ok "clean run output contains all four entries" \
    || bad "clean run output contains all four entries"
[ "$(find "$B/norway-law-java/src/main/resources/laws" -name '*.json' 2>/dev/null | wc -l)" -eq 4 ] \
    && ok "clean run flushes all four per-law JSONs" \
    || bad "clean run flushes all four per-law JSONs"
[ ! -d "$B/norway-law-java/.staging" ] \
    && ok "staging dir cleaned up after flush" || bad "staging dir cleaned up after flush"
[ "$(grep -c 'GET https' "$B/run.log")" -eq 0 ] \
    && ok "clean run made no live GETs" || bad "clean run made no live GETs"

# --- Scenario C: amending law without Korttittel gets the law id through the gate ---
C="$TMP/c"
make_scratch "$C"
strip_docs "$C" "cache/2025/LTI-lov/$DOC_FALLBACK.html" \
    && ok "scenario C strip ran" || bad "scenario C strip ran"
rc=$(run_get "$C")
[ "$rc" -eq 0 ] && ok "fallback-only run exits 0" || bad "fallback-only run exits 0 (got $rc)"
grep -q '"shortName": "LOV-2025-02-07-1"' \
    "$C/norway-law-java/src/main/resources/laws/2025/$DOC_FALLBACK.json" 2>/dev/null \
    && ok "fallback shortName is the law id in the flushed per-law JSON" \
    || bad "fallback shortName is the law id in the flushed per-law JSON"
[ "$(grep -c 'GET https' "$C/run.log")" -eq 0 ] \
    && ok "fallback run made no live GETs" || bad "fallback run made no live GETs"

echo "passed: $PASS, failed: $FAIL"
[ "$FAIL" -eq 0 ]
