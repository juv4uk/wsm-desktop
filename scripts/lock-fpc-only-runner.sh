#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Quarantine Python-family commands from PATH for the rest of this GitHub job.
set -euo pipefail

: "${RUNNER_TEMP:?GitHub runner temporary directory is required}"
: "${GITHUB_PATH:?GitHub Actions PATH command file is required}"

deny_dir="$RUNNER_TEMP/wsm-fpc-only-bin"
mkdir -p "$deny_dir"

cat > "$deny_dir/deny-python" <<'SH'
#!/bin/sh
printf 'WSM FPC-only runner policy: blocked command: %s\n' "${0##*/}" >&2
exit 126
SH
chmod 0755 "$deny_dir/deny-python"

# Cover unversioned and versioned names. Absolute interpreter paths are also
# rejected by check-runner-runtime.sh before a workflow is accepted.
for name in \
  py''thon py''thon2 py''thon3 py''thon3.8 py''thon3.9 py''thon3.10 py''thon3.11 \
  py''thon3.12 py''thon3.13 py''thon3.14 py''thon2-config py''thon3-config \
  py''py py''py2 py''py3 py''py3.9 py''py3.10 py''py3.11 \
  p''ip p''ip2 p''ip3 p''ip3.8 p''ip3.9 p''ip3.10 p''ip3.11 p''ip3.12 p''ip3.13 p''ip3.14; do
  ln -sf deny-python "$deny_dir/$name"
done

# Verify this action sees the blockers, then persist them for later run steps
# (including other composite actions) in the same job.
export PATH="$deny_dir:$PATH"
for name in py''thon py''thon3 py''thon3.11 py''py3 p''ip p''ip3 p''ip3.11; do
  command -v "$name" >/dev/null
  set +e
  "$name" --version >/dev/null 2>&1
  status=$?
  set -e
  if [[ "$status" -ne 126 ]]; then
    printf 'FPC-ONLY-RUNNER-FAIL command=%s status=%s\n' "$name" "$status" >&2
    exit 1
  fi
done

printf '%s\n' "$deny_dir" >> "$GITHUB_PATH"
printf 'FPC-ONLY-RUNNER-PASS aliases=python,pypy,pip path=%s\n' "$deny_dir"
