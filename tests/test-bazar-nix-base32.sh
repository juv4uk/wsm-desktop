#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 WSM Desktop authors
#
# Нативне перекодування SHA-256 у Nix base32.
#
# Цей файл виклика╓ .github/workflows/bazar.yml ("Verify native Nix base32
# command"), але його не було в репозитор╕╖: крок падав з
# "cannot open tests/test-bazar-nix-base32.sh" на кожному прогон╕.
#
# Перев╕ря╓мо не "щось запустилось", а два опубл╕кован╕ вектори:
# SHA-256("") ╕ SHA-256("abc") у Nix base32. Якщо перекодування з╕псу╓ться,
# Guix мовчки не знайде зам╕нник╕в, ╕ н╕хто не зрозум╕╓ чому.

set -eu

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$repo"

fail() {
  echo "test-bazar-nix-base32: $*" >&2
  exit 1
}

make -C tools/pascal bazar-narinfo-selftest >/dev/null \
  || fail "самотест bazar_narinfo не збира╓ться або пада╓"

out=$(./tools/pascal/bazar-narinfo-selftest) \
  || fail "самотест bazar_narinfo повернув помилку"

# Джерела самотесту ф╕зично в KOI8-U (ADR 0046), а цей файл - UTF-8, тож
# кириличний шаблон не зб╕га╓ться з жодним байтом виводу. Беремо ASCII-частину
# машинного рядка: "bazar_narinfo selftest: 0" означа╓ р╕вно нуль збо╖в.
case $out in
  *"bazar_narinfo selftest: 0"*) : ;;
  *) fail "самотест не п╕дтвердив нуль збо╖в: $out" ;;
esac

echo "test-bazar-nix-base32: OK"
