#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Перев╕ря╓ записи журналу бенчмарк╕в: обов'язков╕ поля, формат, узгоджен╕сть
# якост╕ та посилань пор╕внюваност╕. Не ╓ regression gate - це перев╕рка
# самого журналу, а не швидкост╕ коду.
#
# Використання: bench_check.sh [КАТАЛОГ_ЗАПИС╤В]
# Вих╕д: 0 - усе гаразд, 1 - ╓ помилки, 2 - нема╓ чого перев╕ряти.
set -eu

# KOI8-U: grep я┐ п╩п╬п╨п╟п╩я√ UTF-8 п╡п╡п╟п╤п╟я■ п╨п╦я─п╦п╩п╦я├я▌ п╢п╡я√п╧п╨п╬п╡п╦п╪ я┌п╣п╨я│я┌п╬п╪
# я√ п╢я─я┐п╨я┐я■ б╚binary file matchesб╩ п╥п╟п╪я√я│я┌я▄ п╥п╠я√пЁя┐. C-п╩п╬п╨п╟п╩я▄ я├я▄п╬пЁп╬ п╫п╣ я─п╬п╠п╦я┌я▄.
export LC_ALL=C

dir=${1:-docs/benchmarks/records}
[ -d "$dir" ] || { echo "ПОМИЛКА: нема╓ каталогу $dir" >&2; exit 2; }

errors=0
warnings=0
records=0

say_err() { echo "ПОМИЛКА $1: $2" >&2; errors=$((errors + 1)); }
say_warn() { echo "УВАГА $1: $2" >&2; warnings=$((warnings + 1)); }

# Таблиця id -> series|methodology для перев╕рки посилань.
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

[ "$records" -gt 0 ] || { echo "ПОМИЛКА: у $dir нема╓ запис╕в" >&2; exit 2; }

have_jq=0
if command -v jq >/dev/null 2>&1; then have_jq=1; else
  echo "УВАГА: jq не знайдено - викону╓ться лише базова перев╕рка пол╕в" >&2
fi

for f in "$dir"/*.json; do
  [ -e "$f" ] || continue
  id=$(basename "$f" .json)

  if [ "$have_jq" = 1 ]; then
    if ! jq -e . "$f" >/dev/null 2>&1; then
      say_err "$id" "не вал╕дний JSON"
      continue
    fi

    for key in schema_version id date_utc series methodology_id subject status environment params results comparability raw provenance; do
      if [ "$(jq -r --arg k "$key" 'has($k)' "$f")" != "true" ]; then
        say_err "$id" "нема╓ обов'язкового поля $key"
      fi
    done

    [ "$(jq -r '.schema_version' "$f")" = "1" ] || say_err "$id" "schema_version ма╓ бути \"1\""
    [ "$(jq -r '.id' "$f")" = "$id" ] || say_err "$id" "поле id не зб╕га╓ться з ╕менем файлу"

    case "$(jq -r '.status' "$f")" in
      ok|partial|failed|skipped|unknown) ;;
      *) say_err "$id" "status ма╓ бути ok|partial|failed|skipped|unknown" ;;
    esac

    sha=$(jq -r '.raw.sha256 // ""' "$f")
    case "$sha" in
      [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]*) [ ${#sha} -eq 64 ] || say_err "$id" "raw.sha256 ма╓ бути 64 hex-символи" ;;
      *) say_err "$id" "нема╓ вал╕дного raw.sha256" ;;
    esac

    # unknown не см╕╓ бути нулем: значення з╕ станом unknown мусить бути null.
    bad=$(jq -r '[.results[]? | select(.state == "unknown" and .value != null)] | length' "$f")
    [ "$bad" = "0" ] || say_err "$id" "$bad результат(╕в) з╕ state=unknown мають непорожн╓ value (unknown - це не нуль)"

    # В╕дмови мусять бути назван╕, якщо прийнято менше, н╕ж усього.
    tot=$(jq -r '.quality.files_total // 0' "$f")
    acc=$(jq -r '.quality.files_accepted // 0' "$f")
    rej=$(jq -r '(.quality.rejected // []) | length' "$f")
    if [ "$tot" -gt 0 ] && [ "$acc" -gt 0 ] && [ "$acc" -lt "$tot" ] && [ "$rej" = "0" ]; then
      say_warn "$id" "accepted $acc з $tot, але rejected порожн╕й - назви в╕дмов загублено"
    fi

    # Посилання пор╕внюваност╕: запис мусить ╕снувати й мати ту саму сер╕ю+методику.
    refs=$(jq -r '.comparability.comparable_with[]?' "$f")
    for ref in $refs; do
      line=$(grep -m1 "^$ref " "$table" || true)
      if [ -z "$line" ]; then
        say_err "$id" "comparable_with посила╓ться на нев╕домий запис $ref"
      else
        rs=$(printf '%s' "$line" | cut -d' ' -f2); rmeth=$(printf '%s' "$line" | cut -d' ' -f3)
        s=$(jq -r '.series' "$f"); m=$(jq -r '.methodology_id' "$f")
        if [ "$rs" != "$s" ] || [ "$rmeth" != "$m" ]; then
          say_err "$id" "$ref ма╓ ╕ншу сер╕ю/методику ($rs/$rmeth проти $s/$m) - пор╕вняння заборонене"
        fi
      fi
    done
  else
    for key in '"schema_version"' '"id"' '"series"' '"methodology_id"' '"results"' '"comparability"' '"raw"' '"provenance"'; do
      grep -q "$key" "$f" || say_err "$id" "нема╓ поля $key"
    done
  fi
done

# ╤ндекс мусить перел╕чувати вс╕ записи, якщо в╕н ╕сну╓.
index="$(dirname "$dir")/index.json"
if [ -f "$index" ] && [ "$have_jq" = 1 ]; then
  for f in "$dir"/*.json; do
    [ -e "$f" ] || continue
    id=$(basename "$f" .json)
    if [ "$(jq -r --arg i "$id" '[.records[]? | select(.id == $i)] | length' "$index")" = "0" ]; then
      say_err "index.json" "не м╕стить запис $id - перебудуй: bench_index.sh"
    fi
  done
fi

echo "перев╕рено запис╕в: $records; помилок: $errors; попереджень: $warnings"
[ "$errors" -eq 0 ] || exit 1
exit 0
