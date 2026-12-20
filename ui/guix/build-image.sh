#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Збира╓ образ QEMU ╕ кладе його в ui/build з верс╕╓ю у вигляд╕ дати й часу,
# щоб образи не плутались ╕ впорядковувались за назвою:
#
#   vyshnia-РРРРММДД-ГГххсс[-м╕тка].qcow2   ╕ поруч .sha256 та .info
#
#   ui/guix/build-image.sh dock-hover      # м╕тка необов'язкова
#
# Час м╕сцевий (початок зб╕рки). Типово образ збира╓ться з КАНАЛУ WSM р╕вно за
# ком╕том HEAD (docs/GUIX-CHANNEL.md): так в╕н в╕дтворю╓ться з ком╕ту. У файл╕ .info
# записано ком╕т ╕ джерело. VY_FROM_TREE=1 збира╓ з робочого дерева.
# Запускати там, де працю╓ Guix (у WSL: wsl -d Ubuntu-24.04 -u root -- ...) на
# рев╕з╕╖ з channels (див. ui/README.md).
set -eu

label="${1:-}"
case "$label" in
  *[!A-Za-z0-9._-]*) echo "м╕тка: лише л╕тери, цифри, . _ -" >&2; exit 2 ;;
esac

root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root"
stamp="$(date +%Y%m%d-%H%M%S)"
name="vyshnia-$stamp"
if [ -n "$label" ]; then name="$name-$label"; fi
out="ui/build/$name.qcow2"
if [ -e "$out" ]; then echo "уже ╓: $out" >&2; exit 1; fi
mkdir -p ui/build

sha="$(git rev-parse --short=8 HEAD)"
full="$(git rev-parse HEAD)"

if [ "${VY_FROM_TREE:-}" = 1 ]; then
  # Запасний режим: збирати з робочого дерева (швидко, але б╕ти виконання файл╕в
  # залежать в╕д диска, тому образ не зб╕га╓ться з тим, що дав би канал).
  dirty="чисте дерево"
  if [ -n "$(git status --porcelain -- ui wsm)" ]; then dirty="були незаком╕чен╕ зм╕ни в ui чи wsm"; fi
  src="робоче дерево"
  img="$(guix system image -L "$root" --image-type=qcow2 ui/guix/vyshnia-os.scm | tail -n 1)"
else
  # Типово: з каналу WSM р╕вно за ком╕том HEAD. Робоче дерево не чита╓ться, тож
  # образ в╕дтворю╓ться лише з ком╕ту, а незаком╕чен╕ зм╕ни в нього не потрапляють.
  if [ -n "$(git status --porcelain -- ui wsm)" ]; then
    echo "╓ незаком╕чен╕ зм╕ни в ui чи wsm: вони не потраплять в образ з каналу." >&2
    echo "Заком╕тьте ╖х або задайте VY_FROM_TREE=1 для зб╕рки з дерева." >&2
    exit 1
  fi
  dirty="чисте дерево (з каналу, робоче дерево не читалось)"
  src="канал WSM, ком╕т $sha"
  # Guix lock чита╓мо з ком╕ченого дерева, а не з робочого файлу.
  # Так незаком╕чена зм╕на channels.lock.scm не п╕дм╕нить фактичний input.
  guix_commit="$(git show HEAD:channels.lock.scm | sed -n 's/.*(commit "\([0-9a-f]*\)").*/\1/p' | head -n 1)"
  if [ -z "$guix_commit" ]; then echo "нема╓ commit у channels.lock.scm (HEAD)" >&2; exit 1; fi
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
 ;; Канал WSM ще без автентиф╕кац╕╖ (нема╓ п╕дписаного introduction), тому
 ;; нижче явний --disable-authentication; Guix лиша╓ться автентиф╕кованим
 ;; лише за введенням вище, але прапорець д╕╓ на вс╕ канали одразу.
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
printf 'ком╕т: %s\nдерево: %s\nджерело: %s\n' "$sha" "$dirty" "$src" > "ui/build/$name.info"
echo "$out"
