#!/usr/bin/env bash
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Кеш bazar: наші пакети як NAR.xz із narinfo, перевірені встановленням.
# Narinfo без підпису: ключа раннер не має.
#
# Вжиток: build-bazar-cache.sh ТЕКА-КЕШУ [fpc-3.3.1.nar.xz] [KERNEL_OUT]
# Потрібен fpc 3.3.1 у PATH; KERNEL_OUT - результат kernel/build-uefi-image.sh.
set -euo pipefail

# Keep the failing command visible in CI; set -E propagates ERR into functions.
set -E
on_error() {
  local status=$?
  printf 'Bazar cache: збій у рядку %s (код %s): %s\n' "$1" "$status" "$2" >&2
  exit "$status"
}
trap 'on_error "$LINENO" "$BASH_COMMAND"' ERR

repo=$(cd "$(dirname "$0")/.." && pwd)
rm -rf "$1"; mkdir -p "$1"
cache=$(cd "$1" && pwd)
fpc_xz=${2:-}
kernel_out=${3:-}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$repo"

make -C tools/pascal bazar bazar-cache wsm-gen-vyshneva-theme-selftest FPC=fpc >"$work/make.log" 2>&1 || { cat "$work/make.log" >&2; exit 1; }
bazar="$repo/tools/pascal/bazar"
entry="$repo/tools/pascal/bazar-cache"
selected_packages="$cache/selected-packages.txt"
: > "$selected_packages"

LAST_PACKAGE_ID=''
add() { # ІМ'Я-ВЕРСІЯ NAR
  local id info
  xz -T0 -6 -c "$2" > "$work/transport.xz"
  read -r id info < <("$entry" "$2" "$work/transport.xz" "$1" "$cache")
  LAST_PACKAGE_ID="$id"
  # Той самий шлях, що й у людини: розпакувати, звірити з narinfo, встановити.
  xz -dc "$cache/nar/$id.nar.xz" > "$work/$1.nar"
  "$bazar" install "$work/$1.nar" --root "$work/store" --narinfo "$cache/$info" >&2
  test -d "$work/store/$id"
  if grep -Fxq "$id" "$selected_packages"; then
    echo "повторний ID у виборі пакетів: $id" >&2
    exit 1
  fi
  printf '%s\n' "$id" >> "$selected_packages"
  rm "$work/$1.nar"
  printf '%s %s\n' "$id" "$info" >> "$cache/index.txt"
}

pack() { # ІМ'Я-ВЕРСІЯ ТЕКА
  "$bazar" pack "$2" "$work/pack.nar" >&2
  add "$1" "$work/pack.nar"
  rm "$work/pack.nar"
}

mkdir -p "$work/bazar/bin" "$work/vyshnia/bin" "$work/units"
cp "$bazar" "$work/bazar/bin/bazar"
fpc -Mobjfpc -Sh -O2 -FU"$work/units" -Fuui/src -Fuui/tools -Futools/pascal \
  -o"$work/vyshnia/bin/vyshnia" ui/src/vyshnia_m0.lpr >"$work/vy.log" 2>&1 || { cat "$work/vy.log" >&2; exit 1; }
"$work/vyshnia/bin/vyshnia" --selftest >"$work/selftest.log" 2>&1 || { tail -30 "$work/selftest.log" >&2; exit 1; }
rm -f "$work/vyshnia/bin/"*.o

pack bazar-0.1.0 "$work/bazar"
pack vyshnia-0.1.0 "$work/vyshnia"
vyshnia_id="$LAST_PACKAGE_ID"
theme_pkg="$work/vyshneva-theme"
theme_root="$theme_pkg/share/vyshnia/themes/vyshneva"
mkdir -p "$theme_root"
# package.card and icon.txt stay at the package root. Theme payload belongs
# under the runtime lookup path consumed by ThemeBazarDirs.
cp ui/packages/vyshneva-theme/package.card.in "$theme_pkg/package.card.in"
cp ui/packages/vyshneva-theme/icon.txt "$theme_pkg/icon.txt"
cp ui/packages/vyshneva-theme/font.txt "$theme_root/font.txt"
cp ui/packages/vyshneva-theme/theme.conf "$theme_root/theme.conf"
cp -a ui/packages/vyshneva-theme/icons "$theme_root/icons"
sed "s/@VYSHNIA_PACKAGE_ID@/$vyshnia_id/g" "$theme_pkg/package.card.in" > "$theme_pkg/package.card"
rm "$theme_pkg/package.card.in"
pack vyshneva-theme-0.1.0 "$theme_pkg"
theme_root="$work/store/$LAST_PACKAGE_ID/share/vyshnia/themes/vyshneva"
for resource in theme.conf font.txt icons/commander.txt icons/vyshnia.txt; do
  if [ ! -s "$theme_root/$resource" ]; then
    echo "Bazar cache: missing installed theme resource: $theme_root/$resource" >&2
    find "$work/store/$LAST_PACKAGE_ID" -maxdepth 5 -type f -print >&2
    exit 1
  fi
done
pack hodynnyk-1.0 ui/packages/hodynnyk
# Наші інструменти системи: по пакету на кожен, зібрані тим самим FPC.
tool() { # ІМ'Я-ПАКЕТА БІНАРНИК...
  local name=$1 dir="$work/$1/bin" bin
  shift
  mkdir -p "$dir"
  for bin in "$@"; do
    test -x "$bin"
    cp "$bin" "$dir/"
  done
  pack "$name-0.1.0" "$work/$name"
}

make -C tools/pascal wsm-hwcheck wsm-preflight wsm-profile wsm-classify wsm-partition \
  wsm-install wsm-komora wsm-gpt-image bazar-source wsm-wasi-run FPC=fpc \
  >"$work/tools.log" 2>&1 || { cat "$work/tools.log" >&2; exit 1; }
mkdir -p "$work/kistochka-units" "$work/kistochka-bin"
fpc -Mobjfpc -Sh -O2 -FU"$work/kistochka-units" -FE"$work/kistochka-bin" -okistochka \
  tools/pascal/kistochka/kistochka.lpr >"$work/kist.log" 2>&1 || { cat "$work/kist.log" >&2; exit 1; }

tool kistochka "$work/kistochka-bin/kistochka"
for t in wsm-hwcheck wsm-preflight wsm-profile wsm-classify wsm-partition wsm-install bazar-source; do
  tool "$t" "tools/pascal/$t"
done
tool komora tools/pascal/wsm-komora tools/pascal/wsm-gpt-image
tool wsm-wasi-run build/fpc/wsm_wasi_run

# Пакети джерел: фреймворк і редактор, окремих програм вони поки не мають.
sources() { # ІМ'Я-ПАКЕТА МОДУЛЬ...
  local name=$1 dir="$work/$1/share/fpc/$1" unit
  shift
  mkdir -p "$dir"
  for unit in "$@"; do
    cp "ui/src/$unit.pas" "$dir/"
  done
  pack "$name-0.1.0" "$work/$name"
}

sources krona vy_krona vy_actions vy_action_dispatch
# "Крона" самодостатня: перевіряємо, що збирається лише зі свого пакета.
mkdir -p "$work/krona-units"
fpc -Mobjfpc -Sh -Fu"$work/krona/share/fpc/krona" -FU"$work/krona-units" -FE"$work/krona-units" \
  "$work/krona/share/fpc/krona/vy_krona.pas" >"$work/krona.log" 2>&1 || { cat "$work/krona.log" >&2; exit 1; }
# "Листочок" працює всередині "Вишні"; тут його власні модулі.
sources lystochok vy_editor vy_editor_host vy_editbuf vy_editfile vy_wirth vy_fpc_diag

# Майстерня значків і шрифту: три програми разом із їхніми джерелами даних.
mkdir -p "$work/maisternia-units" "$work/maisternia/bin" "$work/maisternia/share/maisternia"
for src in tools/pascal/wsm_gen_icons.pas ui/tools/gen_font.lpr ui/tools/icon_workbench.pas; do
  name=$(basename "${src%.*}")
  fpc -Mobjfpc -Sh -O2 -Fuui/tools -Fuui/src -Futools/pascal -FU"$work/maisternia-units" \
    -FE"$work/maisternia/bin" -o"$name" "$src" >"$work/maisternia.log" 2>&1 || { cat "$work/maisternia.log" >&2; exit 1; }
done
rm -f "$work"/maisternia/bin/*.o "$work"/maisternia/bin/*.ppu
cp ui/fonts/vyshneva.txt ui/tools/icon-editor-template.html "$work/maisternia/share/maisternia/"
pack maisternia-0.1.0 "$work/maisternia"

# Pascal-програми з wsm-lazarus: джерелами, бо вікнам потрібен Lazarus (LCL).
if [ -n "${WSM_LAZARUS_DIR:-}" ]; then
  for part in src gui ide tui packages; do
    test -d "$WSM_LAZARUS_DIR/$part"
    dir="$work/lazarus-$part/share/fpc/wsm-lazarus"
    mkdir -p "$dir"
    cp -R "$WSM_LAZARUS_DIR/$part" "$dir/"
    cp "$WSM_LAZARUS_DIR/LICENSE" "$dir/"
    pack "wsm-lazarus-$part-0.1.0" "$work/lazarus-$part"
  done
fi

if [ -n "$fpc_xz" ]; then
  xz -dc "$fpc_xz" > "$work/fpc.nar"
  add fpc-3.3.1 "$work/fpc.nar"
fi

if [ -n "$kernel_out" ]; then
  kernel_out=$(cd "$kernel_out" && pwd)
  test -s "$kernel_out/kernel-x86_64"
  test -s "$kernel_out/embedded-bootloader-config.bin"
  test -s "$repo/kernel/boot/BOOTX64.EFI"
  mkdir -p "$work/wsm-kernel/EFI/BOOT"
  cp "$repo/kernel/boot/BOOTX64.EFI" "$work/wsm-kernel/EFI/BOOT/BOOTX64.EFI"
  cp "$kernel_out/kernel-x86_64" "$work/wsm-kernel/kernel-x86_64"
  cp "$kernel_out/embedded-bootloader-config.bin" "$work/wsm-kernel/bootloader-config.bin"
  pack kernel-0.1.0 "$work/wsm-kernel"
fi

printf 'StoreDir: /bazar\nWantMassQuery: 1\nPriority: 40\n' > "$cache/nix-cache-info"
# GitHub не приймає в гілку файли від 100 МіБ.
test -z "$(find "$cache" -type f -size +99M)"
cat "$cache/index.txt"
