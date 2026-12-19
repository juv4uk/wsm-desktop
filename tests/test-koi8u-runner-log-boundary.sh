#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
set -eu

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM

RUNNER_TEMP="$work" GITHUB_ENV="$work/github-env" \
  sh "$repo/scripts/configure-koi8u-runner-logs.sh" >/dev/null
filter="$work/wsm-koi8u-log-filter.bash"
[ "$(locale charmap)" = KOI8-U ] || {
  printf '%s\n' 'KOI8U_LOG_BOUNDARY_TEST_FAIL: runner locale is not KOI8-U' >&2
  exit 1
}
expected=$(printf '\360\322\311\327\246\324' | iconv -f KOI8-U -t UTF-8)
printf '\360\322\311\327\246\324' > "$work/expected-raw"

cat > "$work/probe.sh" <<'BASH'
#!/usr/bin/env bash
printf '\360\322\311\327\246\324\n'
raw=$(printf '\360\322\311\327\246\324')
[ "$raw" = "$(printf '\360\322\311\327\246\324')" ] || exit 1
printf '%s\n' "$raw"
printf '\360\322\311\327\246\324' > "$PROBE_RAW_FILE"
printf 'ASCII-OUTPUT\n'
bash -c 'printf "\\360\\322\\311\\327\\246\\324\\n"'
sh -c 'printf "\\360\\322\\311\\327\\246\\324\\n"'
printf '\360\322\311\327\246\324\n' >&2
exit 23
BASH
chmod +x "$work/probe.sh"

rc=0
env -u WSM_KOI8U_LOG_FILTER_ACTIVE BASH_ENV="$filter" \
  PROBE_RAW_FILE="$work/raw" bash "$work/probe.sh" \
  >"$work/stdout" 2>"$work/stderr" || rc=$?
[ "$rc" -eq 23 ] || exit 1
[ "$(LC_ALL=C grep -F -c "$expected" "$work/stdout")" -eq 4 ] || exit 1
LC_ALL=C grep -Fq 'ASCII-OUTPUT' "$work/stdout" || exit 1
LC_ALL=C grep -Fq "$expected" "$work/stderr" || exit 1
cmp -s "$work/raw" "$work/expected-raw" || exit 1

printf '%s\n' 'KOI8U_LOG_BOUNDARY_TEST_PASS: KOI8-U locale; UTF-8 logs; program data preserved'
