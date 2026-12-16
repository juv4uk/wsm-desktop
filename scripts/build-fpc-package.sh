#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Наш пакет FPC 3.3.1: збірка із закріплених сирців і пакування менеджером bazar.
# Коміт той самий, що в wsm/packages/fpc-trunk.scm. Початковий компілятор — fpc 3.2.2 раннера.
# Free Pascal зберігає власні ліцензії (GPL-2.0+, LGPL-2.0+ з винятком); вони йдуть у пакеті.
#
# Вжиток: build-fpc-package.sh РОБОЧА-ТЕКА ТЕКА-ВИХОДУ
set -euo pipefail

work=$(mkdir -p "$1" && cd "$1" && pwd)
dist=$(mkdir -p "$2" && cd "$2" && pwd)
repo=$(cd "$(dirname "$0")/.." && pwd)
commit=$(sed -n 's/^(define %fpc-trunk-commit "\([0-9a-f]\{40\}\)")$/\1/p' "$repo/wsm/packages/fpc-trunk.scm")
test -n "$commit"
src="$work/source"
prefix="$work/fpc-3.3.1"

git init -q "$src"
git -C "$src" fetch -q --depth 1 https://gitlab.com/freepascal.org/fpc/source.git "$commit"
git -C "$src" checkout -q --detach FETCH_HEAD
test "$(git -C "$src" rev-parse HEAD)" = "$commit"
# Сирці до чистого дерева: GPL вимагає віддавати їх разом із бінарниками.
git -C "$src" archive --prefix="fpc-source-${commit:0:7}/" HEAD | xz -T0 > "$dist/fpc-source-${commit:0:7}.tar.xz"

make -C "$src" all FPC="$(command -v fpc)" NOGDB=1 > "$work/make-all.log" 2>&1 || { tail -60 "$work/make-all.log"; exit 1; }
make -C "$src" install FPC="$src/compiler/ppcx64" INSTALL_PREFIX="$prefix" NOGDB=1 > "$work/make-install.log" 2>&1 || { tail -60 "$work/make-install.log"; exit 1; }

# Пакет мусить переїжджати в /bazar/<id>, тому абсолютних посилань у ньому бути не може.
find "$prefix" -type l -lname '/*' | while read -r link; do
  ln -sfn "$(realpath --relative-to="$(dirname "$link")" "$(readlink "$link")")" "$link"
done
test -x "$prefix/bin/ppcx64" || ln -s ../lib/fpc/3.3.1/ppcx64 "$prefix/bin/ppcx64"

mkdir -p "$prefix/share/licenses/fpc"
(cd "$src" && find . -maxdepth 2 -name 'COPYING*' -exec cp --parents {} "$prefix/share/licenses/fpc/" \;)
printf 'Free Pascal 3.3.1, сирці: https://gitlab.com/freepascal.org/fpc/source.git коміт %s\n' "$commit" \
  > "$prefix/share/licenses/fpc/SOURCE"

make -C "$repo/tools/pascal" bazar FPC=fpc > "$work/bazar.log" 2>&1 || { cat "$work/bazar.log"; exit 1; }
cp "$repo/tools/pascal/bazar" "$dist/bazar"
rm -f "$dist/fpc-3.3.1.nar" "$dist/fpc-3.3.1.nar.xz"
"$dist/bazar" pack "$prefix" "$dist/fpc-3.3.1.nar"
xz -T0 -6 "$dist/fpc-3.3.1.nar"
(cd "$dist" && sha256sum bazar fpc-3.3.1.nar.xz "fpc-source-${commit:0:7}.tar.xz" > SHA256SUMS)
