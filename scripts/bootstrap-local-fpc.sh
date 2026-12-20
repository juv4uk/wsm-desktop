#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Ставить закр╕плений FPC 3.3.1 локально - з того самого пакета, який
# ставить CI. Комп╕лятор не збира╓ться з джерел: в╕н лежить як
# release-артефакт цього репозитор╕ю (тег fpc-3.3.1-9f09d0a), а хеш╕
# закр╕плен╕ в scripts/fpc-package.sha256.
#
# Що робить:
#   1. бере `bazar` ╕ `fpc-3.3.1.nar.xz` з п╕нованого рел╕зу (або з кешу);
#   2. зв╕ря╓ обидва файли з scripts/fpc-package.sha256;
#   3. ставить пакет через scripts/install-fpc-package.sh у локальний store;
#   4. готу╓ карту CP21866 через scripts/prepare-fpc-koi8u-codepage.sh;
#   5. пише <work-dir>/env.sh ╕ обгортку <work-dir>/bin/fpc.
#
# Мережа: потр╕бн╕ р╕вно два хости - github.com (артефакти рел╕зу) ╕
# raw.githubusercontent.com (карта CP21866). freepascal.org не потр╕бен:
# жоден крок не зверта╓ться до upstream FPC.
#
# Коди виходу:
#   0 - усп╕х
#   2 - помилка вжитку
#   3 - нема╓ потр╕бного ╕нструмента
#   4 - нема╓ пакета або ман╕фесту
#   5 - не зб╕гся хеш артефакту
#   6 - Bazar не поставив пакет
#   7 - карта CP21866 не готова (або л╕нкування не працю╓)
#   8 - нема╓ прав на робочу теку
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

  --work-dir ТЕКА  куди ставити FPC ╕ писати env.sh
                   (типово: build/local-fpc)
  --dist ТЕКА      кеш артефакт╕в: якщо bazar ╕ fpc-3.3.1.nar.xz уже там,
                   завантаження пропуска╓ться (типово: <work-dir>/dist)
  -h, --help       ця дов╕дка

П╕сля усп╕ху: . <work-dir>/env.sh, дал╕ <work-dir>/bin/fpc.
USAGE
}

work_dir=
dist_dir=
while [ $# -gt 0 ]; do
  case $1 in
    --work-dir) [ $# -ge 2 ] || fail 2 "--work-dir потребу╓ значення"; work_dir=$2; shift 2 ;;
    --work-dir=*) work_dir=${1#--work-dir=}; shift ;;
    --dist) [ $# -ge 2 ] || fail 2 "--dist потребу╓ значення"; dist_dir=$2; shift 2 ;;
    --dist=*) dist_dir=${1#--dist=}; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; fail 2 "нев╕домий аргумент: $1" ;;
  esac
done

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P) \
  || fail 2 "не вдалося визначити кор╕нь репозитор╕ю"
manifest=$repo/scripts/fpc-package.sha256
installer=$repo/scripts/install-fpc-package.sh
codepage=$repo/scripts/prepare-fpc-koi8u-codepage.sh
[ -f "$manifest" ] || fail 4 "нема╓ ман╕фесту хеш╕в: $manifest"
[ -x "$installer" ] || fail 4 "нема╓ встановлювача: $installer"
[ -x "$codepage" ] || fail 4 "нема╓ п╕дготовки карти CP21866: $codepage"

need() {
  command -v "$1" >/dev/null 2>&1 || fail 3 "нема╓ "$1" - $2"
}

# xz розпакову╓ NAR; sha256sum зв╕ря╓ хеш╕; gcc потр╕бен
# install-fpc-package.sh для `gcc -print-libgcc-file-name` (╕ тягне за
# собою libc6-dev, без якого л╕нкування пада╓ на -lc/-ldl); iconv
# нормал╕зу╓ д╕агностику Bazar.
need sha256sum "пакет coreutils"
need xz "пакет xz-utils"
need gcc "пакет gcc (разом ╕з libc6-dev ╕ binutils)"
need iconv "пакет libc-bin"

[ -n "$work_dir" ] || work_dir=$repo/build/local-fpc
[ -n "$dist_dir" ] || dist_dir=$work_dir/dist

mkdir -p "$work_dir" 2>/dev/null || fail 8 "не вдалося створити робочу теку: $work_dir"
[ -w "$work_dir" ] || fail 8 "робоча тека не доступна для запису: $work_dir"
work_dir=$(CDPATH= cd -- "$work_dir" && pwd -P)
[ -n "$dist_dir" ] || dist_dir=$work_dir/dist
mkdir -p "$dist_dir" 2>/dev/null || fail 8 "не вдалося створити кеш артефакт╕в: $dist_dir"
[ -w "$dist_dir" ] || fail 8 "кеш артефакт╕в не доступний для запису: $dist_dir"
dist_dir=$(CDPATH= cd -- "$dist_dir" && pwd -P)

# Хеш бер╕мо з ман╕фесту, а не з рел╕зу: рел╕з - джерело байт╕в, ман╕фест -
# джерело правди про те, як╕ байти оч╕куються. Крапки в ╕мен╕ екрану╓мо, щоб
# `bazar` не зб╕гся з `bazar.sig` (check-integration-boundary.sh забороня╓
# нов╕ awk-команди в runner-скриптах, тому тут лише sed).
expected_sha() {
  name=$(printf '%s' "$1" | sed 's/[.]/\\./g')
  sed -n "s/^\([0-9a-f]\{64\}\)  $name\$/\1/p" "$manifest"
}

verify_asset() {
  file=$1
  path=$dist_dir/$file
  [ -f "$path" ] || fail 4 "нема╓ артефакту: $path"
  expected=$(expected_sha "$file")
  [ -n "$expected" ] || fail 4 "у $manifest нема╓ рядка для $file"
  actual=$(sha256sum "$path" | cut -d' ' -f1)
  [ "$actual" = "$expected" ] \
    || fail 5 "$file: оч╕кували $expected, ма╓мо $actual (артефакт п╕дм╕нено або пошкоджено)"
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
    || { rm -f "$path.part"; fail 9 "не вдалося завантажити $release_base/$file (потр╕бен доступ до github.com)"; }
  mv "$path.part" "$path"
}

fetch bazar
fetch "$nar"
verify_asset bazar
verify_asset "$nar"

# install-fpc-package.sh чита╓ саме SHA256SUMS у каталоз╕ дистрибуц╕╖.
cp "$manifest" "$dist_dir/SHA256SUMS" || fail 8 "не вдалося записати $dist_dir/SHA256SUMS"

store=$work_dir/bazar
mkdir -p "$store" 2>/dev/null || fail 8 "не вдалося створити store: $store"
[ -w "$store" ] || fail 8 "store не доступний для запису: $store"

env_file=$work_dir/fpc.env
say "ставлю пакет у $store"
"$installer" "$dist_dir" "$store" > "$env_file" \
  || fail 6 "install-fpc-package.sh не поставив пакет (див. д╕агностику вище)"

# shellcheck disable=SC1090
. "$env_file"
[ -n "${FPC_PREFIX:-}" ] || fail 6 "install-fpc-package.sh не надрукував FPC_PREFIX"
[ -n "${PPC_CONFIG_PATH:-}" ] || fail 6 "install-fpc-package.sh не надрукував PPC_CONFIG_PATH"
[ -n "${PPC_EXEC_PATH:-}" ] || fail 6 "install-fpc-package.sh не надрукував PPC_EXEC_PATH"
export PPC_CONFIG_PATH PPC_EXEC_PATH

version=$("$FPC_PREFIX/bin/fpc" -iV) || fail 6 "не вдалося запустити $FPC_PREFIX/bin/fpc"
[ "$version" = "$expected_version" ] \
  || fail 6 "оч╕кували FPC $expected_version, ма╓мо $version"

say "готую карту CP21866 (джерело: raw.githubusercontent.com)"
"$codepage" "$FPC_PREFIX" \
  || fail 7 "prepare-fpc-koi8u-codepage.sh не пройшов: перев╕рте доступ до raw.githubusercontent.com ╕ наявн╕сть libc6-dev (без нього л╕нкування пада╓ на -lc/-ldl)"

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

"$bin/fpc" -iV >/dev/null 2>&1 || fail 7 "обгортка $bin/fpc не запуска╓ться"

say "готово: FPC $version, преф╕кс $FPC_PREFIX"
printf 'FPC %s готовий: %s\n' "$version" "$FPC_PREFIX" >&2
cat >&2 <<NEXT

Дал╕:
  . $env_sh
  cd tools/pascal && fpc -Mobjfpc -Sh -o/tmp/wsm-hwcheck wsm_hwcheck.pas && /tmp/wsm-hwcheck

Обгортка $bin/fpc дода╓ -Fm21866, тому KOI8-U-джерела комп╕люються без
окремих прапорц╕в. Ц╕ль зб╕рки - лише x86_64-linux: у пакет╕ нема╓
ppcrossx64 (embedded UEFI kernel) ╕ ppcrosswasm32 (WASI), ╕ нема╓
qemu-system/OVMF, тому QEMU-приймальня лиша╓ться поза цим скриптом.
Документац╕я: docs/FPC-ONLY-BUILD.md, розд╕л "Локальна зб╕рка без мереж╕".
NEXT
