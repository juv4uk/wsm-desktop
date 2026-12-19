#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 WSM Desktop authors
#
# bazar build і bazar install --variants --source: локальна збірка пакета під
# апаратний клас (#1399). Перевіряє справжній бінарник bazar і справжній fpc
# на тимчасових теках: збірка, кеш, відкат файлів у джерелах, відмови.
#
# Хост-залежне (рівень ISA цього CPU) не перевіряється: пакет збирається під v1,
# який підтримує будь-який x86-64.
#
# Запуск: sh tests/test-bazar-build-cli.sh   (потрібен fpc; змінна FPC задає інший)

set -eu

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$repo"

bin=./tools/pascal/bazar
fpc=${FPC:-fpc}
fails=0
checks=0

pass() { checks=$((checks + 1)); echo "  PASS  $*"; }
fail() { checks=$((checks + 1)); fails=$((fails + 1)); echo "  FAIL  $*" >&2; }

command -v "$fpc" >/dev/null 2>&1 || { echo "потрібен fpc (змінна FPC)" >&2; exit 1; }
[ -x "$bin" ] || make -C tools/pascal bazar >/dev/null

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# bazar — суміш кодувань: частина модулів уже KOI8-U (ADR 0046), частина ще
# UTF-8. Тому звіряємо і сирий вивід, і перекодований: шаблон збігається з тим
# кодуванням, у якому його написано. Код виходу команди зберігається, інакше
# `if out=$(...)` завжди бачив би успіх.
command -v iconv >/dev/null 2>&1 || { echo "потрібен iconv: межа KOI8-U -> UTF-8" >&2; exit 1; }
run() {
  RC=0
  "$@" >"$work/.last" 2>&1 || RC=$?
  cat "$work/.last"
  # Перекодовуємо ПО РЯДКАХ: суцільний iconv спиняється на першому байті не з
  # KOI8-U, і тоді хвіст виводу губиться разом із шаблоном, який шукаємо.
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

# Хеш джерел до збірок: build не має лишати нічого в теці джерел.
before=$(ls -A "$src" | tr '\n' ' ')

# 1. build збирає, пакує, ставить.
store="$work/store"
if out=$(run "$bin" build "$src" smoke.lpr --fpc "$fpc" --root "$store"); then
  pass 'build: успіх'
else
  fail "build завершився помилкою: $out"
fi
case $out in
  *'зібрано: cli-smoke-1.0 для x86-64-v1'*) pass 'build: повідомляє клас v1' ;;
  *) fail "build: немає рядка про клас v1: $out" ;;
esac
ls -d "$store"/cli-smoke-1.0-* >/dev/null 2>&1 && pass 'build: пакет у сховищі' ||
  fail 'build: пакета нема в сховищі'
ls "$store"/.build-cache/v1-*.nar >/dev/null 2>&1 && pass 'build: NAR у .build-cache' ||
  fail 'build: нема NAR у .build-cache'
after=$(ls -A "$src" | tr '\n' ' ')
[ "$before" = "$after" ] && pass 'build: тека джерел без залишків (бінарник, meta)' ||
  fail "build: у джерелах лишилось зайве: до=[$before] після=[$after]"

# 2. Повторна збірка бере кеш.
if out=$(run "$bin" build "$src" smoke.lpr --fpc "$fpc" --root "$store"); then
  case $out in
    *'кеш: v1-'*) pass 'build: повторний запуск бере кеш' ;;
    *) fail "build: повторний запуск не з кешу: $out" ;;
  esac
  case $out in
    *'FPC'*'компіляц'*|*'Compiling'*) fail "build: повторний запуск знову компілює: $out" ;;
    *) pass 'build: повторний запуск не викликає компілятор' ;;
  esac
else
  fail "повторний build завершився помилкою: $out"
fi

# 3. install --variants: без готового варіанта і без джерел це відмова, сховище не створюється.
store2="$work/store2"
if out=$(run "$bin" install --variants "$work/variants" cli-smoke-1.0 --root "$store2"); then
  fail "install --variants без варіанта й джерел мав відмовити: $out"
else
  pass 'install --variants: без варіанта й джерел відмова'
fi
[ ! -e "$store2" ] && pass 'install --variants: відмова нічого не створила' ||
  fail 'install --variants: відмова створила сховище'

# 4. З --source/--project збирає з джерел.
store3="$work/store3"
if out=$(run "$bin" install --variants "$work/variants" cli-smoke-1.0 \
    --source "$src" --project smoke.lpr --fpc "$fpc" --root "$store3"); then
  case $out in
    *'локальна збірка з джерел для cli-smoke-1.0'*) pass 'install --variants: збирає з джерел' ;;
    *) fail "install --variants: немає ознаки локальної збірки: $out" ;;
  esac
  ls -d "$store3"/cli-smoke-1.0-* >/dev/null 2>&1 && pass 'install --variants: пакет у сховищі' ||
    fail 'install --variants: пакета нема в сховищі'
else
  fail "install --variants --source завершився помилкою: $out"
fi

# 4a. Локально зібраний NAR не має підпису видавця: --require-signature і --hash відхиляються
#     до компіляції, нічого не ставиться.
mkdir "$work/keys"
rc=0
out=$(run "$bin" install --variants "$work/variants" cli-smoke-1.0 --source "$src" --project smoke.lpr \
  --fpc "$fpc" --trusted-keys "$work/keys" --require-signature --root "$work/store8") || rc=$?
[ "$rc" -ne 0 ] && pass 'install --variants --require-signature: локальна збірка відхилена' ||
  fail "локальна збірка без підпису пройшла попри --require-signature: $out"
case $out in
  *'відмова через --require-signature'*) pass 'локальна збірка: причина про підпис' ;;
  *) fail "локальна збірка: причина не про підпис: $out" ;;
esac
[ ! -e "$work/store8" ] && pass 'відмова через підпис нічого не створила' || fail 'відмова через підпис створила сховище'
rc=0
out=$(run "$bin" install --variants "$work/variants" cli-smoke-1.0 --source "$src" --project smoke.lpr \
  --fpc "$fpc" --hash abcdef0 --root "$work/store9") || rc=$?
[ "$rc" -ne 0 ] && pass 'install --variants --hash: локальна збірка відхилена' ||
  fail "локальна збірка пройшла попри --hash: $out"
[ ! -e "$work/store9" ] && pass 'відмова через --hash нічого не створила' || fail 'відмова через --hash створила сховище'

# 5. Інше ім'я пакета, ніж у джерелах: відмова.
if out=$(run "$bin" install --variants "$work/variants" other-pkg-1.0 \
    --source "$src" --project smoke.lpr --fpc "$fpc" --root "$work/store4"); then
  fail "install --variants: чужі джерела для іншого пакета мали відмовити: $out"
else
  case $out in
    *'очікувався other-pkg-1.0'*) pass 'install --variants: джерела іншого пакета відхилено' ;;
    *) fail "install --variants: відмова без причини про пакет: $out" ;;
  esac
fi

# 6. Хибні поєднання параметрів: код 2 (Usage) або помилка, і нічого не будується.
expect_usage() {
  name=$1
  shift
  rc=0
  "$bin" "$@" >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] && pass "$name: код 2" || fail "$name: очікувався код 2, отримано $rc"
}
expect_failure() {
  name=$1
  shift
  rc=0
  "$bin" "$@" >/dev/null 2>&1 || rc=$?
  [ "$rc" -ne 0 ] && pass "$name: відмова" || fail "$name: мав відмовити"
}
expect_usage '--source без --variants' install x.nar --source "$src" --project smoke.lpr --root "$work/s5"
expect_usage '--fpc для install без --variants' install x.nar --fpc "$fpc" --root "$work/s5"
expect_usage 'build --hash' build "$src" smoke.lpr --hash abcdef0 --root "$work/s5"
expect_usage 'list --cpu-level' list --cpu-level v1 --root "$store"
expect_failure '--source без --project' install --variants "$work/variants" p-1.0 --source "$src" --root "$work/s5"
expect_failure 'відсутній компілятор' build "$src" smoke.lpr --fpc "$work/нема/fpc" --root "$work/s6"
expect_failure 'проєкт зі шляхом' build "$src" ../smoke.lpr --fpc "$fpc" --root "$work/s6"
# Клас v2, а package.card каже v1: ціль має збігатися з карткою.
rc=0
out=$(run "$bin" build "$src" smoke.lpr --cpu-level v2 --fpc "$fpc" --root "$work/s7") || rc=$?
[ "$rc" -ne 0 ] && pass 'build --cpu-level v2 для hw=v1: відмова' || fail "build --cpu-level v2 для hw=v1 мав відмовити: $out"
case $out in
  *'не збігається з вибраною ціллю'*) pass 'build: відмова саме через розбіжність класу з карткою' ;;
  *) fail "build --cpu-level v2: причина не про розбіжність класу: $out" ;;
esac
[ ! -e "$work/s7"/cli-smoke-1.0-* ] 2>/dev/null && pass 'build: відмова не поставила пакет' ||
  fail 'build: пакет поставлено попри відмову'

after=$(ls -A "$src" | tr '\n' ' ')
[ "$before" = "$after" ] && pass 'після всіх запусків тека джерел без змін' ||
  fail "тека джерел змінилась: до=[$before] після=[$after]"

echo "перевірок: $checks, невдач: $fails"
[ "$fails" -eq 0 ] || exit 1
echo BAZAR_BUILD_CLI_OK
