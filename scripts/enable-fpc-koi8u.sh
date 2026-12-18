#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Prepare an FPC command wrapper that registers the upstream KOI8-U source map.
#
# Usage: enable-fpc-koi8u.sh REAL_FPC UPSTREAM_MAP WRAPPER_DIRECTORY
set -euo pipefail

fail() {
  echo "enable-fpc-koi8u: $*" >&2
  exit 1
}

[[ $# -eq 3 ]] || fail "usage: $0 REAL_FPC UPSTREAM_MAP WRAPPER_DIRECTORY"
real_fpc=$(realpath -e "$1") || fail "FPC executable not found: $1"
map_file=$(realpath -e "$2") || fail "KOI8-U map not found: $2"
wrapper_dir=$(mkdir -p "$3" && cd "$3" && pwd -P)

[[ -x "$real_fpc" ]] || fail "FPC is not executable: $real_fpc"
[[ -f "$map_file" ]] || fail "KOI8-U map is not a regular file: $map_file"

expected=854bad6ab67c3644c7b60758cff3d0f30eb54dc45a354c3e5ce470da4015f042
actual=$(sha256sum "$map_file" | cut -d ' ' -f 1)
[[ "$actual" == "$expected" ]] || fail "upstream KOI8-U map SHA-256 mismatch: $actual"

ln -sfn "$real_fpc" "$wrapper_dir/fpc.real"
cp "$map_file" "$wrapper_dir/21866.txt"

cat > "$wrapper_dir/fpc" <<'WRAPPER'
#!/usr/bin/env bash
set -euo pipefail

self_dir=$(cd "$(dirname "$0")" && pwd -P)
real_fpc="$self_dir/fpc.real"
map_file="$self_dir/21866.txt"

[[ -x "$real_fpc" ]] || {
  echo "fpc-koi8u: real FPC compiler is missing" >&2
  exit 127
}
[[ -f "$map_file" ]] || {
  echo "fpc-koi8u: pinned KOI8-U compiler map is missing" >&2
  exit 1
}

# FPC's -Fm loader opens <id>.txt relative to the compiler's working directory.
# Keep one ignored symlink there; parallel compiler calls can share this path.
if [[ ! -e "$PWD/21866.txt" ]]; then
  ln -s "$map_file" "$PWD/21866.txt" 2>/dev/null || true
fi
if [[ ! -f "$PWD/21866.txt" ]] || ! cmp -s "$map_file" "$PWD/21866.txt"; then
  echo "fpc-koi8u: $PWD/21866.txt is missing or is not the pinned FPC map" >&2
  exit 1
fi

# An explicit -Fm21866 is already sufficient; do not register the map twice.
has_koi8u_map=0
expect_map_id=0
for arg in "$@"; do
  if [[ "$expect_map_id" == "1" ]]; then
    [[ "$arg" == "21866" ]] && has_koi8u_map=1
    expect_map_id=0
    continue
  fi
  case "$arg" in
    -Fm21866) has_koi8u_map=1 ;;
    -Fm) expect_map_id=1 ;;
  esac
done

if [[ "$has_koi8u_map" == "1" ]]; then
  exec "$real_fpc" "$@"
else
  exec "$real_fpc" -Fm21866 "$@"
fi
WRAPPER

chmod +x "$wrapper_dir/fpc"
version=$("$wrapper_dir/fpc" -iV)
[[ -n "$version" ]] || fail "FPC wrapper did not return a compiler version"

printf 'FPC_KOI8U_WRAPPER=%s/fpc\n' "$wrapper_dir"
printf 'FPC_KOI8U_VERSION=%s\n' "$version"
