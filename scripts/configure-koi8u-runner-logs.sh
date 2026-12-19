#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# GitHub Actions logs use UTF-8. WSM tools emit KOI8-U bytes.
# Convert only inherited runner output streams; never rewrite files or program data.
set -eu

: "${RUNNER_TEMP:?RUNNER_TEMP is required}"
: "${GITHUB_ENV:?GITHUB_ENV is required}"

filter="$RUNNER_TEMP/wsm-koi8u-log-filter.bash"
cat > "$filter" <<'BASH'
if [[ "${WSM_KOI8U_LOG_FILTER_ACTIVE:-}" != "1" ]]; then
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
printf 'BASH_ENV=%s\n' "$filter" >> "$GITHUB_ENV"
printf '%s\n' 'KOI8U_LOG_BOUNDARY_READY: runner output is decoded for GitHub Actions'
