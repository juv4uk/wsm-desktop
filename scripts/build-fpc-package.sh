#!/usr/bin/env bash
# âÁÊÔÉ, Á ÎÅ ÌÏËÁÌØ: ÄÖÅÒÅÌÁ Ê ÄÏËÕÍÅÎÔÉ - KOI8-U, ¦ grep Õ UTF-8
# ÌÏËÁÌ¦ ××ÁÖÁ× ÂÉ §È Ä×¦ÊËÏ×ÉÍÉ (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Native FPC 3.3.1 bootstrap: pinned upstream sources -> FPC -> Bazar NAR.
# The bootstrap compiler is the explicitly pinned runner compiler FPC 3.2.2.
#
# Usage: build-fpc-package.sh WORK_DIRECTORY EMPTY_DIST_DIRECTORY
set -euo pipefail

fail() {
  echo "build-fpc-package: $*" >&2
  exit 1
}

[[ $# -eq 2 ]] || fail "usage: $0 WORK_DIRECTORY EMPTY_DIST_DIRECTORY"

repo=$(cd "$(dirname "$0")/.." && pwd -P)
lock="$repo/tools/pascal/fpc-trunk.lock"
[[ -s "$lock" ]] || fail "FPC source lock not found: $lock"

lock_value() {
  local key="$1"
  sed -n "s/^$key=//p" "$lock"
}

format=$(lock_value format)
version=$(lock_value version)
source_url=$(lock_value repository)
commit=$(lock_value commit)

[[ "$format" == "1" ]] || fail "unsupported FPC source lock format: $format"
[[ "$version" =~ ^3\.3\.1$ ]] || fail "unexpected FPC version in lock: $version"
[[ "$source_url" == "https://gitlab.com/juv4uk/source.git" ]] || fail "unexpected WSM FPC source repository"
[[ "$commit" =~ ^[0-9a-f]{40}$ ]] || fail "invalid pinned FPC source commit"

bootstrap_version=$(fpc -iV)
[[ "$bootstrap_version" == "3.2.2" ]] || fail "bootstrap compiler must be FPC 3.2.2, got $bootstrap_version"

work=$(mkdir -p "$1" && cd "$1" && pwd -P)
dist=$(mkdir -p "$2" && cd "$2" && pwd -P)
src="$work/source"
prefix="$work/fpc-$version"

[[ ! -e "$src" && ! -L "$src" ]] || fail "work directory is not clean: $src"
[[ ! -e "$prefix" && ! -L "$prefix" ]] || fail "install prefix already exists: $prefix"
if find "$dist" -mindepth 1 -print -quit | grep -q .; then
  fail "distribution directory must be empty: $dist"
fi

git init -q "$src"
git -C "$src" fetch -q --depth 1 "$source_url" "$commit"
git -C "$src" checkout -q --detach FETCH_HEAD
[[ "$(git -C "$src" rev-parse HEAD)" == "$commit" ]] || fail "checked-out FPC source does not match lock"

# Distribute the exact source used for the build with upstream copyright/licensing.
git -C "$src" archive --prefix="fpc-source-${commit:0:7}/" HEAD | xz -T0 > "$dist/fpc-source-${commit:0:7}.tar.xz"

# The pinned WSM FPC fork already carries the KOI8-U-only compiler policy.
sh "$repo/scripts/check-fpc-encoding-policy.sh" "$src"

# git archive gives tracked files the same commit timestamp. FPMake can then
# mistake checked-in generated includes for up-to-date outputs even when their
# .cft/.cfg inputs changed in that commit. Remove these outputs so data2inc
# regenerates them from the pinned source before fpcmkcfg is compiled.
fpcmkcfg_dir="$src/utils/fpcmkcfg"
rm -f \
  "$fpcmkcfg_dir/fpccfg.inc" \
  "$fpcmkcfg_dir/fpcfg.inc" \
  "$fpcmkcfg_dir/fpini.inc" \
  "$fpcmkcfg_dir/fppkg.inc" \
  "$fpcmkcfg_dir/default.inc"

# FPMake launches data2inc from utils, but its inputs and outputs live in
# utils/fpcmkcfg. The bridge fixes that working directory and resolves the tool
# after the base utils package creates it midway through this make invocation.
bootstrap_utils="$src/utils/bin/x86_64-linux"
data2inc_bridge="$work/data2inc-bridge"
mkdir -p "$bootstrap_utils" "$data2inc_bridge"
cat > "$data2inc_bridge/data2inc" <<EOF
#!/bin/sh
set -eu
cd "$fpcmkcfg_dir"
exec "$bootstrap_utils/data2inc" "\$@"
EOF
chmod u+x "$data2inc_bridge/data2inc"
PATH="$data2inc_bridge:$bootstrap_utils:$PATH" make -C "$src" all FPC="$(command -v fpc)" NOGDB=1 > "$work/make-all.log" 2>&1 || {
  tail -80 "$work/make-all.log" >&2
  exit 1
}
[[ -x "$src/compiler/ppcx64" ]] || fail "native FPC bootstrap did not produce compiler/ppcx64"
# Ð”Ð¾Ð²Ð¾Ð´Ð¸Ð¼Ð¾, Ñ‰Ð¾ Ð·Ñ–Ð±Ñ€Ð°Ð½Ð¸Ð¹ ÐºÐ¾Ð¼Ð¿Ñ–Ð»ÑÑ‚Ð¾Ñ€ Ð·Ð½Ð°Ñ” KOI8-U: Ð²Ñ–Ð½ Ð¼ÑƒÑÐ¸Ñ‚ÑŒ ÑƒÐ·ÑÑ‚Ð¸ -FcKOI8-U Ð½Ð°
# ÐºÑ€Ð¸Ñ…Ñ–Ñ‚Ð½Ð¾Ð¼Ñƒ Ð¼Ð¾Ð´ÑƒÐ»Ñ–. Ð‘ÐµÐ· Ð¿Ð°Ñ‚Ñ‡Ñƒ Ð²Ð¸Ñ‰Ðµ Ñ†ÐµÐ¹ ÐºÑ€Ð¾Ðº Ð¿Ð°Ð´Ð°Ñ” Ð· "Unknown codepage".
probe_dir="$work/koi8u-probe"
mkdir -p "$probe_dir"
printf 'unit koi8uprobe;\n{$mode objfpc}{$H+}\ninterface\nconst S = \x27\xf0\xd2\xc9\xd7\xa6\xd4\x27;\nimplementation\nend.\n' > "$probe_dir/koi8uprobe.pas"
"$src/compiler/ppcx64" -Mobjfpc -Sh -FcKOI8-U \
  -Fu"$src/rtl/units/x86_64-linux" -FU"$probe_dir" -FE"$probe_dir" \
  "$probe_dir/koi8uprobe.pas" > "$work/koi8u-probe.log" 2>&1 || {
  tail -20 "$work/koi8u-probe.log" >&2
  fail "Ð·Ñ–Ð±Ñ€Ð°Ð½Ð¸Ð¹ FPC Ð½Ðµ Ð¿Ñ€Ð¸Ð¹Ð¼Ð°Ñ” KOI8-U-Ð´Ð¶ÐµÑ€ÐµÐ»Ð°"
}
[[ -s "$probe_dir/koi8uprobe.ppu" ]] || fail "Ð¿ÐµÑ€ÐµÐ²Ñ–Ñ€ÐºÐ° KOI8-U Ð½Ðµ Ð´Ð°Ð»Ð° ÑŽÐ½Ñ–Ñ‚Ð°"


make -C "$src" install FPC="$src/compiler/ppcx64" INSTALL_PREFIX="$prefix" NOGDB=1 > "$work/make-install.log" 2>&1 || {
  tail -80 "$work/make-install.log" >&2
  exit 1
}

# The package is relocated under /bazar/<id>; absolute symlink targets would
# escape the package after installation, so convert them before archiving.
while IFS= read -r -d '' link; do
  target=$(readlink "$link")
  resolved=$(realpath "$target") || fail "broken absolute symlink: $link -> $target"
  case "$resolved" in
    "$prefix"/*) ;;
    *) fail "symlink escapes the package: $link -> $target" ;;
  esac
  relative=$(realpath --relative-to="$(dirname "$link")" "$resolved")
  ln -sfn "$relative" "$link"
done < <(find "$prefix" -type l -lname '/*' -print0)

# Reject relative links that still escape the package after relocation.
while IFS= read -r -d '' link; do
  resolved=$(realpath "$link") || fail "broken symlink in FPC package: $link"
  case "$resolved" in
    "$prefix"/*) ;;
    *) fail "symlink escapes the package: $link -> $(readlink "$link")" ;;
  esac
done < <(find "$prefix" -type l -print0)

[[ -x "$prefix/bin/fpc" ]] || fail "installed FPC driver is missing"
native_compiler="$prefix/lib/fpc/$version/ppcx64"
[[ -x "$native_compiler" ]] || fail "installed native compiler is missing"
native_version=$("$native_compiler" -iV)
[[ "$native_version" == "$version" ]] || \
  fail "installed native compiler reports $native_version, expected $version"

# A source install places the native backend under lib/fpc/<version>, but the
# fpc launcher can otherwise resolve a same-named ppcx64 from the host PATH
# (the bootstrap 3.2.2 compiler). Bind the package launcher to its own backend
# with a relocatable relative symlink before asking it for its version.
ln -sfn "../lib/fpc/$version/ppcx64" "$prefix/bin/ppcx64"
installed_version=$(PATH="$prefix/bin:$PATH" PPC_EXEC_PATH="$prefix/lib/fpc/$version" "$prefix/bin/fpc" -iV)
[[ "$installed_version" == "$version" ]] || \
  fail "installed FPC version '$installed_version' does not match lock '$version'"

mkdir -p "$prefix/share/licenses/fpc"
(
  cd "$src"
  find . -maxdepth 2 -name 'COPYING*' -exec cp --parents {} "$prefix/share/licenses/fpc/" \;
)
printf 'Free Pascal %s source: %s commit %s\n' "$version" "$source_url" "$commit" \
  > "$prefix/share/licenses/fpc/SOURCE"

make -C "$repo/tools/pascal" bazar FPC=fpc > "$work/bazar.log" 2>&1 || {
  cat "$work/bazar.log" >&2
  exit 1
}
cp "$repo/tools/pascal/bazar" "$dist/bazar"
"$dist/bazar" pack "$prefix" "$dist/fpc-$version.nar"
xz -T0 -6 "$dist/fpc-$version.nar"

(
  cd "$dist"
  sha256sum bazar "fpc-$version.nar.xz" "fpc-source-${commit:0:7}.tar.xz" > SHA256SUMS
)
