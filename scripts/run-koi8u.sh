#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Запускає команду й пропускає її вивід через koi8u-log.sh, зберігаючи код
# виходу команди (pipe сам по собі його губить).
#
# Використання: bash scripts/run-koi8u.sh make -C tools/pascal kistochka-selftest
set -u

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
out=$(mktemp)
trap 'rm -f "$out"' EXIT

"$@" >"$out" 2>&1
status=$?
sh "$here/koi8u-log.sh" <"$out"
exit "$status"
