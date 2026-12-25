#!/bin/sh
# Сценарій порівнює результати побайтно: grep, sed, od і cmp працюють у C locale.
# Самі програми запускаються в локалі, яку вимагає їхня явна {$CODEPAGE ...}
# директива: для UTF-8 це C.UTF-8, для KOI8-U сумісних fixture - C.
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Звірка генератора коду Кісточки з FPC: та сама програма, той самий код виходу.
# Аргументи: <кісточка> <fpc> <тека прикладів> [прапорці FPC...]
set -eu
kistochka=$1; fpc=$2; fixtures=$3; shift 3
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Модулі-фікстури теж кажуть {$codepage KOI8U}. Стандартний FPC 3.2.2 не знає
# ні назви KOI8U, ні прапорця -Fm (карта кодової сторінки є лише у 3.3.1),
# тож для його прогону директиву в копії прибираємо: байти він читає як є, і
# жодного перекодування не робить. Джерело в репозиторії лишається з назвою.
if [ -d "$fixtures/modules" ]; then
  mkdir -p "$work/modules"
  for m in "$fixtures"/modules/*.pas "$fixtures"/modules/*.pas.txt; do
    [ -f "$m" ] || continue
    LC_ALL=C sed -e 's/{$codepage KOI8-U}//' -e 's/{$codepage KOI8U}//' -e 's/{$codepage 21866}//' "$m" > "$work/modules/$(basename "$m")"
  done
fi
passed=0

# Час у мілісекундах. Якщо date не вміє %N - повертаємо 0, і час просто не показується.
now_ms() { date +%s%N 2>/dev/null | cut -c1-13 || echo 0; }

# Підсумки для анотацій: щоб бачити, куди рухаємось, а не лише "зелено".
sum_fpc_ms=0; sum_k_ms=0; sum_fpc_bytes=0; sum_k_bytes=0; bench_n=0
# Січна "байтів на оператор": розміри двох фікстур з 50 і 150 однаковими
# операторами. 0 означає "не знайдено" і вимикає замір.
op_a_k=0; op_b_k=0

for source in "$fixtures"/*.pas "$fixtures"/*.pas.txt "$fixtures"/modules/*.pas "$fixtures"/modules/*.pas.txt; do
  [ -f "$source" ] || continue
  # Модулі лежать поруч із програмами, що їх використовують: самі вони не програми.
  case $source in
    */modules/*.pas)
      grep -qiE '^[[:space:]]*program[[:space:]]' "$source" || continue ;;
  esac
  name=$(basename "$source" .txt); name=${name%.pas}
  # Кожна FPC-фікстура має власні PPU/object-файли: спільний -FU каталог
  # дозволяв попереднім програмам впливати на наступну еталонну збірку.
  fpc_units=$work/$name.units
  mkdir -p "$fpc_units"
  case $name in
    reject_*)
      if "$fpc" "$@" -Fu"$fpc_units" -Fu"$work/modules" -FU"$fpc_units" -FE"$work" -o"$work/$name.fpc" "$source" >"$work/$name.fpc.log" 2>&1; then
        echo "FAIL: FPC accepted malformed syntax fixture $name"; exit 1
      fi
      if "$kistochka" "$source" >"$work/$name.parse.log" 2>&1; then
        echo "FAIL: Кісточка прийняла некоректний синтаксичний fixture $name"; exit 1
      fi
      echo "PASS: FPC і Кісточка відхилили некоректний синтаксичний fixture $name"
      ;;
    parse_*)
      "$fpc" "$@" -Fu"$fpc_units" -Fu"$work/modules" -FU"$fpc_units" -FE"$work" -o"$work/$name.fpc" "$source" >"$work/$name.fpc.log" 2>&1 ||
        { cat "$work/$name.fpc.log"; echo "FAIL: FPC відхилив синтаксичний fixture $name"; exit 1; }
      "$kistochka" "$source" >"$work/$name.parse.log" 2>&1 ||
        { cat "$work/$name.parse.log"; echo "FAIL: Кісточка відхилила синтаксичний fixture $name"; exit 1; }
      "$kistochka" --ast "$source" >"$work/$name.ast.log" 2>&1 ||
        { cat "$work/$name.ast.log"; echo "FAIL: Кісточка не побудувала AST для $name"; exit 1; }
      grep -q 'akNamedType .*value=95' "$work/$name.ast.log" ||
        { cat "$work/$name.ast.log"; echo "FAIL: AST не зберіг довжину bounded string у $name"; exit 1; }
      "$work/$name.fpc" || { echo "FAIL: FPC fixture $name завершився помилкою"; exit 1; }
      if "$kistochka" -o "$work/$name.k" "$source" >"$work/$name.codegen.log" 2>&1; then
        echo "FAIL: backend згенерував ELF для frontend-only fixture $name"; exit 1
      fi
      [ ! -e "$work/$name.k" ] || { echo "FAIL: після codegen-відмови лишився файл $name"; exit 1; }
      echo "PASS: FPC виконав, frontend розібрав, backend безпечно відмовив для $name"
      ;;
    refuse_codegen_*)
      if "$fpc" "$@" -Fu"$fpc_units" -Fu"$work/modules" -FU"$fpc_units" -FE"$work" -o"$work/$name.fpc" "$source" >"$work/$name.fpc.log" 2>&1; then
        echo "FAIL: FPC прийняв несумісні типи у $name"; exit 1
      fi
      "$kistochka" "$source" >"$work/$name.parse.log" 2>&1 ||
        { cat "$work/$name.parse.log"; echo "FAIL: Кісточка відхилила синтаксис $name"; exit 1; }
      if "$kistochka" -o "$work/$name.k" "$source" >"$work/$name.codegen.log" 2>&1; then
        echo "FAIL: backend прийняв несумісні типи у $name"; exit 1
      fi
      [ ! -e "$work/$name.k" ] || { echo "FAIL: після відмови лишився файл $name"; exit 1; }
      echo "PASS: FPC і backend відхилили непідтримуваний тип у $name"
      ;;
    refuse_*)
      case $name in
        refuse_public_name_default_abi)
          "$fpc" "$@" -FU"$work" -FE"$work" -o"$work/$name.fpc" "$source" >"$work/$name.fpc.log" 2>&1 ||
            { cat "$work/$name.fpc.log"; echo "FAIL: FPC відхилив підтриманий public name fixture $name"; exit 1; }
          ;;
        refuse_set_byte_layout)
          "$fpc" "$@" -Fu"$fpc_units" -Fu"$work/modules" -FU"$fpc_units" -FE"$work" -o"$work/$name.fpc" "$source" >"$work/$name.fpc.log" 2>&1 ||
            { cat "$work/$name.fpc.log"; echo "FAIL: FPC відхилив set of Byte/Char у $name"; exit 1; }
          if "$work/$name.fpc" >"$work/$name.fpc.out" 2>&1; then
            fpc_exit=0
          else
            fpc_exit=$?
          fi
          [ "$fpc_exit" -eq 37 ] ||
            { cat "$work/$name.fpc.out"; echo "FAIL: FPC fixture $name завершився з кодом $fpc_exit замість 37"; exit 1; }
          ;;
      esac
      "$kistochka" "$source" >"$work/$name.parse.log" 2>&1 ||
        { cat "$work/$name.parse.log"; echo "FAIL: frontend відхилив синтаксичний fixture $name"; exit 1; }
      if "$kistochka" --diag -o "$work/$name.k" "$source" >"$work/$name.log" 2>&1; then
        echo "FAIL: backend згенерував ELF для непідтриманого $name"; exit 1
      fi
      [ ! -e "$work/$name.k" ] || { echo "FAIL: після codegen-відмови лишився файл $name"; exit 1; }
      case $name in
        refuse_semantic_duplicate_casefold|refuse_semantic_unknown_name)
          if "$fpc" "$@" -FU"$fpc_units" -FE"$work" -o"$work/$name.fpc" "$source" >"$work/$name.fpc.log" 2>&1; then
            echo "FAIL: FPC прийняв семантично некоректний fixture $name"; exit 1
          fi
          case $name in
            refuse_semantic_duplicate_casefold)
              expected_line=7; expected_column=3
              expected_error="ім'я вже оголошено" ;;
            refuse_semantic_unknown_name)
              expected_line=8; expected_column=12
              expected_error="невідоме ім'я" ;;
          esac
          grep -Fq "($expected_line,$expected_column) Error: $expected_error" "$work/$name.log" || {
            cat "$work/$name.log"
            echo "FAIL: $name did not report the expected codegen error at $expected_line:$expected_column"
            exit 1
          }
          echo "PASS: FPC and Kistochka refused $name with the exact codegen diagnostic"
          ;;
        *)
          echo "PASS: frontend прийняв $name; codegen відмовив без ELF"
          ;;
      esac
      ;;
    *)
      t0=$(now_ms)
      # Джерело каже своє кодування прямо: {$codepage KOI8U}. Стандартний
      # FPC 3.2.2 цієї назви не знає (і прапорця -Fm не має), тож у копії для
      # його прогону директиву прибираємо: байти він читає як є, без
      # перекодування. Джерело лишається правдивим для людей, Кісточки й 3.3.1.
      fpc_src=$source
      # Написань два: KOI8-U (чинне для FPC) і KOI8U (історичне). Прибираємо
      # обидва - 3.2.2 не знає жодного, а байти він читає як є.
      if LC_ALL=C grep -q -e '{$codepage KOI8-U}' -e '{$codepage KOI8U}' -e '{$codepage 21866}' "$source"; then
        fpc_src=$work/$name.fpc.pas
        LC_ALL=C sed -e 's/{$codepage KOI8-U}//' -e 's/{$codepage KOI8U}//' -e 's/{$codepage 21866}//' "$source" > "$fpc_src"
      fi
      # The explicit source code page controls compile-time ShortString conversion too.
      # Under LC_ALL=C, FPC 3.2.2 bakes UTF-8 Unicode literals into ShortString as '?'.
      runtime_locale=C
      fpc_codepage_flag=
      fpc_symbol_flags=
      if LC_ALL=C grep -qiE '\{\$[[:space:]]*codepage[[:space:]]+UTF8\}' "$source"; then
        runtime_locale=C.UTF-8
        # {$CODEPAGE UTF8} identifies source bytes; -FcUTF8 also selects the
        # default AnsiString/PChar encoding for the FPC 3.2.2 reference build.
        fpc_codepage_flag=-FcUTF8
      fi
      case $name in
        kernel_public_name|kernel_public_alias)
          # Keep module-exported aliases in the linked reference ELF for readelf.
          fpc_symbol_flags=-Xs- ;;
      esac
      LC_ALL=$runtime_locale "$fpc" "$@" ${fpc_codepage_flag:+$fpc_codepage_flag} ${fpc_symbol_flags:+$fpc_symbol_flags} -dWSM_FPC_RUNTIME -Fi"$fixtures" -Fu"$fpc_units" -Fu"$work/modules" -FU"$fpc_units" -FE"$work" -o"$work/$name.fpc" "$fpc_src" >"$work/$name.log" 2>&1 ||
        { cat "$work/$name.log"; exit 1; }
      fpc_ms=$(( $(now_ms) - t0 ))
      t0=$(now_ms)
      "$kistochka" -Fu"$fixtures/modules" -o "$work/$name.k" "$source" ||
        { echo "FAIL: Кісточка не зібрала $name"; exit 1; }
      case $name in
        kernel_public_name)
          for executable in "$work/$name.fpc" "$work/$name.k"; do
            readelf -sW "$executable" > "$work/$name.symbols" ||
              { echo "FAIL: не вдалося прочитати ELF symbols для $name"; exit 1; }
            for symbol in kistochka_public_alias kistochka_asm_alias; do
              grep -Eq "GLOBAL[[:space:]]+DEFAULT[[:space:]]+[0-9]+[[:space:]]+$symbol\$" \
                "$work/$name.symbols" ||
                { cat "$work/$name.symbols"; echo "FAIL: відсутній глобальний alias $symbol у $executable"; exit 1; }
            done
          done
          ;;
        kernel_public_alias)
          for executable in "$work/$name.fpc" "$work/$name.k"; do
            readelf -sW "$executable" > "$work/$name.symbols" ||
              { echo "FAIL: не вдалося прочитати ELF symbols для $name"; exit 1; }
            grep -Eq "GLOBAL[[:space:]]+DEFAULT[[:space:]]+[0-9]+[[:space:]]+kistochka_alias_target\$" \
              "$work/$name.symbols" ||
              { cat "$work/$name.symbols"; echo "FAIL: відсутній глобальний alias kistochka_alias_target у $executable"; exit 1; }
          done
          ;;
      esac
      k_ms=$(( $(now_ms) - t0 ))
      # A source-level UTF-8 directive must govern runtime AnsiString conversion too.
      # In LC_ALL=C, FPC 3.2.2 converts Unicode ShortString arguments to '?',
      # while Kistochka correctly keeps the UTF-8 bytes. Keep shell byte tools in
      # C locale, but run both executables in C.UTF-8 for explicitly UTF-8 sources.
      #
      # Кожна програма виконується у власній свіжій теці: усе, що вона створить
      # у робочій теці, належить саме цьому прогону й не тече в дерево. Створені
      # файли потім звіряються між FPC і Кісточкою — тим самим правилом, що й
      # stdout.
      fpc_run=$work/$name.fpc.run
      k_run=$work/$name.k.run
      mkdir -p "$fpc_run" "$k_run"

      # Запуск одного бінарника в його теці: stdout і stderr у файли, код виходу
      # повертається як код функції.
      run_fixture() {
        run_bin=$1; run_tag=$2; shift 2
        run_rc=0
        ( cd "$work/$name.$run_tag.run" && LC_ALL=$runtime_locale "$run_bin" "$@" ) \
          >"$work/$name.$run_tag.out" 2>"$work/$name.$run_tag.err" || run_rc=$?
        return "$run_rc"
      }

      case $name in
        kernel_paramcount)
          expected=0; run_fixture "$work/$name.fpc" fpc alpha beta || expected=$?
          actual=0; run_fixture "$work/$name.k" k alpha beta || actual=$?
          ;;
        kernel_paramstr)
          # Ті самі аргументи обом бінарникам: три короткі, 231-байтовий
          # (рівно межа блока ParamStr) і порожній.
          paramstr_long=$(printf '%0231d' 0)
          expected=0; run_fixture "$work/$name.fpc" fpc alpha beta gamma "$paramstr_long" '' || expected=$?
          actual=0; run_fixture "$work/$name.k" k alpha beta gamma "$paramstr_long" '' || actual=$?
          ;;
        *)
          expected=0; run_fixture "$work/$name.fpc" fpc || expected=$?
          actual=0; run_fixture "$work/$name.k" k || actual=$?
          ;;
      esac
      [ "$expected" = "$actual" ] || {
        echo "FAIL: $name - FPC повернув $expected, Кісточка $actual"
        if [ "$name" = kernel_koi8u_literal ]; then
          # З'ясувати, чи FPC втрачає вказівник на UTF-8 літерал через повторне
          # використання теки .ppu, чи через правила PAnsiChar/кодову сторінку.
          probe_dir=$work/pchar-oracle
          mkdir -p "$probe_dir/units"
          if LC_ALL=$runtime_locale "$fpc" "$@" ${fpc_codepage_flag:+$fpc_codepage_flag} \
              -dWSM_FPC_RUNTIME -Fi"$fixtures" -Fu"$work/modules" \
              -FU"$probe_dir/units" -FE"$probe_dir" \
              -o"$probe_dir/isolated" "$source" >"$probe_dir/isolated.log" 2>&1; then
            isolated=0
            LC_ALL=$runtime_locale "$probe_dir/isolated" >"$probe_dir/isolated.out" 2>&1 || isolated=$?
            echo "PCHAR_ORACLE isolated_fixture_exit=$isolated"
          else
            echo "PCHAR_ORACLE isolated_fixture_compile=FAIL"
            cat "$probe_dir/isolated.log"
          fi
          cat >"$probe_dir/pchar-constants.pas" <<'PASCAL'
{$mode fpc}{$CODEPAGE UTF8}{$H-}
program pchar_constants;
const
  AsciiAnsi: PAnsiChar = 'A';
  Utf8Ansi: PAnsiChar = 'Україна';
  Utf8Char: PChar = 'Україна';
  EscapedAnsi: PAnsiChar = #$D1#$96;
var
  RuntimeAnsi: PAnsiChar;
function FirstByte(P: PAnsiChar): LongInt;
begin
  if P = nil then
    Exit(-1);
  FirstByte := Ord(P[0]);
end;
begin
  RuntimeAnsi := 'Україна';
  WriteLn('ascii=', FirstByte(AsciiAnsi),
    ' pansi=', FirstByte(Utf8Ansi),
    ' pchar=', FirstByte(Utf8Char),
    ' escaped=', FirstByte(EscapedAnsi),
    ' runtime=', FirstByte(RuntimeAnsi));
end.
PASCAL
          if LC_ALL=$runtime_locale "$fpc" "$@" ${fpc_codepage_flag:+$fpc_codepage_flag} \
              -dWSM_FPC_RUNTIME -FU"$probe_dir/units" -FE"$probe_dir" \
              -opchar-constants "$probe_dir/pchar-constants.pas" \
              >"$probe_dir/pchar-constants.log" 2>&1; then
            probe_status=0
            LC_ALL=$runtime_locale "$probe_dir/pchar-constants" \
              >"$probe_dir/pchar-constants.out" 2>&1 || probe_status=$?
            echo "PCHAR_ORACLE probe_exit=$probe_status"
            cat "$probe_dir/pchar-constants.out"
          else
            echo "PCHAR_ORACLE probe_compile=FAIL"
            cat "$probe_dir/pchar-constants.log"
          fi
        fi
        echo "  FPC stdout, перші 64 байти:"
        od -An -tx1 -N64 "$work/$name.fpc.out"
        echo "  Кісточка stdout, перші 64 байти:"
        od -An -tx1 -N64 "$work/$name.k.out"
        exit 1
      }
      # Той самий код виходу - ще не той самий результат: програма, що друкує,
      # має друкувати байт у байт так само, як FPC.
      if ! cmp -s "$work/$name.fpc.out" "$work/$name.k.out"; then
        echo "FAIL: $name - вивід у stdout різниться"
        echo "  FPC:      $(od -c "$work/$name.fpc.out" | head -5)"
        echo "  Кісточка: $(od -c "$work/$name.k.out" | head -5)"
        exit 1
      fi
      case $name in
        kernel_stderr_writeln)
          # WriteLn(StdErr, ...) пише в дескриптор 2: stderr тримаємо окремо й
          # звіряємо, а не відкидаємо, як решта фікстур.
          #
          # Для решти фікстур stderr не звіряється свідомо: FPC сам друкує
          # «Runtime error 200 at $…» у дескриптор 2, коли програма падає
          # (divide_by_zero, kernel_runerror, kernel_erroraddr), а Кісточка
          # мовчить і повертає той самий код виходу. Це діагностика рантайму
          # FPC, а не вивід програми.
          if ! cmp -s "$work/$name.fpc.err" "$work/$name.k.err"; then
            echo "FAIL: $name - вивід у stderr різниться"
            echo "  FPC:      $(od -c "$work/$name.fpc.err" | head -5)"
            echo "  Кісточка: $(od -c "$work/$name.k.err" | head -5)"
            exit 1
          fi
          [ -s "$work/$name.k.err" ] || { echo "FAIL: $name - stderr порожній, дескриптор не перевірено"; exit 1; }
          [ -s "$work/$name.k.out" ] || { echo "FAIL: $name - stdout порожній, StdOut не перевірено"; exit 1; }
          ;;
      esac
      # Створені програмою файли: той самий перелік і ті самі байти.
      fpc_created=$(cd "$fpc_run" && find . -type f | LC_ALL=C sort)
      k_created=$(cd "$k_run" && find . -type f | LC_ALL=C sort)
      if [ "$fpc_created" != "$k_created" ]; then
        echo "FAIL: $name - набір створених файлів різниться"
        echo "  FPC:      $(printf '%s' "$fpc_created" | tr '\n' ' ')"
        echo "  Кісточка: $(printf '%s' "$k_created" | tr '\n' ' ')"
        exit 1
      fi
      for created in $fpc_created; do
        if ! cmp -s "$fpc_run/$created" "$k_run/$created"; then
          echo "FAIL: $name - вміст створеного файла $created різниться"
          exit 1
        fi
      done
      fpc_bytes=$(wc -c <"$work/$name.fpc")
      k_bytes=$(wc -c <"$work/$name.k")
      case $name in
        kernel_operator_bytes_a) op_a_k=$k_bytes ;;
        kernel_operator_bytes_b) op_b_k=$k_bytes ;;
      esac
      sum_fpc_ms=$((sum_fpc_ms + fpc_ms)); sum_k_ms=$((sum_k_ms + k_ms))
      sum_fpc_bytes=$((sum_fpc_bytes + fpc_bytes)); sum_k_bytes=$((sum_k_bytes + k_bytes))
      bench_n=$((bench_n + 1))
      echo "PASS: $name = $actual, Кісточка ${k_bytes} Б / FPC ${fpc_bytes} Б, ${k_ms} мс / ${fpc_ms} мс"
      ;;
  esac
  passed=$((passed + 1))
done
[ "$passed" -ge 1 ] || { echo "FAIL: немає прикладів"; exit 1; }
echo "Кісточка проти FPC: $passed перевірок"

# Анотації в UI Actions: видно без відкривання журналу, і число лишається
# в кожному прогоні - це і є "куди рухаємось".
if [ "$bench_n" -gt 0 ]; then
  echo "::notice title=Кісточка vs FPC: розмір::Кісточка $sum_k_bytes Б проти FPC $sum_fpc_bytes Б на $bench_n прикладах"
  echo "::notice title=Кісточка vs FPC: час::Кісточка $sum_k_ms мс проти FPC $sum_fpc_ms мс на $bench_n прикладах"
fi

# Скільки коштує один оператор R := R + 1. Метод січної: стала частина
# (пролог, епілог, заголовок ELF) однакова в обох фікстурах, тож нахил між
# їхніми розмірами - це вартість самого оператора. Це число, яким міряли
# 32 Б у #2387 і яке печхол #2389 мав опустити нижче 24 Б.
if [ "$op_a_k" -gt 0 ] && [ "$op_b_k" -gt 0 ]; then
  per_op_k=$(( (op_b_k - op_a_k) / 100 ))
  echo "OPERATOR_BYTES=$per_op_k"
  # FPC сюди не беремо: його бінарник домінує стала частина рантайму, і
  # нахил виходить 0 Б - це не "FPC безкоштовний", а "метод не про нього".
  echo "::notice title=Кісточка: байти на оператор::R := R + 1 - $per_op_k Б"
fi
