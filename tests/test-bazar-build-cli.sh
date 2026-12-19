#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 WSM Desktop authors

# Дерево в KOI8-U: байти >= 0x80 - це л╕тери, а не некоректний UTF-8.
# Без LC_ALL=C grep ╕ sed у UTF-8 локал╕ тихо не знаходять н╕чого.
export LC_ALL=C
#
# bazar build ╕ bazar install --variants --source: локальна зб╕рка пакета п╕д
# апаратний клас (#1399). Перев╕ря╓ справжн╕й б╕нарник bazar ╕ справжн╕й fpc
# на тимчасових теках: зб╕рка, кеш, в╕дкат файл╕в у джерелах, в╕дмови.
#
# Хост-залежне (р╕вень ISA цього CPU) не перев╕ря╓ться: пакет збира╓ться п╕д v1,
# який п╕дтриму╓ будь-який x86-64.
#
# Запуск: sh tests/test-bazar-build-cli.sh   (потр╕бен fpc; зм╕нна FPC зада╓ ╕нший)

set -eu

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$repo"

bin=./tools/pascal/bazar
fpc=${FPC:-fpc}
fails=0
checks=0

pass() { checks=$((checks + 1)); echo "  PASS  $*"; }
fail() { checks=$((checks + 1)); fails=$((fails + 1)); echo "  FAIL  $*" >&2; }

command -v "$fpc" >/dev/null 2>&1 || { echo "потр╕бен fpc (зм╕нна FPC)" >&2; exit 1; }
[ -x "$bin" ] || make -C tools/pascal bazar >/dev/null

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# bazar Б─■ я│я┐п╪я√я┬ п╨п╬п╢я┐п╡п╟п╫я▄: я┤п╟я│я┌п╦п╫п╟ п╪п╬п╢я┐п╩я√п╡ я┐п╤п╣ KOI8-U (ADR 0046), я┤п╟я│я┌п╦п╫п╟ я┴п╣
# UTF-8. п╒п╬п╪я┐ п╥п╡я√я─я▐я■п╪п╬ я√ я│п╦я─п╦п╧ п╡п╦п╡я√п╢, я√ п©п╣я─п╣п╨п╬п╢п╬п╡п╟п╫п╦п╧: я┬п╟п╠п╩п╬п╫ п╥п╠я√пЁп╟я■я┌я▄я│я▐ п╥ я┌п╦п╪
# п╨п╬п╢я┐п╡п╟п╫п╫я▐п╪, я┐ я▐п╨п╬п╪я┐ п╧п╬пЁп╬ п╫п╟п©п╦я│п╟п╫п╬. п п╬п╢ п╡п╦я┘п╬п╢я┐ п╨п╬п╪п╟п╫п╢п╦ п╥п╠п╣я─я√пЁп╟я■я┌я▄я│я▐, я√п╫п╟п╨я┬п╣
# `if out=$(...)` п╥п╟п╡п╤п╢п╦ п╠п╟я┤п╦п╡ п╠п╦ я┐я│п©я√я┘.
command -v iconv >/dev/null 2>&1 || { echo "п©п╬я┌я─я√п╠п╣п╫ iconv: п╪п╣п╤п╟ KOI8-U -> UTF-8" >&2; exit 1; }
run() {
  RC=0
  "$@" >"$work/.last" 2>&1 || RC=$?
  cat "$work/.last"
  # п÷п╣я─п╣п╨п╬п╢п╬п╡я┐я■п╪п╬ п÷п· п═п╞п■п п░п╔: я│я┐я├я√п╩я▄п╫п╦п╧ iconv я│п©п╦п╫я▐я■я┌я▄я│я▐ п╫п╟ п©п╣я─я┬п╬п╪я┐ п╠п╟п╧я┌я√ п╫п╣ п╥
  # KOI8-U, я√ я┌п╬п╢я√ я┘п╡я√я│я┌ п╡п╦п╡п╬п╢я┐ пЁя┐п╠п╦я┌я▄я│я▐ я─п╟п╥п╬п╪ я√п╥ я┬п╟п╠п╩п╬п╫п╬п╪, я▐п╨п╦п╧ я┬я┐п╨п╟я■п╪п╬.
  while IFS= read -r line; do
    printf '%s\n' "$line" | iconv -f KOI8-U -t UTF-8 2>/dev/null || printf '%s\n' "$line"
  done <"$work/.last"
  return $RC
}
src="$work/src"
mkdir -p "$src" "$work/variants"

cat > "$src/package.card" <<'EOF'
card=2
id=cli-smoke
version=1.0
title=CLI Smoke
licence=LicenseRef-VOLNOSTI
system=0.1
icon=icon.txt
run=smoke-app
hw=v1
EOF
# Значок 32x32.
row=................................
: > "$src/icon.txt"
i=0
while [ "$i" -lt 32 ]; do printf '%s\n' "$row" >> "$src/icon.txt"; i=$((i + 1)); done
printf 'program smoke;\nbegin\n  WriteLn(1);\nend.\n' > "$src/smoke.lpr"

# Хеш джерел до зб╕рок: build не ма╓ лишати н╕чого в тец╕ джерел.
before=$(ls -A "$src" | tr '\n' ' ')

# 1. build збира╓, паку╓, ставить.
store="$work/store"
if out=$("$bin" build "$src" smoke.lpr --fpc "$fpc" --root "$store" 2>&1); then
  pass 'build: усп╕х'
else
  fail "build завершився помилкою: $out"
fi
case $out in
  *'з╕брано: cli-smoke-1.0 для x86-64-v1'*) pass 'build: пов╕домля╓ клас v1' ;;
  *) fail "build: нема╓ рядка про клас v1: $out" ;;
esac
ls -d "$store"/cli-smoke-1.0-* >/dev/null 2>&1 && pass 'build: пакет у сховищ╕' ||
  fail 'build: пакета нема в сховищ╕'
ls "$store"/.build-cache/v1-*.nar >/dev/null 2>&1 && pass 'build: NAR у .build-cache' ||
  fail 'build: нема NAR у .build-cache'
after=$(ls -A "$src" | tr '\n' ' ')
[ "$before" = "$after" ] && pass 'build: тека джерел без залишк╕в (б╕нарник, meta)' ||
  fail "build: у джерелах лишилось зайве: до=[$before] п╕сля=[$after]"

# 2. Повторна зб╕рка бере кеш.
if out=$("$bin" build "$src" smoke.lpr --fpc "$fpc" --root "$store" 2>&1); then
  case $out in
    *'кеш: v1-'*) pass 'build: повторний запуск бере кеш' ;;
    *) fail "build: повторний запуск не з кешу: $out" ;;
  esac
  case $out in
    *'FPC'*'комп╕ляц'*|*'Compiling'*) fail "build: повторний запуск знову комп╕лю╓: $out" ;;
    *) pass 'build: повторний запуск не виклика╓ комп╕лятор' ;;
  esac
else
  fail "повторний build завершився помилкою: $out"
fi

# 3. install --variants: без готового вар╕анта ╕ без джерел це в╕дмова, сховище не створю╓ться.
store2="$work/store2"
if out=$("$bin" install --variants "$work/variants" cli-smoke-1.0 --root "$store2" 2>&1); then
  fail "install --variants без вар╕анта й джерел мав в╕дмовити: $out"
else
  pass 'install --variants: без вар╕анта й джерел в╕дмова'
fi
[ ! -e "$store2" ] && pass 'install --variants: в╕дмова н╕чого не створила' ||
  fail 'install --variants: в╕дмова створила сховище'

# 4. З --source/--project збира╓ з джерел.
store3="$work/store3"
if out=$(run "$bin" install --variants "$work/variants" cli-smoke-1.0 \
    --source "$src" --project smoke.lpr --fpc "$fpc" --root "$store3"); then
  case $out in
    *'локальна зб╕рка з джерел для cli-smoke-1.0'*) pass 'install --variants: збира╓ з джерел' ;;
    *) fail "install --variants: нема╓ ознаки локально╖ зб╕рки: $out" ;;
  esac
  ls -d "$store3"/cli-smoke-1.0-* >/dev/null 2>&1 && pass 'install --variants: пакет у сховищ╕' ||
    fail 'install --variants: пакета нема в сховищ╕'
else
  fail "install --variants --source завершився помилкою: $out"
fi

# 4a. Локально з╕браний NAR не ма╓ п╕дпису видавця: --require-signature ╕ --hash в╕дхиляються
#     до комп╕ляц╕╖, н╕чого не ставиться.
mkdir "$work/keys"
rc=0
out=$("$bin" install --variants "$work/variants" cli-smoke-1.0 --source "$src" --project smoke.lpr \
  --fpc "$fpc" --trusted-keys "$work/keys" --require-signature --root "$work/store8" 2>&1) || rc=$?
[ "$rc" -ne 0 ] && pass 'install --variants --require-signature: локальна зб╕рка в╕дхилена' ||
  fail "локальна зб╕рка без п╕дпису пройшла попри --require-signature: $out"
case $out in
  *'в╕дмова через --require-signature'*) pass 'локальна зб╕рка: причина про п╕дпис' ;;
  *) fail "локальна зб╕рка: причина не про п╕дпис: $out" ;;
esac
[ ! -e "$work/store8" ] && pass 'в╕дмова через п╕дпис н╕чого не створила' || fail 'в╕дмова через п╕дпис створила сховище'
rc=0
out=$("$bin" install --variants "$work/variants" cli-smoke-1.0 --source "$src" --project smoke.lpr \
  --fpc "$fpc" --hash abcdef0 --root "$work/store9" 2>&1) || rc=$?
[ "$rc" -ne 0 ] && pass 'install --variants --hash: локальна зб╕рка в╕дхилена' ||
  fail "локальна зб╕рка пройшла попри --hash: $out"
[ ! -e "$work/store9" ] && pass 'в╕дмова через --hash н╕чого не створила' || fail 'в╕дмова через --hash створила сховище'

# 5. ╤нше ╕м'я пакета, н╕ж у джерелах: в╕дмова.
if out=$("$bin" install --variants "$work/variants" other-pkg-1.0 \
    --source "$src" --project smoke.lpr --fpc "$fpc" --root "$work/store4" 2>&1); then
  fail "install --variants: чуж╕ джерела для ╕ншого пакета мали в╕дмовити: $out"
else
  case $out in
    *'оч╕кувався other-pkg-1.0'*) pass 'install --variants: джерела ╕ншого пакета в╕дхилено' ;;
    *) fail "install --variants: в╕дмова без причини про пакет: $out" ;;
  esac
fi

# 6. Хибн╕ по╓днання параметр╕в: код 2 (Usage) або помилка, ╕ н╕чого не буду╓ться.
expect_usage() {
  name=$1
  shift
  rc=0
  "$bin" "$@" >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] && pass "$name: код 2" || fail "$name: оч╕кувався код 2, отримано $rc"
}
expect_failure() {
  name=$1
  shift
  rc=0
  "$bin" "$@" >/dev/null 2>&1 || rc=$?
  [ "$rc" -ne 0 ] && pass "$name: в╕дмова" || fail "$name: мав в╕дмовити"
}
expect_usage '--source без --variants' install x.nar --source "$src" --project smoke.lpr --root "$work/s5"
expect_usage '--fpc для install без --variants' install x.nar --fpc "$fpc" --root "$work/s5"
expect_usage 'build --hash' build "$src" smoke.lpr --hash abcdef0 --root "$work/s5"
expect_usage 'list --cpu-level' list --cpu-level v1 --root "$store"
expect_failure '--source без --project' install --variants "$work/variants" p-1.0 --source "$src" --root "$work/s5"
expect_failure 'в╕дсутн╕й комп╕лятор' build "$src" smoke.lpr --fpc "$work/нема/fpc" --root "$work/s6"
expect_failure 'про╓кт з╕ шляхом' build "$src" ../smoke.lpr --fpc "$fpc" --root "$work/s6"
# Клас v2, а package.card каже v1: ц╕ль ма╓ зб╕гатися з карткою.
rc=0
out=$("$bin" build "$src" smoke.lpr --cpu-level v2 --fpc "$fpc" --root "$work/s7" 2>&1) || rc=$?
[ "$rc" -ne 0 ] && pass 'build --cpu-level v2 для hw=v1: в╕дмова' || fail "build --cpu-level v2 для hw=v1 мав в╕дмовити: $out"
case $out in
  *'не зб╕га╓ться з вибраною ц╕ллю'*) pass 'build: в╕дмова саме через розб╕жн╕сть класу з карткою' ;;
  *) fail "build --cpu-level v2: причина не про розб╕жн╕сть класу: $out" ;;
esac
[ ! -e "$work/s7"/cli-smoke-1.0-* ] 2>/dev/null && pass 'build: в╕дмова не поставила пакет' ||
  fail 'build: пакет поставлено попри в╕дмову'

after=$(ls -A "$src" | tr '\n' ' ')
[ "$before" = "$after" ] && pass 'п╕сля вс╕х запуск╕в тека джерел без зм╕н' ||
  fail "тека джерел зм╕нилась: до=[$before] п╕сля=[$after]"

echo "перев╕рок: $checks, невдач: $fails"
[ "$fails" -eq 0 ] || exit 1
echo BAZAR_BUILD_CLI_OK
