#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 WSM Desktop authors
#
# Нативне перекодування SHA-256 у Nix base32.
#
# Цей файл викликає .github/workflows/bazar.yml («Verify native Nix base32
# command»), але його не було в репозиторії: крок падав з
# «cannot open tests/test-bazar-nix-base32.sh» на кожному прогоні.
#
# Перевіряємо не «щось запустилось», а два опубліковані вектори:
# SHA-256("") і SHA-256("abc") у Nix base32. Якщо перекодування зіпсується,
# Guix мовчки не знайде замінників, і ніхто не зрозуміє чому.

set -eu

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$repo"

fail() {
  echo "test-bazar-nix-base32: $*" >&2
  exit 1
}

make -C tools/pascal bazar-narinfo-selftest >/dev/null \
  || fail "самотест bazar_narinfo не збирається або падає"

command -v iconv >/dev/null 2>&1 || fail "потрібен iconv: межа KOI8-U -> UTF-8"

# Самотест друкує рідним KOI8-U (ADR 0046), а цей файл — UTF-8. Межа явна:
# перекодовуємо вивід перед звіркою, інакше рядок «усі перевірки пройдено»
# ніколи не збігається і перевірка падає на здоровому прогоні.
raw=$(mktemp) || fail "немає тимчасового файлу"
trap 'rm -f "$raw"' EXIT
./tools/pascal/bazar-narinfo-selftest > "$raw" \
  || fail "самотест bazar_narinfo повернув помилку"
out=$(iconv -f KOI8-U -t UTF-8 < "$raw") \
  || fail "вивід самотесту не є KOI8-U"

case $out in
  *"усі перевірки пройдено"*) : ;;
  *) fail "самотест не підтвердив успіх: $out" ;;
esac

echo "test-bazar-nix-base32: OK"
