#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Перебудовує docs/benchmarks/index.json з усіх записів. Індекс - це те, що
# читає агент першим: серії, останній запис у кожній серії, статуси.
#
# Використання: bench_index.sh [КАТАЛОГ_ЗАПИСІВ] [ФАЙЛ_ІНДЕКСУ]
set -eu

dir=${1:-docs/benchmarks/records}
out=${2:-docs/benchmarks/index.json}

[ -d "$dir" ] || { echo "ПОМИЛКА: немає каталогу $dir" >&2; exit 2; }

if ! command -v jq >/dev/null 2>&1; then
  echo "ПОМИЛКА: для збирання індексу потрібен jq (на GitHub runner він є)" >&2
  exit 2
fi

set -- "$dir"/*.json
[ -e "$1" ] || { echo "ПОМИЛКА: у $dir немає записів" >&2; exit 2; }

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
echo "індекс: $out - записів $count, серій $series"
jq -r '.series[] | "  \(.series): \(.latest_id) [\(.latest_status)]"' "$out"
