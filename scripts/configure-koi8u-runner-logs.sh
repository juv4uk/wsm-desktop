#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Keep one runner text locale: KOI8-U for WSM output, UTF-8 only for Actions logs.
# The final log conversion is safe only after producers inherit the same locale.
set -eu

: "\${RUNNER_TEMP:?RUNNER_TEMP is required}"
: "\${GITHUB_ENV:?GITHUB_ENV is required}"

command -v iconv >/dev/null 2>&1 || {
  printf '%s\n' 'KOI8U_LOG_BOUNDARY_FAIL: iconv is missing' >&2
  exit 127
}

charmap_file=/usr/share/i18n/charmaps/KOI8-U
if ! command -v localedef >/dev/null 2>&1 \
  || [ ! -r /usr/share/i18n/locales/uk_UA ] \
  || { [ ! -r "$charmap_file.gz" ] && [ ! -r "$charmap_file" ]; }; then
  log="$RUNNER_TEMP/apt-drop-microsoft.log"
  if scripts/apt-drop-microsoft.sh >"$log" 2>&1; then
    iconv -f KOI8-U -t UTF-8 <"$log"
  else
    rc=$?
    iconv -f KOI8-U -t UTF-8 <"$log" >&2 || cat "$log" >&2
    exit "$rc"
  fi
  sudo apt-get update -qq
  sudo apt-get install -y -qq --no-install-recommends locales
fi

command -v localedef >/dev/null 2>&1 || {
  printf '%s\n' 'KOI8U_LOG_BOUNDARY_FAIL: localedef is missing' >&2
  exit 127
}
[ -r /usr/share/i18n/locales/uk_UA ] || {
  printf '%s\n' 'KOI8U_LOG_BOUNDARY_FAIL: locale source uk_UA is missing' >&2
  exit 1
}
[ -r "$charmap_file.gz" ] || [ -r "$charmap_file" ] || {
  printf '%s\n' 'KOI8U_LOG_BOUNDARY_FAIL: KOI8-U charmap is missing' >&2
  exit 1
}

current_charmap=$(LC_ALL= LC_CTYPE=uk_UA.KOI8-U LANG=C locale charmap 2>/dev/null || true)
if [ "$current_charmap" != KOI8-U ]; then
  sudo localedef -i uk_UA -f KOI8-U uk_UA.KOI8-U
fi

unset LC_ALL
export LANG=C
export LC_CTYPE=uk_UA.KOI8-U
charmap=$(locale charmap)
[ "$charmap" = KOI8-U ] || {
  printf 'KOI8U_LOG_BOUNDARY_FAIL: expected KOI8-U charmap, got %s\n' "$charmap" >&2
  exit 1
}

probe="$RUNNER_TEMP/koi8u-locale-probe.bin"
display="$RUNNER_TEMP/koi8u-locale-probe.utf8"
printf '\360\322\311\327\246\324' > "$probe"
iconv -f KOI8-U -t UTF-8 < "$probe" > "$display"
iconv -f UTF-8 -t KOI8-U < "$display" | cmp -s - "$probe" || {
  printf '%s\n' 'KOI8U_LOG_BOUNDARY_FAIL: locale/iconv round trip failed' >&2
  exit 1
}

filter="$RUNNER_TEMP/wsm-koi8u-log-filter.bash"
cat > "$filter" <<'BASH'
if [[ "\${WSM_KOI8U_LOG_FILTER_ACTIVE:-}" != "1" ]]; then
  command -v iconv >/dev/null 2>&1 || {
    printf '%s\n' 'KOI8U_LOG_BOUNDARY_FAIL: iconv is missing' >&2
    exit 127
  }
  export WSM_KOI8U_LOG_FILTER_ACTIVE=1
  exec > >(iconv -f KOI8-U -t UTF-8)
  exec 2> >(iconv -f KOI8-U -t UTF-8 >&2)
fi
BASH
chmod 600 "$filter"

{
  printf '%s\n' 'LC_ALL='
  printf '%s\n' 'LANG=C'
  printf '%s\n' 'LC_CTYPE=uk_UA.KOI8-U'
  printf 'BASH_ENV=%s\n' "$filter"
} >> "$GITHUB_ENV"

printf '%s\n' 'KOI8U_LOG_BOUNDARY_READY: LC_CTYPE=KOI8-U; GitHub log output=UTF-8'
