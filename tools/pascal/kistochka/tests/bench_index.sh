#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# ğÅÒÅÂÕÄÏ×Õ¤ docs/benchmarks/index.json Ú ÕÓ¦È ÚÁĞÉÓ¦×. ¶ÎÄÅËÓ - ÃÅ ÔÅ, İÏ
# ŞÉÔÁ¤ ÁÇÅÎÔ ĞÅÒÛÉÍ: ÓÅÒ¦§, ÏÓÔÁÎÎ¦Ê ÚÁĞÉÓ Õ ËÏÖÎ¦Ê ÓÅÒ¦§, ÓÔÁÔÕÓÉ.
#
# ÷ÉËÏÒÉÓÔÁÎÎÑ: bench_index.sh [ëáôáìïç_úáğéó¶÷] [æáêì_¶îäåëóõ]
set -eu

# KOI8-U: grep Ñƒ Ğ»Ğ¾ĞºĞ°Ğ»Ñ– UTF-8 Ğ²Ğ²Ğ°Ğ¶Ğ°Ñ” ĞºĞ¸Ñ€Ğ¸Ğ»Ğ¸Ñ†Ñ Ğ´Ğ²Ñ–Ğ¹ĞºĞ¾Ğ²Ğ¸Ğ¼ Ñ‚ĞµĞºÑÑ‚Ğ¾Ğ¼
# Ñ– Ğ´Ñ€ÑƒĞºÑƒÑ” Â«binary file matchesÂ» Ğ·Ğ°Ğ¼Ñ–ÑÑ‚ÑŒ Ğ·Ğ±Ñ–Ğ³Ñƒ. C-Ğ»Ğ¾ĞºĞ°Ğ»ÑŒ Ñ†ÑŒĞ¾Ğ³Ğ¾ Ğ½Ğµ Ñ€Ğ¾Ğ±Ğ¸Ñ‚ÑŒ.
export LC_ALL=C

dir=${1:-docs/benchmarks/records}
out=${2:-docs/benchmarks/index.json}

[ -d "$dir" ] || { echo "ğïíéìëá: ÎÅÍÁ¤ ËÁÔÁÌÏÇÕ $dir" >&2; exit 2; }

if ! command -v jq >/dev/null 2>&1; then
  echo "ğïíéìëá: ÄÌÑ ÚÂÉÒÁÎÎÑ ¦ÎÄÅËÓÕ ĞÏÔÒ¦ÂÅÎ jq (ÎÁ GitHub runner ×¦Î ¤)" >&2
  exit 2
fi

set -- "$dir"/*.json
[ -e "$1" ] || { echo "ğïíéìëá: Õ $dir ÎÅÍÁ¤ ÚÁĞÉÓ¦×" >&2; exit 2; }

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
echo "¦ÎÄÅËÓ: $out - ÚÁĞÉÓ¦× $count, ÓÅÒ¦Ê $series"
jq -r '.series[] | "  \(.series): \(.latest_id) [\(.latest_status)]"' "$out"
