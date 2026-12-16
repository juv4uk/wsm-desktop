#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Syntax-check the native shell entry points used by GitHub Actions runners.
set -eu
root="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$root"

command -v bash >/dev/null 2>&1 || {
  echo "check-native-shell-syntax: bash is required" >&2
  exit 1
}
command -v sh >/dev/null 2>&1 || {
  echo "check-native-shell-syntax: POSIX sh is required" >&2
  exit 1
}

bash -n scripts/capture-fpc-trunk-cache-manifest.sh
bash -n scripts/wasi-smoke.sh
sh -n scripts/check-channel-auth.sh
sh -n scripts/test-h170-free-package-manifest.sh
sh -n tests/test-wsm-hwcheck-json.sh

echo "check-native-shell-syntax: PASS"
