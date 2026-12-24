#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Збирає образ QEMU і кладе його в ui/build з версією у вигляді дати й часу,
# щоб образи не плутались і впорядковувались за назвою:
#
#   vyshnia-РРРРММДД-ГГххсс[-мітка].qcow2   і поруч .sha256 та .info
#
#   ui/guix/build-image.sh dock-hover      # мітка необов'язкова
#
# Час місцевий (початок збірки). Типово образ збирається з КАНАЛУ WSM рівно за
# комітом HEAD (docs/GUIX-CHANNEL.md): так він відтворюється з коміту. У файлі .info
# записано коміт і джерело. VY_FROM_TREE=1 збирає з робочого дерева.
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
full="$(git rev-parse HEAD)"

if [ "${VY_FROM_TREE:-}" = 1 ]; then
  # Запасний режим: збирати з робочого дерева (швидко, але біти виконання файлів
  # залежать від диска, тому образ не збігається з тим, що дав би канал).
  dirty="чисте дерево"
  if [ -n "$(git status --porcelain -- ui wsm)" ]; then dirty="були незакомічені зміни в ui чи wsm"; fi
  src="робоче дерево"
  img="$(guix system image -L "$root" --image-type=qcow2 ui/guix/vyshnia-os.scm | tail -n 1)"
else
  # Типово: з каналу WSM рівно за комітом HEAD. Робоче дерево не читається, тож
  # образ відтворюється лише з коміту, а незакомічені зміни в нього не потрапляють.
  if [ -n "$(git status --porcelain -- ui wsm)" ]; then
    echo "є незакомічені зміни в ui чи wsm: вони не потраплять в образ з каналу." >&2
    echo "Закомітьте їх або задайте VY_FROM_TREE=1 для збірки з дерева." >&2
    exit 1
  fi
  dirty="чисте дерево (з каналу, робоче дерево не читалось)"
  src="канал WSM, коміт $sha"
  # Guix lock читаємо з коміченого дерева, а не з робочого файлу.
  # Так незакомічена зміна channels.lock.scm не підмінить фактичний input.
  guix_commit="$(git show HEAD:channels.lock.scm | sed -n 's/.*(commit "\([0-9a-f]*\)").*/\1/p' | head -n 1)"
  if [ -z "$guix_commit" ]; then echo "немає commit у channels.lock.scm (HEAD)" >&2; exit 1; fi
  src="$src; Guix $guix_commit"
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  cat > "$tmp/channels.scm" <<EOT
(list
 (channel
  (name 'guix)
  (url "https://git.guix.gnu.org/guix.git")
  (branch #f)
  (commit "$guix_commit")
  (introduction
   (make-channel-introduction
    "9edb3f66fd807b096b48283debdcddccfea34bad"
    (openpgp-fingerprint
     "BBB0 2DDF 2CEA F6A8 0D1D  E643 A2A0 6DF2 A33A 54FA"))))
 ;; Канал WSM ще без автентифікації (немає підписаного introduction), тому
 ;; нижче явний --disable-authentication; Guix лишається автентифікованим
 ;; лише за введенням вище, але прапорець діє на всі канали одразу.
 (channel
  (name 'wsm)
  (url "file://$root")
  (commit "$full")))
EOT
  img="$(guix time-machine -C "$tmp/channels.scm" --disable-authentication -- \
         system image --image-type=qcow2 ui/guix/vyshnia-os.scm | tail -n 1)"
fi
cp "$img" "$out"
chmod u+w "$out"
( cd ui/build && sha256sum "$name.qcow2" > "$name.qcow2.sha256" )
printf 'коміт: %s\nдерево: %s\nджерело: %s\n' "$sha" "$dirty" "$src" > "ui/build/$name.info"
echo "$out"
