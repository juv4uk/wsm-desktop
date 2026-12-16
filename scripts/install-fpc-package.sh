#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Install the native FPC package with Bazar and configure its relocated compiler.
#
# Usage: install-fpc-package.sh DISTRIBUTION_DIRECTORY BAZAR_STORE
# Prints FPC_PREFIX and PPC_CONFIG_PATH as KEY=value lines.
set -euo pipefail

fail() {
  echo "install-fpc-package: $*" >&2
  exit 1
}

[[ $# -eq 2 ]] || fail "usage: $0 DISTRIBUTION_DIRECTORY BAZAR_STORE"
[[ -d "$1" ]] || fail "distribution directory does not exist: $1"

dist=$(cd "$1" && pwd -P)
root=$(mkdir -p "$2" && cd "$2" && pwd -P)
manifest="$dist/SHA256SUMS"

[[ -s "$manifest" ]] || fail "SHA256SUMS is missing or empty"

# A binary-only FPC release contains Bazar + the NAR. Source-built
# releases may add exactly one commit-addressed source archive. The source
# archive is useful for licence/source distribution but is not needed to
# install an already-built compiler package. Every listed byte remains pinned.
unexpected_entries=$(grep -vcE '^[0-9a-f]{64}  (bazar|fpc-3\.3\.1\.nar\.xz|fpc-source-[0-9a-f]{7}\.tar\.xz)$' "$manifest" || true)
nar_entries=$(grep -Ec '^[0-9a-f]{64}  fpc-3\.3\.1\.nar\.xz$' "$manifest" || true)
source_entries=$(grep -Ec '^[0-9a-f]{64}  fpc-source-[0-9a-f]{7}\.tar\.xz$' "$manifest" || true)
[[ "$bazar_entries" == "1" ]] || fail "expected exactly one Bazar checksum entry"
[[ "$nar_entries" == "1" ]] || fail "expected exactly one FPC NAR checksum entry"
[[ "$source_entries" == "0" || "$source_entries" == "1" ]] || fail "expected zero or one pinned FPC source archive checksum"
expected_entries=$((2 + source_entries))
[[ "$(wc -l < "$manifest" | tr -d ' ')" == "$expected_entries" ]] || fail "unexpected checksum manifest entries"
unexpected_entries=$( (grep -Ev '^[0-9a-f]{64}  (bazar|fpc-3\.3\.1\.nar\.xz|fpc-source-[0-9a-f]{7}\.tar\.xz)$' "$manifest" || true) | wc -l | tr -d ' ')
[[ "$unexpected_entries" == "0" ]] || fail "checksum manifest contains an unsupported asset"

(
  cd "$dist"
  sha256sum --strict --check SHA256SUMS >&2
)

[[ -f "$dist/bazar" && ! -L "$dist/bazar" ]] || fail "Bazar executable is missing or a symlink"
[[ -f "$dist/fpc-3.3.1.nar.xz" && ! -L "$dist/fpc-3.3.1.nar.xz" ]] || fail "FPC NAR archive is missing or a symlink"
if [[ "$source_entries" == "1" ]]; then
  source_name=$(sed -n 's/^[0-9a-f]\{64\}  \(fpc-source-[0-9a-f]\{7\}\.tar\.xz\)$/\1/p' "$manifest")
  [[ -f "$dist/$source_name" && ! -L "$dist/$source_name" ]] || fail "matching FPC source archive is missing"
fi

chmod +x "$dist/bazar"
xz --decompress --keep --force "$dist/fpc-3.3.1.nar.xz"

install_output=$("$dist/bazar" install "$dist/fpc-3.3.1.nar" --root "$root" 2>&1) || {
  printf '%s\n' "$install_output" >&2
  exit 1
}
printf '%s\n' "$install_output" >&2
package_dir=$(printf '%s\n' "$install_output" | sed -n 's/^\(встановлено\|уже встановлено\): //p' | tail -n 1)
[[ -n "$package_dir" ]] || fail "Bazar did not report the installed package path"
[[ -d "$package_dir" && ! -L "$package_dir" ]] || fail "Bazar package result is not a real directory"
[[ "$(dirname "$package_dir")" == "$root" ]] || fail "Bazar installed outside the requested store"
[[ "$(basename "$package_dir")" == fpc-3.3.1-* ]] || fail "Bazar returned an unexpected package ID"

# Re-check the installed tree through Bazar after the archive has been consumed.
"$dist/bazar" check "$package_dir" >&2
rm -f "$dist/fpc-3.3.1.nar"

cfg="$root/fpc-cfg"
mkdir -p "$cfg"
{
  echo "-Fu$package_dir/lib/fpc/\$fpcversion/units/\$fpctarget"
  echo "-Fu$package_dir/lib/fpc/\$fpcversion/units/\$fpctarget/*"
  echo "-Fl$(dirname "$(gcc -print-libgcc-file-name)")"
  echo "-Fl/usr/lib/x86_64-linux-gnu"
} > "$cfg/fpc.cfg"

echo "FPC_PREFIX=$package_dir"
echo "PPC_CONFIG_PATH=$cfg"
 "$manifest" || true) | wc -l | tr -d ' ' ))
[[ "$unexpected_entries" == "0" ]] || fail "checksum manifest contains an unsupported asset"

(
  cd "$dist"
  sha256sum --strict --check SHA256SUMS >&2
)

[[ -f "$dist/bazar" && ! -L "$dist/bazar" ]] || fail "Bazar executable is missing or a symlink"
[[ -f "$dist/fpc-3.3.1.nar.xz" && ! -L "$dist/fpc-3.3.1.nar.xz" ]] || fail "FPC NAR archive is missing or a symlink"
if [[ "$source_entries" == "1" ]]; then
  source_name=$(sed -n 's/^[0-9a-f]\{64\}  \(fpc-source-[0-9a-f]\{7\}\.tar\.xz\)$/\1/p' "$manifest")
  [[ -f "$dist/$source_name" && ! -L "$dist/$source_name" ]] || fail "matching FPC source archive is missing"
fi

chmod +x "$dist/bazar"
xz --decompress --keep --force "$dist/fpc-3.3.1.nar.xz"

install_output=$("$dist/bazar" install "$dist/fpc-3.3.1.nar" --root "$root" 2>&1) || {
  printf '%s\n' "$install_output" >&2
  exit 1
}
printf '%s\n' "$install_output" >&2
package_dir=$(printf '%s\n' "$install_output" | sed -n 's/^\(встановлено\|уже встановлено\): //p' | tail -n 1)
[[ -n "$package_dir" ]] || fail "Bazar did not report the installed package path"
[[ -d "$package_dir" && ! -L "$package_dir" ]] || fail "Bazar package result is not a real directory"
[[ "$(dirname "$package_dir")" == "$root" ]] || fail "Bazar installed outside the requested store"
[[ "$(basename "$package_dir")" == fpc-3.3.1-* ]] || fail "Bazar returned an unexpected package ID"

# Re-check the installed tree through Bazar after the archive has been consumed.
"$dist/bazar" check "$package_dir" >&2
rm -f "$dist/fpc-3.3.1.nar"

cfg="$root/fpc-cfg"
mkdir -p "$cfg"
{
  echo "-Fu$package_dir/lib/fpc/\$fpcversion/units/\$fpctarget"
  echo "-Fu$package_dir/lib/fpc/\$fpcversion/units/\$fpctarget/*"
  echo "-Fl$(dirname "$(gcc -print-libgcc-file-name)")"
  echo "-Fl/usr/lib/x86_64-linux-gnu"
} > "$cfg/fpc.cfg"

echo "FPC_PREFIX=$package_dir"
echo "PPC_CONFIG_PATH=$cfg"
