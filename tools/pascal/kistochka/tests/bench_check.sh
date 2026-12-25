#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Перевіряє записи журналу бенчмарків: обов'язкові поля, формат, узгодженість
# якості та посилань порівнюваності. Не є regression gate - це перевірка
# самого журналу, а не швидкості коду.
#
# Використання: bench_check.sh [КАТАЛОГ_ЗАПИСІВ]
# Вихід: 0 - усе гаразд, 1 - є помилки, 2 - немає чого перевіряти.
set -eu

dir=${1:-docs/benchmarks/records}
[ -d "$dir" ] || { echo "ПОМИЛКА: немає каталогу $dir" >&2; exit 2; }

errors=0
warnings=0
records=0

say_err() { echo "ПОМИЛКА $1: $2" >&2; errors=$((errors + 1)); }
say_warn() { echo "УВАГА $1: $2" >&2; warnings=$((warnings + 1)); }

# Таблиця id -> series|methodology для перевірки посилань.
table=$(mktemp)
trap 'rm -f "$table"' EXIT

for f in "$dir"/*.json; do
  [ -e "$f" ] || continue
  records=$((records + 1))
  base=$(basename "$f" .json)
  s=$(sed -n 's/.*"series": "\([^"]*\)".*/\1/p' "$f" | head -n 1)
  m=$(sed -n 's/.*"methodology_id": "\([^"]*\)".*/\1/p' "$f" | head -n 1)
  printf '%s %s %s\n' "$base" "$s" "$m" >> "$table"
done

[ "$records" -gt 0 ] || { echo "ПОМИЛКА: у $dir немає записів" >&2; exit 2; }

have_jq=0
if command -v jq >/dev/null 2>&1; then have_jq=1; else
  echo "УВАГА: jq не знайдено - виконується лише базова перевірка полів" >&2
fi

for f in "$dir"/*.json; do
  [ -e "$f" ] || continue
  id=$(basename "$f" .json)

  if [ "$have_jq" = 1 ]; then
    if ! jq -e . "$f" >/dev/null 2>&1; then
      say_err "$id" "не валідний JSON"
      continue
    fi

    for key in schema_version id date_utc series methodology_id subject status environment params results comparability raw provenance; do
      if [ "$(jq -r --arg k "$key" 'has($k)' "$f")" != "true" ]; then
        say_err "$id" "немає обов'язкового поля $key"
      fi
    done

    [ "$(jq -r '.schema_version' "$f")" = "1" ] || say_err "$id" "schema_version має бути \"1\""
    [ "$(jq -r '.id' "$f")" = "$id" ] || say_err "$id" "поле id не збігається з іменем файлу"

    case "$(jq -r '.status' "$f")" in
      ok|partial|failed|skipped|unknown) ;;
      *) say_err "$id" "status має бути ok|partial|failed|skipped|unknown" ;;
    esac

    sha=$(jq -r '.raw.sha256 // ""' "$f")
    case "$sha" in
      [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]*) [ ${#sha} -eq 64 ] || say_err "$id" "raw.sha256 має бути 64 hex-символи" ;;
      *) say_err "$id" "немає валідного raw.sha256" ;;
    esac

    # unknown не сміє бути нулем: значення зі станом unknown мусить бути null.
    bad=$(jq -r '[.results[]? | select(.state == "unknown" and .value != null)] | length' "$f")
    [ "$bad" = "0" ] || say_err "$id" "$bad результат(ів) зі state=unknown мають непорожнє value (unknown - це не нуль)"

    # Відмови мусять бути названі, якщо прийнято менше, ніж усього.
    tot=$(jq -r '.quality.files_total // 0' "$f")
    acc=$(jq -r '.quality.files_accepted // 0' "$f")
    rej=$(jq -r '(.quality.rejected // []) | length' "$f")
    if [ "$tot" -gt 0 ] && [ "$acc" -gt 0 ] && [ "$acc" -lt "$tot" ] && [ "$rej" = "0" ]; then
      say_warn "$id" "accepted $acc з $tot, але rejected порожній - назви відмов загублено"
    fi

    # Посилання порівнюваності: запис мусить існувати й мати ту саму серію+методику.
    refs=$(jq -r '.comparability.comparable_with[]?' "$f")
    for ref in $refs; do
      line=$(grep -m1 "^$ref " "$table" || true)
      if [ -z "$line" ]; then
        say_err "$id" "comparable_with посилається на невідомий запис $ref"
      else
        rs=$(printf '%s' "$line" | cut -d' ' -f2); rmeth=$(printf '%s' "$line" | cut -d' ' -f3)
        s=$(jq -r '.series' "$f"); m=$(jq -r '.methodology_id' "$f")
        if [ "$rs" != "$s" ] || [ "$rmeth" != "$m" ]; then
          say_err "$id" "$ref має іншу серію/методику ($rs/$rmeth проти $s/$m) - порівняння заборонене"
        fi
      fi
    done
  else
    for key in '"schema_version"' '"id"' '"series"' '"methodology_id"' '"results"' '"comparability"' '"raw"' '"provenance"'; do
      grep -q "$key" "$f" || say_err "$id" "немає поля $key"
    done
  fi
done

# Індекс мусить перелічувати всі записи, якщо він існує.
index="$(dirname "$dir")/index.json"
if [ -f "$index" ] && [ "$have_jq" = 1 ]; then
  for f in "$dir"/*.json; do
    [ -e "$f" ] || continue
    id=$(basename "$f" .json)
    if [ "$(jq -r --arg i "$id" '[.records[]? | select(.id == $i)] | length' "$index")" = "0" ]; then
      say_err "index.json" "не містить запис $id - перебудуй: bench_index.sh"
    fi
  done
fi

echo "перевірено записів: $records; помилок: $errors; попереджень: $warnings"
[ "$errors" -eq 0 ] || exit 1
exit 0
