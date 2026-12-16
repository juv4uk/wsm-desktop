#!/usr/bin/env bash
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
[[ "$source_url" == "https://gitlab.com/freepascal.org/fpc/source.git" ]] || fail "unexpected FPC source repository"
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

make -C "$src" all FPC="$(command -v fpc)" NOGDB=1 > "$work/make-all.log" 2>&1 || {
  tail -80 "$work/make-all.log" >&2
  exit 1
}
[[ -x "$src/compiler/ppcx64" ]] || fail "native FPC bootstrap did not produce compiler/ppcx64"

make -C "$src" install FPC="$src/compiler/ppcx64" INSTALL_PREFIX="$prefix" NOGDB=1 > "$work/make-install.log" 2>&1 || {
  tail -80 "$work/make-install.log" >&2
  exit 1
}

# `make all` у корені збирає компілятор і RTL, але не пакети. Без FCL у
# пакеті немає fpjson, і будь-яка програма з JSON не компілюється. Тому
# пакети збираються й ставляться окремим кроком, тим самим компілятором.
make -C "$src/packages" all FPC="$src/compiler/ppcx64" NOGDB=1 > "$work/make-packages.log" 2>&1 || {
  tail -80 "$work/make-packages.log" >&2
  exit 1
}
make -C "$src/packages" install FPC="$src/compiler/ppcx64" INSTALL_PREFIX="$prefix" \
     INSTALL_UNITDIR="$prefix/lib/fpc/$version/units/x86_64-linux" NOGDB=1 \
     > "$work/make-packages-install.log" 2>&1 || {
  tail -80 "$work/make-packages-install.log" >&2
  exit 1
}
# Розкладка пакетів залежить від цілі; шукаємо каталог fcl у будь-якому місці
# префікса, а якщо його немає — друкуємо дерево, щоб було видно, куди лягли юніти.
if ! find "$prefix" -type d -name fcl | grep -q .; then
  echo "build-fpc-package: FCL units are missing; units tree follows" >&2
  find "$prefix" -type d -name units -exec ls -1 {} \; >&2 || true
  fail "FCL units are missing from the package"
fi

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
installed_version=$(PATH="$prefix/bin:$PATH" "$prefix/bin/fpc" -iV)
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
