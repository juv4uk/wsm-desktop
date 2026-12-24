#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL

# SPDX-License-Identifier: LicenseRef-VOLNOSTI

# Makefile запускає сценарій через POSIX sh. Якщо доступний Bash, один раз
# перезапустимося в ньому, щоб брати EPOCHREALTIME без запуску date.
if [ -z "${BASH_VERSION:-}" ] && command -v bash >/dev/null 2>&1; then
  exec bash "$0" "$@"
fi
# Корпусний вимір Кісточки. Не є перевіркою коректності: відмови
# друкуються окремо, а exit status залишається успішним для CI-звіту.
#
# На кожен файл міряємо два режими:
#   розбір - `kistochka ФАЙЛ` (драйвер лише розбирає й виходить 0);
#   повний - `kistochka -o ВИХІД ФАЙЛ` (розбір плюс кодогенерація). Для
#            файлів-модулів драйвер відмовляє ("це не програма"), тому їхній
#            повний прогін іде через пробну програму `uses <модуль>`: інакше
#            мірявся б не кодогенератор, а сама відмова драйвера.
# Окремого числа "вартість кодогенерації" поки не друкуємо: поки більшість
# файлів ядра відмовляє в кодогенерації, різниця мірила б шлях до відмови,
# а не саму кодогенерацію. Коли покриття виросте, різницю можна буде
# читати як є.
#
# Використання: corpus_bench.sh КІСТОЧКА КАТАЛОГ [ПОВТОРІВ]
set -eu

kistochka=${1:-}
corpus=${2:-}
runs=${3:-5}

case "$runs" in
  ''|*[!0-9]*|0)
    echo "ПОМИЛКА: кількість повторів має бути додатним цілим числом: $runs" >&2
    exit 2
    ;;
esac

if [ -z "$kistochka" ] || [ ! -x "$kistochka" ]; then
  echo "SKIP: немає зібраної Кісточки ($kistochka)"
  exit 0
fi
if [ -z "$corpus" ] || [ ! -d "$corpus" ]; then
  echo "SKIP: немає каталогу корпусу ($corpus)"
  exit 0
fi

# Вбудований EPOCHREALTIME прибирає два fork/exec на кожен зразок. Шість
# десяткових цифр дають мікросекундну роздільність; число лишається в наносекундах,
# тому сортування, медіани й наявні споживачі не потребують змін.
# KISTOCHKA_BENCH_FORCE_DATE=1 — перемикач самотесту для обох запасних шляхів.

BENCH_CLOCK_SOURCE=unknown
BENCH_CLOCK_RESOLUTION=unknown
BENCH_NOW_NS=
now_ns() {
  if [ "${KISTOCHKA_BENCH_FORCE_DATE:-0}" != 1 ] &&
     [ -n "${BASH_VERSION:-}" ]; then
    stamp=${EPOCHREALTIME:-}
    case "$stamp" in
      *.*)
        seconds=${stamp%%.*}
        micros=${stamp#*.}
        case "$seconds" in
          ''|*[!0-9]*) ;;
          *)
            case "$micros" in
              [0-9][0-9][0-9][0-9][0-9][0-9])
                BENCH_CLOCK_SOURCE=bash-epochrealtime
                BENCH_CLOCK_RESOLUTION=us
                BENCH_NOW_NS=${seconds}${micros}000
                return 0
                ;;
            esac
            ;;
        esac
        ;;
    esac
  fi

  # На CI GNU date зазвичай повертає наносекунди. Запасні мілісекундний і
  # секундний шляхи явні; їхню фактичну роздільність записуємо в результат.
  stamp=$(date +%s%N 2>/dev/null || true)
  case "$stamp" in
    ''|*N*|*[!0-9]*)
      stamp=$(date +%s%3N 2>/dev/null || true)
      case "$stamp" in
        ''|*N*|*[!0-9]*)
          stamp=$(date +%s 2>/dev/null || true)
          case "$stamp" in
            ''|*[!0-9]*)
              echo "ПОМИЛКА: немає доступного годинника для корпусного виміру" >&2
              return 1
              ;;
            *)
              BENCH_CLOCK_SOURCE=epoch-seconds
              BENCH_CLOCK_RESOLUTION=s
              BENCH_NOW_NS=${stamp}000000000
              ;;
          esac
          ;;
        *)
          BENCH_CLOCK_SOURCE=gnu-date-ms
          BENCH_CLOCK_RESOLUTION=ms
          BENCH_NOW_NS=${stamp}000000
          ;;
      esac
      ;;
    *)
      BENCH_CLOCK_SOURCE=gnu-date-ns
      BENCH_CLOCK_RESOLUTION=ns
      BENCH_NOW_NS=$stamp
      ;;
  esac
}

format_ms() {
  value=$1
  whole=$((value / 1000000))
  fraction=$(((value % 1000000) / 1000))
  printf '%d.%03d' "$whole" "$fraction"
}

median() {
  # Отримує відсортований файл чисел і повертає медіану в наносекундах.
  count=$(wc -l < "$1" | tr -d ' ')
  lower=$(( (count + 1) / 2 ))
  upper=$(( (count + 2) / 2 ))
  a=$(sed -n "${lower}p" "$1")
  b=$(sed -n "${upper}p" "$1")
  echo $(( (a + b) / 2 ))
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM

files=0
accepted=0
stable=0
total_median_ns=0
clock_source=unknown
clock_resolution=unknown
full_accepted=0
full_stable=0
full_total_median_ns=0
full_units=0
# Шлях -o, свіжість якого перевіряє measure; порожній = перевіряти нічого.
measure_artifact=

# is_valid_elf ШЛЯХ
# Свіжий артефакт кодогенерації мусить бути справжнім ELF64 x86_64, а не
# залишком попередньої спроби: код виходу 0 сам собою нічого не доводить.
is_valid_elf() {
  path=$1
  [ -s "$path" ] || return 1
  size=$(wc -c < "$path" | tr -d ' ')
  [ "$size" -ge 64 ] || return 1
  magic=$(od -An -tx1 -N4 "$path" 2>/dev/null | tr -d ' \n')
  [ "$magic" = "7f454c46" ] || return 1
  klass=$(od -An -tu1 -j4 -N1 "$path" 2>/dev/null | tr -d ' \n')
  [ "$klass" = "2" ] || return 1
  data=$(od -An -tu1 -j5 -N1 "$path" 2>/dev/null | tr -d ' \n')
  [ "$data" = "1" ] || return 1
  ident_version=$(od -An -tu1 -j6 -N1 "$path" 2>/dev/null | tr -d ' \n')
  [ "$ident_version" = "1" ] || return 1
  machine=$(od -An -tu2 -j18 -N2 "$path" 2>/dev/null | tr -d ' \n')
  [ "$machine" = "62" ] || return 1
  version=$(od -An -tu4 -j20 -N4 "$path" 2>/dev/null | tr -d ' \n')
  [ "$version" = "1" ] || return 1
  header_size=$(od -An -tu2 -j52 -N2 "$path" 2>/dev/null | tr -d ' \n')
  [ "$header_size" = "64" ] || return 1
  return 0
}

# measure ПРЕФІКС КОМАНДА...
# Виконує команду $runs разів, збирає зразки в $work/ПРЕФІКС.samples і
# друкує "медіана мінімум максимум успіхів відмов". Першу відмову
# зберігає в $work/ПРЕФІКС.failure разом із назвою файла з $name.
measure() {
  prefix=$1
  shift
  : > "$work/$prefix.samples"
  ok=0
  failed=0
  i=0
  measure_clock_source=unknown
  measure_clock_resolution=unknown
  while [ "$i" -lt "$runs" ]; do
    if [ -n "$measure_artifact" ]; then
      rm -f "$measure_artifact"
    fi
    now_ns || return 1
    start=$BENCH_NOW_NS
    start_clock_source=$BENCH_CLOCK_SOURCE
    start_clock_resolution=$BENCH_CLOCK_RESOLUTION
    status=0
    "$@" >"$work/$prefix.out" 2>&1 || status=$?
    now_ns || return 1
    end=$BENCH_NOW_NS
    if [ "$start_clock_source" = "$BENCH_CLOCK_SOURCE" ] &&
       [ "$start_clock_resolution" = "$BENCH_CLOCK_RESOLUTION" ]; then
      sample_clock_source=$BENCH_CLOCK_SOURCE
      sample_clock_resolution=$BENCH_CLOCK_RESOLUTION
    else
      sample_clock_source=mixed
      sample_clock_resolution=varies
    fi
    if [ "$measure_clock_source" = unknown ]; then
      measure_clock_source=$sample_clock_source
      measure_clock_resolution=$sample_clock_resolution
    elif [ "$measure_clock_source" != "$sample_clock_source" ] ||
         [ "$measure_clock_resolution" != "$sample_clock_resolution" ]; then
      measure_clock_source=mixed
      measure_clock_resolution=varies
    fi
    if [ "$status" -eq 0 ] && { [ -z "$measure_artifact" ] || is_valid_elf "$measure_artifact"; }; then
      ok=$((ok + 1))
    else
      failed=$((failed + 1))
      if [ ! -s "$work/$prefix.failure" ]; then
        {
          echo "$name (спроба $((i + 1))/$runs)"
          if [ "$status" -eq 0 ]; then
            echo "драйвер повернув 0, але свіжого ELF64 немає: $measure_artifact"
          fi
          sed -n '1,5p' "$work/$prefix.out"
        } > "$work/$prefix.failure"
      fi
    fi
    elapsed=$((end - start))
    [ "$elapsed" -ge 0 ] || elapsed=0
    echo "$elapsed" >> "$work/$prefix.samples"
    i=$((i + 1))
  done
  sort -n "$work/$prefix.samples" > "$work/$prefix.sorted"
  med=$(median "$work/$prefix.sorted")
  min=$(sed -n '1p' "$work/$prefix.sorted")
  max=$(sed -n "${runs}p" "$work/$prefix.sorted")
  printf '%s %s %s %s %s %s %s\n' "$med" "$min" "$max" "$ok" "$failed" "$measure_clock_source" "$measure_clock_resolution"
}

for source in "$corpus"/*.pas; do
  [ -f "$source" ] || continue
  files=$((files + 1))
  name=$(basename "$source")

  parse_result=$(measure parse "$kistochka" "$source") || exit 2
  set -- $parse_result
  parse_med=$1
  parse_min=$2
  parse_max=$3
  parse_ok=$4
  parse_failed=$5
  parse_clock_source=$6
  parse_clock_resolution=$7
  if [ "$clock_source" = unknown ]; then
    clock_source=$parse_clock_source
    clock_resolution=$parse_clock_resolution
  elif [ "$clock_source" != "$parse_clock_source" ] ||
       [ "$clock_resolution" != "$parse_clock_resolution" ]; then
    clock_source=mixed
    clock_resolution=varies
  fi
  if [ "$parse_ok" -gt 0 ]; then
    accepted=$((accepted + 1))
  fi
  if [ "$parse_ok" -eq "$runs" ]; then
    stable=$((stable + 1))
  fi
  total_median_ns=$((total_median_ns + parse_med))
  echo "$parse_med $parse_min $parse_max $name" >> "$work/times"
  if [ "$parse_failed" -gt 0 ]; then
    echo "$name: розбір успішний $parse_ok/$runs, відмов $parse_failed/$runs"
  fi

  # Драйвер створює код лише для program, тож для unit-файла повний прогін
  # іде через пробну програму; сам модуль знаходиться через -Fu каталогу.
  full_target=$source
  full_extra=
  if grep -qiE '^[[:space:]]*unit[[:space:]]' "$source"; then
    unit_name=$(sed -n 's/^[[:space:]]*[Uu][Nn][Ii][Tt][[:space:]]\{1,\}\([A-Za-z_][A-Za-z0-9_.]*\).*/\1/p' "$source" | sed -n '1p')
    if [ -n "$unit_name" ]; then
      full_units=$((full_units + 1))
      probe_name=$(printf '%s' "$unit_name" | tr '.' '_')
      mkdir -p "$work/probe"
      full_target=$work/probe/${probe_name}_probe.pas
      {
        printf 'program %s_probe;\n' "$probe_name"
        printf 'uses %s;\n' "$unit_name"
        printf 'begin\nend.\n'
      } > "$full_target"
      full_extra=-Fu
    fi
  fi

  measure_artifact="$work/image"
  if [ -n "$full_extra" ]; then
    full_result=$(measure full "$kistochka" -o "$work/image" "$full_extra" "$corpus" "$full_target") || exit 2
  else
    full_result=$(measure full "$kistochka" -o "$work/image" "$full_target") || exit 2
  fi
  set -- $full_result
  measure_artifact=
  full_med=$1
  full_min=$2
  full_max=$3
  full_ok=$4
  full_failed=$5
  full_clock_source=$6
  full_clock_resolution=$7
  if [ "$full_clock_source" != "$clock_source" ] ||
     [ "$full_clock_resolution" != "$clock_resolution" ]; then
    clock_source=mixed
    clock_resolution=varies
  fi
  if [ "$full_ok" -gt 0 ]; then
    full_accepted=$((full_accepted + 1))
  fi
  if [ "$full_ok" -eq "$runs" ]; then
    full_stable=$((full_stable + 1))
  fi
  full_total_median_ns=$((full_total_median_ns + full_med))
  echo "$full_med $full_min $full_max $name" >> "$work/full_times"
  if [ "$full_failed" -gt 0 ]; then
    echo "$name: повний прогін успішний $full_ok/$runs, відмов $full_failed/$runs"
  fi
done

if [ "$files" -eq 0 ]; then
  echo "SKIP: у $corpus немає *.pas"
  exit 0
fi

echo "== Кісточка: корпус $corpus =="
echo "найповільніші файли за розбором (медіана; мінімум-максимум, мс):"
sort -rn "$work/times" | head -5 | while read -r med min max name; do
  echo "  $name: $(format_ms "$med") мс ($(format_ms "$min")-$(format_ms "$max") мс)"
done

echo "найповільніші файли за повним прогоном (медіана; мінімум-максимум, мс):"
sort -rn "$work/full_times" | head -5 | while read -r med min max name; do
  echo "  $name: $(format_ms "$med") мс ($(format_ms "$min")-$(format_ms "$max") мс)"
done

if [ -s "$work/parse.failure" ]; then
  echo "приклад першої відмови розбору:"
  cat "$work/parse.failure"
fi

if [ -s "$work/full.failure" ]; then
  echo "приклад першої відмови кодогенерації:"
  cat "$work/full.failure"
fi

echo "CORPUS_BENCH files=$files accepted=$accepted stable=$stable total_median_ns=$total_median_ns full_accepted=$full_accepted full_stable=$full_stable full_total_median_ns=$full_total_median_ns full_units=$full_units time_unit=ns runs=$runs clock_source=$clock_source clock_resolution=$clock_resolution"
echo "::notice title=Кісточка: час на корпусі::розбір $accepted/$files прийнято, $stable/$files стабільно; повний прогін $full_accepted/$files, $full_stable/$files стабільно; сума файлових медіан $(format_ms "$total_median_ns") мс / $(format_ms "$full_total_median_ns") мс; повторів на файл $runs"
