#!/bin/sh
# SPDX-License-Identifier: LicenseRef-Volnist
#
# Збирає образ QEMU і кладе його в ui/build під версійною назвою, щоб образи не
# плутались: vyshnia-<мітка>-<коміт>[-dirty].qcow2 поруч із файлом .sha256.
#
#   ui/guix/build-image.sh m3b-dock-hover
#
# Запускати там, де працює Guix (у WSL: wsl -d Ubuntu-24.04 -u root -- ...), із
# ревізією з channels (див. ui/README.md). Коміт у назві це HEAD; суфікс -dirty
# означає, що у робочому дереві були незакомічені зміни, тож образ не відтворити
# з одного лише коміту.
set -eu

label="${1:?потрібна мітка, наприклад m3b-dock-hover}"
case "$label" in
  *[!A-Za-z0-9._-]*|'') echo "мітка: лише літери, цифри, . _ -" >&2; exit 2 ;;
esac

root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root"
sha="$(git rev-parse --short=8 HEAD)"
if [ -n "$(git status --porcelain -- ui)" ]; then sha="$sha-dirty"; fi

out="ui/build/vyshnia-$label-$sha.qcow2"
if [ -e "$out" ]; then echo "уже є: $out (змініть мітку)" >&2; exit 1; fi
mkdir -p ui/build

img="$(guix system image --image-type=qcow2 ui/guix/vyshnia-os.scm | tail -n 1)"
cp "$img" "$out"
chmod u+w "$out"
( cd ui/build && sha256sum "$(basename "$out")" > "$(basename "$out").sha256" )
echo "$out"
