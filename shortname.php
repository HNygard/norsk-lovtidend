<?php
const SHORT_TITLE_OVERRIDES = array(
    'LOV-2026-06-23-75' => 'Epsteinkommisjonsloven',
    'LOV-2026-06-19-63' => 'alternativdrivstoffinfrastrukturloven',
    'LOV-2026-06-12-25' => 'negativsosialkontrolloven',
);

function resolveShortName($objAnn) {
    if (isset($objAnn->korttittel)) {
        return $objAnn->korttittel;
    }
    if (isset(SHORT_TITLE_OVERRIDES[$objAnn->dato])) {
        return SHORT_TITLE_OVERRIDES[$objAnn->dato];
    }
    if (preg_match('/^Lov om endring(er)? i /u', $objAnn->title)) {
        return $objAnn->dato;
    }
    throw new Exception(
        'Korttittel missing and law is not an amending law ("Lov om endring(er) i ..."): '
        . $objAnn->dato . ' - ' . $objAnn->title
    );
}
