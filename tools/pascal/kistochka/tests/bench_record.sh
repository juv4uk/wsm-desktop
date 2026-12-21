#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Перетворює сирий лог виміру на машиночитний запис журналу бенчмарків.
# Записи тільки додаються: наявний ID не перезаписується.
#
# Використання:
#   bench_record.sh --series S --methodology M --workload W --label L --raw FILE [опції]
#
# Обов'язкові: --series --methodology --workload --label --raw
# Опційні:     --commit --ci-url --runner --arch --compiler --flags --reps
#              --aggregation --status --noise --out --date
set -eu

series=''; methodology=''; workload=''; label=''; raw=''
commit=''; ci_url=''; runner=''; arch='x86_64'; compiler=''; flags=''
reps=''; aggregation=''; status='ok'; noise=''; out='docs/benchmarks/records'; date=''

usage() {
  cat <<'USAGE'
bench_record.sh --series S --methodology M --workload W --label L --raw FILE
                [--commit SHA] [--ci-url URL] [--runner TEXT] [--arch ARCH]
                [--compiler TEXT] [--flags TEXT] [--reps N]
                [--aggregation TEXT] [--status ok|partial|failed|skipped|unknown]
                [--noise TEXT] [--out DIR] [--date YYYY-MM-DD]

Витягує з логу пари ключ=значення, рахує sha256 логу і пише
<out>/<date>-<series>-<label>.json. Наявний файл не перезаписує.
USAGE
}

need_value() { [ $# -ge 2 ] || { echo "ПОМИЛКА: $1 потребує значення" >&2; exit 2; }; }

while [ $# -gt 0 ]; do
  case "$1" in
    --series) need_value "$@"; series=$2; shift 2 ;;
    --methodology) need_value "$@"; methodology=$2; shift 2 ;;
    --workload) need_value "$@"; workload=$2; shift 2 ;;
    --label) need_value "$@"; label=$2; shift 2 ;;
    --raw) need_value "$@"; raw=$2; shift 2 ;;
    --commit) need_value "$@"; commit=$2; shift 2 ;;
    --ci-url) need_value "$@"; ci_url=$2; shift 2 ;;
    --runner) need_value "$@"; runner=$2; shift 2 ;;
    --arch) need_value "$@"; arch=$2; shift 2 ;;
    --compiler) need_value "$@"; compiler=$2; shift 2 ;;
    --flags) need_value "$@"; flags=$2; shift 2 ;;
    --reps) need_value "$@"; reps=$2; shift 2 ;;
    --aggregation) need_value "$@"; aggregation=$2; shift 2 ;;
    --status) need_value "$@"; status=$2; shift 2 ;;
    --noise) need_value "$@"; noise=$2; shift 2 ;;
    --out) need_value "$@"; out=$2; shift 2 ;;
    --date) need_value "$@"; date=$2; shift 2 ;;
    --help|-h) usage; exit 0 ;;
    *) echo "ПОМИЛКА: невідомий прапорець $1" >&2; usage >&2; exit 2 ;;
  esac
done

[ -n "$series" ] || { echo "ПОМИЛКА: --series обов'язковий" >&2; exit 2; }
[ -n "$methodology" ] || { echo "ПОМИЛКА: --methodology обов'язковий" >&2; exit 2; }
[ -n "$workload" ] || { echo "ПОМИЛКА: --workload обов'язковий" >&2; exit 2; }
[ -n "$label" ] || { echo "ПОМИЛКА: --label обов'язковий" >&2; exit 2; }
[ -n "$raw" ] || { echo "ПОМИЛКА: --raw обов'язковий" >&2; exit 2; }
[ -f "$raw" ] || { echo "ПОМИЛКА: немає файлу логу: $raw" >&2; exit 2; }
[ -s "$raw" ] || { echo "ПОМИЛКА: лог порожній: $raw" >&2; exit 2; }

case "$status" in ok|partial|failed|skipped|unknown) ;; *) echo "ПОМИЛКА: --status $status невідомий" >&2; exit 2 ;; esac

[ -n "$date" ] || date=$(date -u +%Y-%m-%d)
stamp=$(date -u +%Y-%m-%dT%H:%M:%SZ)

slug() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -e 's/[^a-z0-9]\+/-/g' -e 's/^-//' -e 's/-$//'; }
esc() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }

series_slug=$(slug "$series"); label_slug=$(slug "$label")
id="$date-$series_slug-$label_slug"
mkdir -p "$out"
target="$out/$id.json"
[ ! -e "$target" ] || { echo "ПОМИЛКА: запис $id вже існує ($target). Журнал додається, не переписується." >&2; exit 2; }

if command -v sha256sum >/dev/null 2>&1; then
  sha=$(sha256sum "$raw" | cut -d' ' -f1)
else
  sha=$(shasum -a 256 "$raw" | cut -d' ' -f1)
fi

# Пари ключ=значення з логу, без інтерпретації: що надрукував вимір, те й пишемо.
facts=$(grep -oE '[A-Za-z_][A-Za-z0-9_.]*=[0-9]+' "$raw" 2>/dev/null | sort -u || true)
facts_json=''
if [ -n "$facts" ]; then
  for kv in $facts; do
    key=${kv%%=*}
    val=${kv#*=}
    [ -z "$facts_json" ] || facts_json="$facts_json, "
    facts_json="$facts_json\"$key\": \"$val\""
  done
fi

# Порівнюваність рахуємо з наявних записів: та сама серія І та сама методика.
comparable=''
for f in "$out"/*.json; do
  [ -e "$f" ] || continue
  s=$(sed -n 's/.*"series": "\([^"]*\)".*/\1/p' "$f" | head -n 1)
  m=$(sed -n 's/.*"methodology_id": "\([^"]*\)".*/\1/p' "$f" | head -n 1)
  if [ "$s" = "$series" ] && [ "$m" = "$methodology" ]; then
    comparable="$comparable\"$(basename "$f" .json)\", "
  fi
done
comparable=$(printf '%s' "$comparable" | sed -e 's/, $//')

num_or_null() { case "$1" in ''|*[!0-9]*) printf 'null' ;; *) printf '%s' "$1" ;; esac; }
str_or_null() { if [ -n "$1" ]; then printf '"%s"' "$(esc "$1")"; else printf 'null'; fi; }

{
  printf '{\n'
  printf '  "schema_version": "1",\n'
  printf '  "id": "%s",\n' "$id"
  printf '  "date_utc": "%s",\n' "$stamp"
  printf '  "series": "%s",\n' "$(esc "$series")"
  printf '  "methodology_id": "%s",\n' "$(esc "$methodology")"
  printf '  "subject": "kistochka",\n'
  printf '  "status": "%s",\n' "$status"
  printf '  "commit": %s,\n' "$(str_or_null "$commit")"
  if [ -n "$ci_url" ]; then
    printf '  "ci": { "run_url": "%s", "job_id": null, "workflow": null },\n' "$(esc "$ci_url")"
  else
    printf '  "ci": null,\n'
  fi
  printf '  "environment": {\n'
  printf '    "runner": %s,\n' "$(str_or_null "$runner")"
  printf '    "arch": "%s",\n' "$(esc "$arch")"
  printf '    "os": null, "cpu": null, "virtualization": null, "frequency_pinned": null,\n'
  printf '    "notes": null\n  },\n'
  printf '  "toolchain": { "compiler": %s, "compiler_build": null, "flags": %s },\n' "$(str_or_null "$compiler")" "$(str_or_null "$flags")"
  printf '  "workload": { "name": "%s", "corpus": null, "files": null, "command": null },\n' "$(esc "$workload")"
  printf '  "params": { "repetitions": %s, "aggregation": %s, "discarded_first_run": null },\n' "$(num_or_null "$reps")" "$(str_or_null "$aggregation")"
  printf '  "results": [],\n'
  printf '  "quality": { "files_total": null, "files_accepted": null, "files_stable": null, "rejected": [], "noise": %s },\n' "$(str_or_null "$noise")"
  printf '  "comparability": { "comparable_with": [%s], "not_comparable_reason": null },\n' "$comparable"
  printf '  "raw": { "path": "%s", "sha256": "%s", "facts": { %s } },\n' "$(esc "$raw")" "$sha" "$facts_json"
  printf '  "provenance": { "reconstructed": false, "source_paths": ["%s"], "confidence": "high", "notes": null },\n' "$(esc "$raw")"
  printf '  "conclusion": null,\n'
  printf '  "next_action": null\n'
  printf '}\n'
} > "$target.tmp"
mv "$target.tmp" "$target"

echo "записано: $target"
echo "id: $id"
[ -n "$comparable" ] && echo "порівнювано з: $comparable"
[ -n "$facts_json" ] && echo "витягнуто з логу: $facts_json"
echo "Далі: заповнити results/conclusion/next_action і запустити bench_check.sh + bench_index.sh"
