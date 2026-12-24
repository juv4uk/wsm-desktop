#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Validate the native FPC hardware collector's JSON and exit-code contract.
set -eu

binary="${1:-build/fpc/wsm_hwcheck}"
test -x "$binary"
tmp="$(mktemp)"
stderr_file="$(mktemp)"
trap 'rm -f "$tmp" "$stderr_file"' EXIT HUP INT TERM

set +e
"$binary" > "$tmp" 2> "$stderr_file"
status=$?
set -e

jq -e 'type == "object" and (.devices | type == "array")' "$tmp" >/dev/null || {
  echo "wsm_hwcheck did not emit an object with a devices array" >&2
  cat "$stderr_file" >&2
  exit 1
}

case "$status" in
  0)
    jq -e '.devices | length > 0' "$tmp" >/dev/null || {
      echo "exit 0 requires a non-empty PCI inventory" >&2
      exit 1
    }
    ;;
  4)
    jq -e '(.devices | length == 0) and
      (.warnings | type == "array" and
       index("no PCI devices were readable from sysfs") != null)' "$tmp" >/dev/null || {
      echo "exit 4 is reserved for an empty inventory with the explicit no-PCI warning" >&2
      exit 1
    }
    ;;
  *)
    echo "unexpected wsm_hwcheck exit code: $status" >&2
    cat "$stderr_file" >&2
    exit 1
    ;;
esac

echo "wsm_hwcheck JSON/exit contract: PASS (exit $status)"
