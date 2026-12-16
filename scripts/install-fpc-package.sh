#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Ставить наш пакет FPC 3.3.1 менеджером bazar і налаштовує компілятор.
#
# Вжиток: install-fpc-package.sh ТЕКА-З-ПАКЕТОМ КОРІНЬ-СХОВИЩА
# Друкує рядки КЛЮЧ=значення: FPC_PREFIX і PPC_CONFIG_PATH.
set -euo pipefail

dist=$(cd "$1" && pwd)
root=$(mkdir -p "$2" && cd "$2" && pwd)

(cd "$dist" && grep -E ' (bazar|fpc-3\.3\.1\.nar\.xz)$' SHA256SUMS | sha256sum -c - >&2)
chmod +x "$dist/bazar"
xz -dkf "$dist/fpc-3.3.1.nar.xz"
"$dist/bazar" install "$dist/fpc-3.3.1.nar" --root "$root" >&2
rm "$dist/fpc-3.3.1.nar"
prefix=$(find "$root" -mindepth 1 -maxdepth 1 -type d -name 'fpc-3.3.1-*' -print -quit)
test -n "$prefix"

cfg="$root/fpc-cfg"
mkdir -p "$cfg"
{
  echo "-Fu$prefix/lib/fpc/\$fpcversion/units/\$fpctarget"
  echo "-Fu$prefix/lib/fpc/\$fpcversion/units/\$fpctarget/*"
  echo "-Fl$(dirname "$(gcc -print-libgcc-file-name)")"
  echo "-Fl/usr/lib/x86_64-linux-gnu"
} > "$cfg/fpc.cfg"

echo "FPC_PREFIX=$prefix"
echo "PPC_CONFIG_PATH=$cfg"
