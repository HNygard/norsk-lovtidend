---
name: verify
description: Verify a change in norsk-lovtidend (get.php, shortname.php, the container, the data) before opening a pull request or saying it is done. Gives the commands, what counts as pass or fail, and the evidence to put in the pull request.
---

# Verify a norsk-lovtidend change

## 1. Tests

No network. Needs Podman or Docker, PHP, and a full checkout: the tests use pages in
`cache/`, so a sparse one fails.

```bash
sh tests/test-container.sh
sh tests/test-error-collection.sh
php tests/test-shortname.php
```

- **Pass:** `failed: 0` or `0 failed` at the end of each.

## 2. One year in the container

In a copy, because a one-year run overwrites the output files with that year only.
An earlier year comes from `cache/`, without fetching from Lovdata. About 10 seconds.

```bash
year=2025
copy=$(mktemp -d); mkdir "$copy/cache"
cp -r Dockerfile composer.* docker get.php run.sh shortname.php "$copy/"
cp -r "cache/$year" "$copy/cache/"
(cd "$copy" && ./run.sh php -d memory_limit=512M get.php "$year") > "$copy/run.log" 2>&1; echo "exit $?"
grep -c ' - GET ' "$copy/run.log"
python3 .claude/skills/verify/check-year.py "$copy/norsk-lovtidend.json" norsk-lovtidend.json
```

`Dockerfile`, `docker/` or `composer.lock` changed: build first, with
`podman build -t norsk-lovtidend:local .`, or `run.sh` uses the old image.

- **Pass:** `exit 0`, `0` fetches, and `same as committed`. When the output should
  change: `DIFFERENT`, and you have read what differs.
- **Use 2019, 2022 or 2025.** A one-year run stops on text it does not know, where a
  full run goes on. 1985, 1999, 2010 and 2024 therefore end with `exit 3` and an
  `ERROR REPORT` without any change from you.
- More than 0 fetches: stop. Lovdata is fetched only in a planned update
  (`README.md`), never to test.

Then remove the copy: `rm -r "$copy"`.

## 3. New data

- `git diff --stat` touches only the years you updated, and no page got much smaller.
- The number of announcements per year is the same as Lovdata's list says, or higher
  than before.

## In the pull request

A "Verified" section: the three test results, the year you ran with its exit code,
fetches and comparison, and for new data the announcements per year before and after.
