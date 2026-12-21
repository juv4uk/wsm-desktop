#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Ставить закріплений FPC 3.3.1 локально - з того самого пакета, який
# ставить CI. Компілятор не збирається з джерел: він лежить як
# release-артефакт цього репозиторію (тег fpc-3.3.1-9f09d0a), а хеші
# закріплені в scripts/fpc-package.sha256.
#
# Що робить:
#   1. бере `bazar` і `fpc-3.3.1.nar.xz` з пінованого релізу (або з кешу);
#   2. звіряє обидва файли з scripts/fpc-package.sha256;
#   3. ставить пакет через scripts/install-fpc-package.sh у локальний store;
#   4. готує карту CP21866 через scripts/prepare-fpc-koi8u-codepage.sh;
#   5. пише <work-dir>/env.sh і обгортку <work-dir>/bin/fpc.
#
# Мережа: потрібні рівно два хости - github.com (артефакти релізу) і
# raw.githubusercontent.com (карта CP21866). freepascal.org не потрібен:
# жоден крок не звертається до upstream FPC.
#
# Коди виходу:
#   0 - успіх
#   2 - помилка вжитку
#   3 - немає потрібного інструмента
#   4 - немає пакета або маніфесту
#   5 - не збігся хеш артефакту
#   6 - Bazar не поставив пакет
#   7 - карта CP21866 не готова (або лінкування не працює)
#   8 - немає прав на робочу теку
#   9 - мережа недоступна
set -eu
LC_ALL=C; export LC_ALL

release_tag=fpc-3.3.1-9f09d0a
release_base="https://github.com/juv4uk/wsm-desktop/releases/download/$release_tag"
expected_version=3.3.1
nar=fpc-3.3.1.nar.xz

fail() {
  code=$1
  shift
  printf 'BOOTSTRAP-LOCAL-FPC-FAIL[%s]: %s\n' "$code" "$*" >&2
  exit "$code"
}

say() { printf 'bootstrap-local-fpc: %s\n' "$*" >&2; }

usage() {
  cat <<'USAGE'
Вжиток: scripts/bootstrap-local-fpc.sh [--work-dir ТЕКА] [--dist ТЕКА]

  --work-dir ТЕКА  куди ставити FPC і писати env.sh
                   (типово: build/local-fpc)
  --dist ТЕКА      кеш артефактів: якщо bazar і fpc-3.3.1.nar.xz уже там,
                   завантаження пропускається (типово: <work-dir>/dist)
  -h, --help       ця довідка

Після успіху: . <work-dir>/env.sh, далі <work-dir>/bin/fpc.
USAGE
}

work_dir=
dist_dir=
while [ $# -gt 0 ]; do
  case $1 in
    --work-dir) [ $# -ge 2 ] || fail 2 "--work-dir потребує значення"; work_dir=$2; shift 2 ;;
    --work-dir=*) work_dir=${1#--work-dir=}; shift ;;
    --dist) [ $# -ge 2 ] || fail 2 "--dist потребує значення"; dist_dir=$2; shift 2 ;;
    --dist=*) dist_dir=${1#--dist=}; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; fail 2 "невідомий аргумент: $1" ;;
  esac
done

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P) \
  || fail 2 "не вдалося визначити корінь репозиторію"
manifest=$repo/scripts/fpc-package.sha256
installer=$repo/scripts/install-fpc-package.sh
codepage=$repo/scripts/prepare-fpc-koi8u-codepage.sh
[ -f "$manifest" ] || fail 4 "немає маніфесту хешів: $manifest"
[ -x "$installer" ] || fail 4 "немає встановлювача: $installer"
[ -x "$codepage" ] || fail 4 "немає підготовки карти CP21866: $codepage"

need() {
  command -v "$1" >/dev/null 2>&1 || fail 3 "немає "$1" - $2"
}

# xz розпаковує NAR; sha256sum звіряє хеші; gcc потрібен
# install-fpc-package.sh для `gcc -print-libgcc-file-name` (і тягне за
# собою libc6-dev, без якого лінкування падає на -lc/-ldl); iconv
# нормалізує діагностику Bazar.
need sha256sum "пакет coreutils"
need xz "пакет xz-utils"
need gcc "пакет gcc (разом із libc6-dev і binutils)"
need iconv "пакет libc-bin"

[ -n "$work_dir" ] || work_dir=$repo/build/local-fpc
[ -n "$dist_dir" ] || dist_dir=$work_dir/dist

mkdir -p "$work_dir" 2>/dev/null || fail 8 "не вдалося створити робочу теку: $work_dir"
[ -w "$work_dir" ] || fail 8 "робоча тека не доступна для запису: $work_dir"
work_dir=$(CDPATH= cd -- "$work_dir" && pwd -P)
[ -n "$dist_dir" ] || dist_dir=$work_dir/dist
mkdir -p "$dist_dir" 2>/dev/null || fail 8 "не вдалося створити кеш артефактів: $dist_dir"
[ -w "$dist_dir" ] || fail 8 "кеш артефактів не доступний для запису: $dist_dir"
dist_dir=$(CDPATH= cd -- "$dist_dir" && pwd -P)

# Хеш берімо з маніфесту, а не з релізу: реліз - джерело байтів, маніфест -
# джерело правди про те, які байти очікуються. Крапки в імені екрануємо, щоб
# `bazar` не збігся з `bazar.sig` (check-integration-boundary.sh забороняє
# нові awk-команди в runner-скриптах, тому тут лише sed).
expected_sha() {
  name=$(printf '%s' "$1" | sed 's/[.]/\\./g')
  sed -n "s/^\([0-9a-f]\{64\}\)  $name\$/\1/p" "$manifest"
}

verify_asset() {
  file=$1
  path=$dist_dir/$file
  [ -f "$path" ] || fail 4 "немає артефакту: $path"
  expected=$(expected_sha "$file")
  [ -n "$expected" ] || fail 4 "у $manifest немає рядка для $file"
  actual=$(sha256sum "$path" | cut -d' ' -f1)
  [ "$actual" = "$expected" ] \
    || fail 5 "$file: очікували $expected, маємо $actual (артефакт підмінено або пошкоджено)"
}

fetch() {
  file=$1
  path=$dist_dir/$file
  if [ -f "$path" ]; then
    say "кеш: $file"
    return 0
  fi
  need curl "пакет curl - без нього артефакт не завантажити"
  say "завантажую $release_base/$file"
  curl --fail --location --silent --show-error --retry 3 \
    -o "$path.part" "$release_base/$file" \
    || { rm -f "$path.part"; fail 9 "не вдалося завантажити $release_base/$file (потрібен доступ до github.com)"; }
  mv "$path.part" "$path"
}

fetch bazar
fetch "$nar"
verify_asset bazar
verify_asset "$nar"

# install-fpc-package.sh читає саме SHA256SUMS у каталозі дистрибуції.
cp "$manifest" "$dist_dir/SHA256SUMS" || fail 8 "не вдалося записати $dist_dir/SHA256SUMS"

store=$work_dir/bazar
mkdir -p "$store" 2>/dev/null || fail 8 "не вдалося створити store: $store"
[ -w "$store" ] || fail 8 "store не доступний для запису: $store"

env_file=$work_dir/fpc.env
say "ставлю пакет у $store"
"$installer" "$dist_dir" "$store" > "$env_file" \
  || fail 6 "install-fpc-package.sh не поставив пакет (див. діагностику вище)"

# shellcheck disable=SC1090
. "$env_file"
[ -n "${FPC_PREFIX:-}" ] || fail 6 "install-fpc-package.sh не надрукував FPC_PREFIX"
[ -n "${PPC_CONFIG_PATH:-}" ] || fail 6 "install-fpc-package.sh не надрукував PPC_CONFIG_PATH"
[ -n "${PPC_EXEC_PATH:-}" ] || fail 6 "install-fpc-package.sh не надрукував PPC_EXEC_PATH"
export PPC_CONFIG_PATH PPC_EXEC_PATH

version=$("$FPC_PREFIX/bin/fpc" -iV) || fail 6 "не вдалося запустити $FPC_PREFIX/bin/fpc"
[ "$version" = "$expected_version" ] \
  || fail 6 "очікували FPC $expected_version, маємо $version"

say "готую карту CP21866 (джерело: raw.githubusercontent.com)"
"$codepage" "$FPC_PREFIX" \
  || fail 7 "prepare-fpc-koi8u-codepage.sh не пройшов: перевірте доступ до raw.githubusercontent.com і наявність libc6-dev (без нього лінкування падає на -lc/-ldl)"

bin=$work_dir/bin
mkdir -p "$bin" 2>/dev/null || fail 8 "не вдалося створити $bin"
ln -sf "$FPC_PREFIX/bin/fpc-koi8u" "$bin/fpc" || fail 8 "не вдалося створити $bin/fpc"

env_sh=$work_dir/env.sh
cat > "$env_sh" <<ENV
# Згенеровано scripts/bootstrap-local-fpc.sh - не редагувати вручну.
export PPC_CONFIG_PATH='$PPC_CONFIG_PATH'
export PPC_EXEC_PATH='$PPC_EXEC_PATH'
export FPC_KOI8U_REAL='$FPC_PREFIX/bin/fpc'
export PATH='$bin':\$PATH
ENV

"$bin/fpc" -iV >/dev/null 2>&1 || fail 7 "обгортка $bin/fpc не запускається"

say "готово: FPC $version, префікс $FPC_PREFIX"
printf 'FPC %s готовий: %s\n' "$version" "$FPC_PREFIX" >&2
cat >&2 <<NEXT

Далі:
  . $env_sh
  cd tools/pascal && fpc -Mobjfpc -Sh -o/tmp/wsm-hwcheck wsm_hwcheck.pas && /tmp/wsm-hwcheck

Обгортка $bin/fpc додає -Fm21866, тому джерела островів із {$CODEPAGE 21866}
компілюються без окремих прапорців (решта дерева - UTF-8). Ціль збірки - лише x86_64-linux: у пакеті немає
ppcrossx64 (embedded UEFI kernel) і ppcrosswasm32 (WASI), і немає
qemu-system/OVMF, тому QEMU-приймальня лишається поза цим скриптом.
Документація: docs/FPC-ONLY-BUILD.md, розділ "Локальна збірка без мережі".
NEXT
