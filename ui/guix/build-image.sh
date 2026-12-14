#!/bin/sh
# SPDX-License-Identifier: LicenseRef-Volnist
#
# Збирає образ QEMU і кладе його в ui/build з версією у вигляді дати й часу,
# щоб образи не плутались і впорядковувались за назвою:
#
#   vyshnia-РРРРММДД-ГГххсс[-мітка].qcow2   і поруч .sha256 та .info
#
#   ui/guix/build-image.sh dock-hover      # мітка необов'язкова
#
# Час місцевий (початок збірки). У файлі .info записано коміт, з якого зібрано,
# і чи були в `ui` незакомічені зміни (тоді образ не відтворити лише з коміту).
# Запускати там, де працює Guix (у WSL: wsl -d Ubuntu-24.04 -u root -- ...) на
# ревізії з channels (див. ui/README.md).
set -eu

label="${1:-}"
case "$label" in
  *[!A-Za-z0-9._-]*) echo "мітка: лише літери, цифри, . _ -" >&2; exit 2 ;;
esac

root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root"
stamp="$(date +%Y%m%d-%H%M%S)"
name="vyshnia-$stamp"
if [ -n "$label" ]; then name="$name-$label"; fi
out="ui/build/$name.qcow2"
if [ -e "$out" ]; then echo "уже є: $out" >&2; exit 1; fi
mkdir -p ui/build

sha="$(git rev-parse --short=8 HEAD)"
dirty="чисте дерево"
if [ -n "$(git status --porcelain -- ui)" ]; then dirty="були незакомічені зміни в ui"; fi

img="$(guix system image -L "$root" --image-type=qcow2 ui/guix/vyshnia-os.scm | tail -n 1)"
cp "$img" "$out"
chmod u+w "$out"
( cd ui/build && sha256sum "$name.qcow2" > "$name.qcow2.sha256" )
printf 'коміт: %s\nдерево: %s\n' "$sha" "$dirty" > "ui/build/$name.info"
echo "$out"
