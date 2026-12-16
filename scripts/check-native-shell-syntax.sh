#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Syntax-check the native shell entry points used by WSM runner workflows.
set -eu
root="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$root"
command -v bash >/dev/null 2>&1
command -v jq >/dev/null 2>&1
bash -n scripts/wasi-smoke.sh
sh -n scripts/check-channel-auth.sh
sh -n scripts/test-h170-free-package-manifest.sh
sh -n tests/test-wsm-hwcheck-json.sh
sh -n tests/test-channel-auth.sh
sh -n tests/test-wasi-smoke.sh
echo "check-native-shell-syntax: PASS"
