# THIS GIT REPO IS LARGE!

Contains ~250 MBs of data.

# Norsk Lovtidend

Dette er en kopi av alle kunngjøringer i Norsk Lovtidend. De er lastet ned fra Lovdata.no hvor Justisdepartementet gir ut nye lover og nye forskrifter.

Lovtekstene (konsolidert lov) er ikke en del av dette datasettet.

Du kan se datasettet online på [hnygard.github.io/norsk-lovtidend/](https://hnygard.github.io/norsk-lovtidend/).

Datasettet er laget i forbindelse med [Norske-postlister.no](https://norske-postlister.no/) for å lage en fullstendig liste over alle norske lover.


## Svar fra Lovdata ang fri bruk av Norsk Lovtidend

Lovdata svarte følgende 11.02.2020:

> Kunngjøringene i Norsk Lovtidend (https://lovdata.no/register/lovtidend) er offentlige dokumenter som kan benyttes fritt. Dette i motsetning til Lovdatas ajourførte regelverk. Det er en feiloppfatning at Lovdata produserer svært lite av innholdet selv og at innhold på åpne sider kan benyttes fritt. Selv om mye av arbeidet isolert sett ikke har verkshøyde, vil sammenstillingene innebære at materiellet har vern etter åndsverkloven. Kunngjøringene i Norsk Lovtidend kan dermed benyttes fritt, men ikke det ajourførte/konsoliderte regelverket.


## Oppdatere informasjon (laste ned Norsk Lovtidend)

To måter: i container (anbefalt — ingen installasjon på verten) eller direkte med PHP.

### I container (Podman eller Docker)

```sh
./run.sh                                # full oppdatering, alle år (kjører
                                        # `php -d memory_limit=512M get.php`)
./run.sh php get.php 2025               # bare ett år
./run.sh php get.php 2025 2024-06-03    # bare kunngjøringer med teksten i URL-en
./run.sh php -v                         # vilkårlig kommando i containeren
```

- Krever `podman` eller `docker` på verten, ikke PHP eller composer. `run.sh` velger podman om den finnes, ellers docker; `CONTAINER_ENGINE=docker ./run.sh` overstyrer. På SELinux-verter (Fedora/RHEL) legges `:z` på monteringen automatisk.
- Full oppdatering uten argumenter kjører `php -d memory_limit=512M get.php`: PHPs standard minnegrense (128M) er for liten for en full kjøring (den dør rundt år 1994), 512M holder. Egne kommandoer (`./run.sh php ...`) sendes gjennom uendret — legg til `-d memory_limit=...` selv ved behov.
- Første kjøring bygger imaget fra `Dockerfile` (basis-image er pinnet på tagg og digest) og kopierer composer-avhengighetene inn i `vendor/` (gitignoret).
- Repoet monteres til `/app` i containeren, så `cache/` og de genererte filene (`norsk-lovtidend.json`, CSV-ene, HTML-ene) havner i arbeidstreet, eid av din egen bruker — ingen root-eide filer. Kjøringen lager også `norway-law-java/src/main/resources/laws/<år>/` med JSON per lov (til norway-law-java); den mappa er verken commitet eller gitignoret i dag.
- Imaget bruker PHP 8.3, ikke 8.4+: den låste symfony/dom-crawler v5.4.21 bruker implisitt nullable-parametere, som PHP 8.4 deprecater, og `get.php`s feilhåndterer gjør deprecations om til fatale feil.
- Bygg imaget på nytt etter endringer i `Dockerfile` eller `composer.lock`: `podman build -t norsk-lovtidend:local .`

Merk: en delvis kjøring (med år eller filter) overskriver `norsk-lovtidend.json` og CSV/HTML-filene med bare det som ble hentet. Test mot en kopi av repoet, eller gjenopprett filene med `git checkout -- .` og kjør en full oppdatering etterpå.

### Direkte med PHP

Først må avhengigheter hentes ned:

> composer install

Følgende kommando henter ned alle år. Sider for inneværende år caches 4 dager (dokumentene 20 dager), eldre år 2000 dager. HTML, CSV og JSON vil oppdateres.

> php -d memory_limit=512M get.php

PHPs standard minnegrense (128M) er for liten for en full kjøring — den dør rundt år 1994; 512M holder. (Samme grense bruker `./run.sh` uten argumenter.)

Krever PHP 8 — 8.3 eller eldre med den låste `composer.lock` (se over).

### Hvor lang tid tar en full kjøring?

- Med cachen som følger repoet hentes bare inneværende år på nytt. 2025 hadde 2 645 kunngjøringer; et helt år er grovt 3 000–6 000 HTTP-oppslag (listesider pluss ett oppslag per kunngjøring, av og til to). Med 0,5–1 s per oppslag blir det ca. 1–2 timer. Dette er et estimat ut fra filtelling i cachen, ikke en målt full kjøring.
- Fra tom cache hentes hele historikken fra 1980: ca. 100 000 oppslag (cachen i repoet er 102 097 filer / 3,6 GB) — mange timer, grovt regnet rundt et døgn.
- Skriptet har ingen pause mellom oppslagene; høfligheten mot Lovdata ligger i cachen. Kjør derfor ikke fulle oppdateringer oftere enn nødvendig.

## TODO

- [x] Basis HTML-side for publisering på Github pages
- [x] Liste over alle lover (JSON + HTML)
- [x] Liste over alle lover og deres endringer (JSON + HTML)
