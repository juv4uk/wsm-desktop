#!/usr/bin/env bash
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Exercise the real FPC package installer with a tiny fake Bazar executable.
# This tests both supported manifests without downloading compiler artifacts.
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd -P)
installer="$repo/scripts/install-fpc-package.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fail() {
  echo "fpc-package-installer-selftest: $*" >&2
  exit 1
}

[[ -x "$repo/scripts/build-fpc-package.sh" ]] || fail "FPC package builder must remain executable"
[[ -x "$installer" ]] || fail "FPC package installer must remain executable"

fake_bin="$tmp/bin"
mkdir -p "$fake_bin"
cat > "$fake_bin/gcc" <<'GCC'
#!/usr/bin/env bash
set -euo pipefail
[[ "$1" == "-print-libgcc-file-name" ]]
printf '%s\n' /usr/lib/x86_64-linux-gnu/libgcc.a
GCC
chmod +x "$fake_bin/gcc"

make_fake_bazar() {
  local destination="$1"
  cat > "$destination" <<'BAZAR'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$BAZAR_MARKER"
case "$1" in
  install)
    [[ -f "$2" && "$3" == "--root" ]]
    root="$4"
    package="$root/fpc-3.3.1-deadbee"
    mkdir -p "$package/lib/fpc/3.3.1"
    cat > "$package/lib/fpc/3.3.1/ppcx64" <<'PPC'
#!/usr/bin/env sh
echo "Free Pascal 3.3.1"
PPC
    chmod +x "$package/lib/fpc/3.3.1/ppcx64"
    # Справжній bazar друкує KOI8-U, і цей файл теж KOI8-U: перекодування
    # тут не потрібне (iconv -f UTF-8 на KOI8-U-літералі просто падав).
    printf 'встановлено: %s\n' "$package"
    ;;
  check)
    [[ -d "$2" && ! -L "$2" ]]
    ;;
  *)
    echo "unexpected fake Bazar command: $*" >&2
    exit 90
    ;;
esac
BAZAR
  chmod +x "$destination"
}

make_dist() {
  local name="$1"
  local with_source="$2"
  local dist="$tmp/$name"
  mkdir -p "$dist"
  make_fake_bazar "$dist/bazar"
  printf 'fake NAR payload for %s\n' "$name" | xz -c > "$dist/fpc-3.3.1.nar.xz"
  if [[ "$with_source" == "yes" ]]; then
    printf 'pinned source snapshot\n' | xz -c > "$dist/fpc-source-deadbee.tar.xz"
    (cd "$dist" && sha256sum bazar fpc-3.3.1.nar.xz fpc-source-deadbee.tar.xz > SHA256SUMS)
  else
    (cd "$dist" && sha256sum bazar fpc-3.3.1.nar.xz > SHA256SUMS)
  fi
}

run_valid_manifest() {
  local name="$1"
  local with_source="$2"
  local dist="$tmp/$name"
  local root="$tmp/$name-store"
  local marker="$tmp/$name-bazar.log"
  make_dist "$name" "$with_source"
  if ! BAZAR_MARKER="$marker" PATH="$fake_bin:$PATH" "$installer" "$dist" "$root" > "$tmp/$name.env" 2> "$tmp/$name.err"; then
    cat "$tmp/$name.err" >&2
    fail "$name package install failed"
  fi
  grep -Fx "FPC_PREFIX=$root/fpc-3.3.1-deadbee" "$tmp/$name.env" >/dev/null || fail "$name did not report the installed package path"
  grep -Fx "PPC_CONFIG_PATH=$root/fpc-cfg" "$tmp/$name.env" >/dev/null || fail "$name did not report the compiler config directory"
  grep -Fx "PPC_EXEC_PATH=$root/fpc-3.3.1-deadbee/lib/fpc/3.3.1" "$tmp/$name.env" >/dev/null || fail "$name did not report the compiler backend directory"
  [[ -s "$root/fpc-cfg/fpc.cfg" ]] || fail "$name did not write the FPC config"
  [[ -d "$root/fpc-3.3.1-deadbee" ]] || fail "$name did not install through Bazar"
  grep -q '^install ' "$marker" || fail "$name did not invoke Bazar install"
  grep -q '^check ' "$marker" || fail "$name did not verify the installed tree"
}

run_valid_manifest binary-only no
echo "PASS: two-asset binary-only release installs"

run_valid_manifest with-source yes
echo "PASS: three-asset source-distributed release installs"

# A manifest may not smuggle an unrecognised asset into the release.
make_dist unexpected no
printf 'unlisted release member\n' > "$tmp/unexpected/unexpected.bin"
(cd "$tmp/unexpected" && sha256sum unexpected.bin >> SHA256SUMS)
marker="$tmp/unexpected-bazar.log"
if BAZAR_MARKER="$marker" PATH="$fake_bin:$PATH" "$installer" "$tmp/unexpected" "$tmp/unexpected-store" > "$tmp/unexpected.out" 2>&1; then
  fail "unsupported manifest member was accepted"
fi
grep -q 'unexpected checksum manifest entries\|unsupported asset' "$tmp/unexpected.out" || fail "unsupported manifest member failed for an unexpected reason"
[[ ! -e "$marker" ]] || fail "Bazar executed before unsupported manifest entries were rejected"
echo "PASS: unsupported manifest members are rejected before Bazar runs"

# Listed files are still byte-pinned even when the source archive is absent.
make_dist tampered no
sed -i '1s/^[0-9a-f]\{64\}/0000000000000000000000000000000000000000000000000000000000000000/' "$tmp/tampered/SHA256SUMS"
marker="$tmp/tampered-bazar.log"
if BAZAR_MARKER="$marker" PATH="$fake_bin:$PATH" "$installer" "$tmp/tampered" "$tmp/tampered-store" > "$tmp/tampered.out" 2>&1; then
  fail "tampered binary-only manifest was accepted"
fi
grep -q 'FAILED\|checksum mismatch' "$tmp/tampered.out" || fail "tampered manifest failed for an unexpected reason"
[[ ! -e "$marker" ]] || fail "Bazar executed before checksum verification"
echo "PASS: binary-only checksum tampering is rejected before Bazar runs"

echo "FPC_PACKAGE_INSTALLER_SELFTEST_OK"
