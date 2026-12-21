#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Межа логів раннера: локаль мусить бути UTF-8, а байти потоку - недоторкані.
#
# Тест тримає дві речі, які ламалися в KOI8-U-варіанті:
#   1. локаль раннера була KOI8-U, і `grep` в ній не бачив UTF-8-тексту;
#   2. BASH_ENV-фільтр перекодовував кожен потік із KOI8-U, тобто псував уже
#      готовий UTF-8 (подвійне кодування) і тихо переписував сирі байти
#      островів (клітинки, слоти CP437 у драйвері fp, розкладка клавіатури).
#
# Тому тест вимагає рівно протилежного: UTF-8-локаль, відсутність
# перекодувальника і побайтову незмінність обох потоків - UTF-8 і KOI8-U-острова.
set -eu

fail() {
  printf 'UTF8_LOG_BOUNDARY_TEST_FAIL: %s\n' "$1" >&2
  exit 1
}

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM

RUNNER_TEMP="$work" GITHUB_ENV="$work/github-env" \
  sh "$repo/scripts/configure-koi8u-runner-logs.sh" >/dev/null

# GitHub застосовує GITHUB_ENV до наступного кроку. Відтворюємо цю межу.
set -a
. "$work/github-env"
set +a

[ "$(locale charmap)" = UTF-8 ] || fail "active charmap is not UTF-8"
[ -n "${LC_CTYPE:-}" ] || fail "LC_CTYPE is not set"
[ "$(env -u LC_ALL -u LANG LC_CTYPE="$LC_CTYPE" locale charmap)" = UTF-8 ] \
  || fail "LC_CTYPE=$LC_CTYPE is not a UTF-8 locale"
[ "${LANG:-}" = C ] || fail "LANG is not C"
[ -z "${LC_ALL:-}" ] || fail "LC_ALL must stay unset so LC_CTYPE wins"
case "$LC_CTYPE" in
  *KOI8*|*koi8*) fail "runner still uses a KOI8-U locale: $LC_CTYPE" ;;
esac

# Перекодувальника логів більше немає: жодного BASH_ENV-фільтра і жодної
# змінної старого фільтра в GITHUB_ENV.
if grep -Eq '^(BASH_ENV|WSM_KOI8U_LOG_FILTER_ACTIVE)=' "$work/github-env"; then
  fail "GITHUB_ENV still installs a log transcoder"
fi

# «Привіт» у UTF-8 - саме ті байти, які раніше псував iconv -f KOI8-U.
printf '\320\237\321\200\320\270\320\262\321\226\321\202' > "$work/utf8-record"
printf '\360\322\311\327\246\324' > "$work/island-record"
{ cat "$work/utf8-record"; printf '\n'; } > "$work/utf8-record-line"

cat > "$work/utf8-probe.sh" <<'BASH'
#!/usr/bin/env bash
printf '\320\237\321\200\320\270\320\262\321\226\321\202\n'
raw=$(printf '\320\237\321\200\320\270\320\262\321\226\321\202')
[ "$raw" = "$(printf '\320\237\321\200\320\270\320\262\321\226\321\202')" ] || exit 1
printf '%s\n' "$raw"
printf '\320\237\321\200\320\270\320\262\321\226\321\202' > "$PROBE_RAW_FILE"
printf 'ASCII-OUTPUT\n'
bash -c 'printf "\\320\\237\\321\\200\\320\\270\\320\\262\\321\\226\\321\\202\\n"'
sh -c 'printf "\\320\\237\\321\\200\\320\\270\\320\\262\\321\\226\\321\\202\\n"'
printf '\320\237\321\200\320\270\320\262\321\226\321\202\n' >&2
exit 23
BASH
chmod +x "$work/utf8-probe.sh"

{
  printf '\320\237\321\200\320\270\320\262\321\226\321\202\n'
  printf '\320\237\321\200\320\270\320\262\321\226\321\202\n'
  printf 'ASCII-OUTPUT\n'
  printf '\320\237\321\200\320\270\320\262\321\226\321\202\n'
  printf '\320\237\321\200\320\270\320\262\321\226\321\202\n'
} > "$work/utf8-expected"

rc=0
env -u BASH_ENV -u LC_ALL PROBE_RAW_FILE="$work/raw" bash "$work/utf8-probe.sh" \
  >"$work/stdout" 2>"$work/stderr" || rc=$?
[ "$rc" -eq 23 ] || fail "probe exit code changed: $rc"

cmp -s "$work/stdout" "$work/utf8-expected" \
  || fail "UTF-8 stdout is not byte-identical (a transcoder is back?)"
count=$(LC_ALL=C grep -F -c "$(cat "$work/utf8-record")" "$work/stdout" || true)
[ "$count" -eq 4 ] || fail "expected 4 UTF-8 records, found $count"
cmp -s "$work/raw" "$work/utf8-record" \
  || fail "explicit file redirection changed UTF-8 bytes"
cmp -s "$work/stderr" "$work/utf8-record-line" \
  || fail "stderr was not preserved byte for byte"
[ -s "$work/stderr" ] || fail "stderr is empty"

# Негативний контроль: сирі байти острова проходять дослівно - жодного
# перекодування в UTF-8. І фікстур справді не-UTF-8, інакше перевірка була б
# порожньою.
cat > "$work/island-probe.sh" <<'BASH'
#!/usr/bin/env bash
printf '\360\322\311\327\246\324\n'
BASH
chmod +x "$work/island-probe.sh"
if iconv -f UTF-8 -t UTF-8 < "$work/island-record" >/dev/null 2>&1; then
  fail "island fixture is valid UTF-8; the negative control proves nothing"
fi
env -u BASH_ENV -u LC_ALL bash "$work/island-probe.sh" > "$work/island-out" 2>"$work/island-err" \
  || fail "island probe failed"
{ cat "$work/island-record"; printf '\n'; } > "$work/island-expected"
cmp -s "$work/island-out" "$work/island-expected" \
  || fail "island bytes were rewritten in the log stream"

printf '%s\n' 'UTF8_LOG_BOUNDARY_TEST_PASS: UTF-8 locale; no log transcoder; UTF-8 and island bytes preserved'
