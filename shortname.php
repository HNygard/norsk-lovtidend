<?php
function resolveShortName($objAnn) {
    if (isset($objAnn->korttittel)) {
        return $objAnn->korttittel;
    }
    if (preg_match('/^Lov om endring(er)? i /u', $objAnn->title)) {
        return $objAnn->dato;
    }
    throw new Exception(
        'Korttittel missing and law is not an amending law ("Lov om endring(er) i ..."): '
        . $objAnn->dato . ' - ' . $objAnn->title
    );
}
