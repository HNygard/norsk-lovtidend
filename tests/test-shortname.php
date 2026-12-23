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
$threw = false;
try {
    resolveShortName($a);
} catch (Exception $e) {
    $threw = true;
}
ok('non-amending law without Korttittel still fails loudly', $threw);

echo "$pass passed, $fail failed\n";
exit($fail ? 1 : 0);
