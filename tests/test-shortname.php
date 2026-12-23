<?php
require __DIR__ . '/../shortname.php';

$pass = 0;
$fail = 0;
function ok($label, $cond) {
    global $pass, $fail;
    if ($cond) { $pass++; echo "ok   - $label\n"; }
    else { $fail++; echo "FAIL - $label\n"; }
}

function law($dato, $title, $korttittel = null) {
    $a = new stdClass();
    $a->dato = $dato;
    $a->title = $title;
    if ($korttittel !== null) {
        $a->korttittel = $korttittel;
    }
    return $a;
}

$a = law('LOV-2026-06-23-76', 'Lov om endringer i støtteprosessloven (registreringsplikt)', 'Endringslov til støtteprosessloven');
ok('law with Korttittel keeps its Korttittel', resolveShortName($a) === 'Endringslov til støtteprosessloven');

$a = law('LOV-2026-06-23-76', 'Lov om endringer i støtteprosessloven (registreringsplikt)');
ok('amending law ("Lov om endringer i ...") without Korttittel gets the law id', resolveShortName($a) === 'LOV-2026-06-23-76');

$a = law('LOV-2026-01-15-3', 'Lov om endring i forvaltningsloven');
ok('amending law (singular "Lov om endring i ...") without Korttittel gets the law id', resolveShortName($a) === 'LOV-2026-01-15-3');

$a = law('LOV-2026-06-23-75', 'Lov om den uavhengige granskingskommisjonen oppnevnt av Stortinget for å undersøke forhold som har blitt aktualisert gjennom offentliggjøringen av Epstein-dokumentene');
$got = null;
try {
    $got = resolveShortName($a);
} catch (Exception $e) {
    $got = 'EXCEPTION: ' . $e->getMessage();
}
ok('LOV-2026-06-23-75 gets its hard-coded short title', $got === 'Epsteinkommisjonsloven');

$a = law('LOV-2026-06-19-63', 'Lov om infrastruktur for alternativt drivstoff');
$got = null;
try {
    $got = resolveShortName($a);
} catch (Exception $e) {
    $got = 'EXCEPTION: ' . $e->getMessage();
}
ok('LOV-2026-06-19-63 gets its hard-coded short title', $got === 'alternativdrivstoffinfrastrukturloven');

$a = law('LOV-2026-06-12-25', 'Lov om særskilt innsats mot negativ sosial kontroll og æresmotivert vold');
$got = null;
try {
    $got = resolveShortName($a);
} catch (Exception $e) {
    $got = 'EXCEPTION: ' . $e->getMessage();
}
ok('LOV-2026-06-12-25 gets its hard-coded short title', $got === 'negativsosialkontrolloven');

$a = law('LOV-2026-06-23-75', 'Lov om den uavhengige granskingskommisjonen oppnevnt av Stortinget for å undersøke forhold som har blitt aktualisert gjennom offentliggjøringen av Epstein-dokumentene', 'Korttittel fra Lovdata');
ok('a present Korttittel wins over the per-law override', resolveShortName($a) === 'Korttittel fra Lovdata');

$a = law('LOV-2026-02-10-5', 'Lov om styrking av demokratisk beredskap');
$threw = false;
try {
    resolveShortName($a);
} catch (Exception $e) {
    $threw = true;
}
ok('non-amending law without Korttittel and without override still fails loudly', $threw);

echo "$pass passed, $fail failed\n";
exit($fail ? 1 : 0);
