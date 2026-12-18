#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Перебудову╓ docs/benchmarks/index.json з ус╕х запис╕в. ╤ндекс - це те, що
# чита╓ агент першим: сер╕╖, останн╕й запис у кожн╕й сер╕╖, статуси.
#
# Використання: bench_index.sh [КАТАЛОГ_ЗАПИС╤В] [ФАЙЛ_╤НДЕКСУ]
set -eu

dir=${1:-docs/benchmarks/records}
out=${2:-docs/benchmarks/index.json}

[ -d "$dir" ] || { echo "ПОМИЛКА: нема╓ каталогу $dir" >&2; exit 2; }

if ! command -v jq >/dev/null 2>&1; then
  echo "ПОМИЛКА: для збирання ╕ндексу потр╕бен jq (на GitHub runner в╕н ╓)" >&2
  exit 2
fi

set -- "$dir"/*.json
[ -e "$1" ] || { echo "ПОМИЛКА: у $dir нема╓ запис╕в" >&2; exit 2; }

stamp=$(date -u +%Y-%m-%dT%H:%M:%SZ)

jq -s --arg stamp "$stamp" '
  sort_by(.date_utc)
  | {
      schema_version: "1",
      generated_utc: $stamp,
      record_count: length,
      series: (
        group_by(.series)
        | map({
            series: .[0].series,
            methodology_ids: ([.[].methodology_id] | unique),
            latest_id: (max_by(.date_utc) | .id),
            latest_date_utc: (max_by(.date_utc) | .date_utc),
            latest_status: (max_by(.date_utc) | .status),
            record_ids: [.[].id]
          })
        | sort_by(.series)
      ),
      records: map({
        id,
        date_utc,
        series,
        methodology_id,
        subject,
        status,
        commit,
        conclusion,
        comparable_with: (.comparability.comparable_with // [])
      })
    }
' "$@" > "$out.tmp"
mv "$out.tmp" "$out"

count=$(jq -r '.record_count' "$out")
series=$(jq -r '.series | length' "$out")
echo "╕ндекс: $out - запис╕в $count, сер╕й $series"
jq -r '.series[] | "  \(.series): \(.latest_id) [\(.latest_status)]"' "$out"
