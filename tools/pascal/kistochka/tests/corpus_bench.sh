#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Корпусний вим╕р К╕сточки. Не ╓ перев╕ркою коректност╕: в╕дмови
# друкуються окремо, а exit status залиша╓ться усп╕шним для CI-зв╕ту.
#
# На кожен файл м╕ря╓мо два режими:
#   розб╕р - `kistochka ФАЙЛ` (драйвер лише розбира╓ й виходить 0);
#   повний - `kistochka -o ВИХ╤Д ФАЙЛ` (розб╕р плюс кодогенерац╕я). Для
#            файл╕в-модул╕в драйвер в╕дмовля╓ ("це не програма"), тому ╖хн╕й
#            повний прог╕н ╕де через пробну програму `uses <модуль>`: ╕накше
#            м╕рявся б не кодогенератор, а сама в╕дмова драйвера.
# Окремого числа "варт╕сть кодогенерац╕╖" поки не друку╓мо: поки б╕льш╕сть
# файл╕в ядра в╕дмовля╓ в кодогенерац╕╖, р╕зниця м╕рила б шлях до в╕дмови,
# а не саму кодогенерац╕ю. Коли покриття виросте, р╕зницю можна буде
# читати як ╓.
#
# Використання: corpus_bench.sh К╤СТОЧКА КАТАЛОГ [ПОВТОР╤В]
set -eu

kistochka=${1:-}
corpus=${2:-}
runs=${3:-5}

case "$runs" in
  ''|*[!0-9]*|0)
    echo "ПОМИЛКА: к╕льк╕сть повтор╕в ма╓ бути додатним ц╕лим числом: $runs" >&2
    exit 2
    ;;
esac

if [ -z "$kistochka" ] || [ ! -x "$kistochka" ]; then
  echo "SKIP: нема╓ з╕брано╖ К╕сточки ($kistochka)"
  exit 0
fi
if [ -z "$corpus" ] || [ ! -d "$corpus" ]; then
  echo "SKIP: нема╓ каталогу корпусу ($corpus)"
  exit 0
fi

# GNU date на CI поверта╓ epoch у наносекундах. Запасний шлях збер╕га╓
# м╕л╕секунди, а за ╖х в╕дсутност╕ - секунди; формат зв╕ту завжди ns.
now_ns() {
  stamp=$(date +%s%N 2>/dev/null || true)
  case "$stamp" in
    ''|*N*|*[!0-9]*)
      stamp=$(date +%s%3N 2>/dev/null || true)
      case "$stamp" in
        ''|*N*|*[!0-9]*)
          echo $(( $(date +%s) * 1000000000 ))
          ;;
        *)
          echo $((stamp * 1000000))
          ;;
      esac
      ;;
    *)
      echo "$stamp"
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
  # Отриму╓ в╕дсортований файл чисел ╕ поверта╓ мед╕ану в наносекундах.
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
full_accepted=0
full_stable=0
full_total_median_ns=0
full_units=0
# Шлях -o, св╕ж╕сть якого перев╕ря╓ measure; порожн╕й = перев╕ряти н╕чого.
measure_artifact=

# is_valid_elf ШЛЯХ
# Св╕жий артефакт кодогенерац╕╖ мусить бути справжн╕м ELF64 x86_64, а не
# залишком попередньо╖ спроби: код виходу 0 сам собою н╕чого не доводить.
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

# measure ПРЕФ╤КС КОМАНДА...
# Викону╓ команду $runs раз╕в, збира╓ зразки в $work/ПРЕФ╤КС.samples ╕
# друку╓ "мед╕ана м╕н╕мум максимум усп╕х╕в в╕дмов". Першу в╕дмову
# збер╕га╓ в $work/ПРЕФ╤КС.failure разом ╕з назвою файла з $name.
measure() {
  prefix=$1
  shift
  : > "$work/$prefix.samples"
  ok=0
  failed=0
  i=0
  while [ "$i" -lt "$runs" ]; do
    if [ -n "$measure_artifact" ]; then
      rm -f "$measure_artifact"
    fi
    start=$(now_ns)
    status=0
    "$@" >"$work/$prefix.out" 2>&1 || status=$?
    end=$(now_ns)
    if [ "$status" -eq 0 ] && { [ -z "$measure_artifact" ] || is_valid_elf "$measure_artifact"; }; then
      ok=$((ok + 1))
    else
      failed=$((failed + 1))
      if [ ! -s "$work/$prefix.failure" ]; then
        {
          echo "$name (спроба $((i + 1))/$runs)"
          if [ "$status" -eq 0 ]; then
            echo "драйвер повернув 0, але св╕жого ELF64 нема╓: $measure_artifact"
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
  printf '%s %s %s %s %s\n' "$med" "$min" "$max" "$ok" "$failed"
}

for source in "$corpus"/*.pas; do
  [ -f "$source" ] || continue
  files=$((files + 1))
  name=$(basename "$source")

  set -- $(measure parse "$kistochka" "$source")
  parse_med=$1
  parse_min=$2
  parse_max=$3
  parse_ok=$4
  parse_failed=$5
  if [ "$parse_ok" -gt 0 ]; then
    accepted=$((accepted + 1))
  fi
  if [ "$parse_ok" -eq "$runs" ]; then
    stable=$((stable + 1))
  fi
  total_median_ns=$((total_median_ns + parse_med))
  echo "$parse_med $parse_min $parse_max $name" >> "$work/times"
  if [ "$parse_failed" -gt 0 ]; then
    echo "$name: розб╕р усп╕шний $parse_ok/$runs, в╕дмов $parse_failed/$runs"
  fi

  # Драйвер створю╓ код лише для program, тож для unit-файла повний прог╕н
  # ╕де через пробну програму; сам модуль знаходиться через -Fu каталогу.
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
    set -- $(measure full "$kistochka" -o "$work/image" "$full_extra" "$corpus" "$full_target")
  else
    set -- $(measure full "$kistochka" -o "$work/image" "$full_target")
  fi
  measure_artifact=
  full_med=$1
  full_min=$2
  full_max=$3
  full_ok=$4
  full_failed=$5
  if [ "$full_ok" -gt 0 ]; then
    full_accepted=$((full_accepted + 1))
  fi
  if [ "$full_ok" -eq "$runs" ]; then
    full_stable=$((full_stable + 1))
  fi
  full_total_median_ns=$((full_total_median_ns + full_med))
  echo "$full_med $full_min $full_max $name" >> "$work/full_times"
  if [ "$full_failed" -gt 0 ]; then
    echo "$name: повний прог╕н усп╕шний $full_ok/$runs, в╕дмов $full_failed/$runs"
  fi
done

if [ "$files" -eq 0 ]; then
  echo "SKIP: у $corpus нема╓ *.pas"
  exit 0
fi

echo "== К╕сточка: корпус $corpus =="
echo "найпов╕льн╕ш╕ файли за розбором (мед╕ана; м╕н╕мум-максимум, мс):"
sort -rn "$work/times" | head -5 | while read -r med min max name; do
  echo "  $name: $(format_ms "$med") мс ($(format_ms "$min")-$(format_ms "$max") мс)"
done

echo "найпов╕льн╕ш╕ файли за повним прогоном (мед╕ана; м╕н╕мум-максимум, мс):"
sort -rn "$work/full_times" | head -5 | while read -r med min max name; do
  echo "  $name: $(format_ms "$med") мс ($(format_ms "$min")-$(format_ms "$max") мс)"
done

if [ -s "$work/parse.failure" ]; then
  echo "приклад першо╖ в╕дмови розбору:"
  cat "$work/parse.failure"
fi

if [ -s "$work/full.failure" ]; then
  echo "приклад першо╖ в╕дмови кодогенерац╕╖:"
  cat "$work/full.failure"
fi

echo "CORPUS_BENCH files=$files accepted=$accepted stable=$stable total_median_ns=$total_median_ns full_accepted=$full_accepted full_stable=$full_stable full_total_median_ns=$full_total_median_ns full_units=$full_units time_unit=ns runs=$runs"
echo "::notice title=К╕сточка: час на корпус╕::розб╕р $accepted/$files прийнято, $stable/$files стаб╕льно; повний прог╕н $full_accepted/$files, $full_stable/$files стаб╕льно; сума файлових мед╕ан $(format_ms "$total_median_ns") мс / $(format_ms "$full_total_median_ns") мс; повтор╕в на файл $runs"
