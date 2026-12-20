#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Будуємо окремий UEFI bootstrap із pinned upstream source + малий GOP patch.
# Саме ядро, UI та системні програми Вишні залишаються на FPC.
LC_ALL=C; export LC_ALL
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT="$ROOT/kernel/boot"
LOCK="$ROOT/kernel/bootloader.lock"
mkdir -p "$OUT"

# shellcheck disable=SC1090
source "$LOCK"
[[ "$BOOTLOADER_COMMIT" == "ec8a8b4b59bd94f3c0280adc1bcdae530251b003" ]] || {
  echo "unexpected bootloader source pin" >&2; exit 1;
}
[[ "$BOOTLOADER_TRANSFORMER" == "kernel/tools/wsm_patch_uefi_bootloader.lpr" ]] || {
  echo "unexpected upstream UEFI transformer pin" >&2; exit 1;
}
[[ "$BOOT_CONFIG_GENERATOR" == "kernel/tools/wsm_boot_config.lpr" ]] || {
  echo "unexpected UEFI config generator pin" >&2; exit 1;
}
[[ "$RUST_TOOLCHAIN" == "nightly-2026-12-01" ]] || {
  echo "unexpected pinned Rust toolchain" >&2; exit 1;
}

# The host runner may have only FPC installed; bootstrap rustup only for this
# separately built EFI loader, never for the FPC kernel/application toolchain.
if ! command -v rustup >/dev/null 2>&1; then
  command -v curl >/dev/null 2>&1 || { echo "curl is required to install pinned rustup" >&2; exit 1; }
  curl --fail --location --retry 3 https://sh.rustup.rs -o "$OUT/rustup-init.sh"
  sh "$OUT/rustup-init.sh" -y --profile minimal --default-toolchain none
fi
export PATH="$HOME/.cargo/bin:$PATH"
command -v rustup >/dev/null 2>&1 || { echo "rustup installation failed" >&2; exit 1; }
rustup toolchain install "$RUST_TOOLCHAIN" --profile minimal --component rust-src --component llvm-tools-preview --target "$RUST_TARGET"
cargo +"$RUST_TOOLCHAIN" --version
rustc +"$RUST_TOOLCHAIN" --version

HOST_COMPILER="${FPC_KOI8U_REAL:-$(command -v fpc || true)}"
[[ -n "$HOST_COMPILER" && -x "$HOST_COMPILER" ]] || {
  echo "pinned host Free Pascal compiler is required for UEFI preparation" >&2; exit 1;
}
HOST_FPC_VERSION=$("$HOST_COMPILER" -iV)
case "$HOST_FPC_VERSION" in
  3.2.2|3.3.1) ;;
  *) echo "unsupported host FPC version for UEFI preparation: $HOST_FPC_VERSION" >&2; exit 1 ;;
esac
HOST_TOOLS="$OUT/host-tools"
mkdir -p "$HOST_TOOLS/units" "$HOST_TOOLS/bin"
for tool_path in "$BOOTLOADER_TRANSFORMER" "$BOOT_CONFIG_GENERATOR"; do
  tool_name=${tool_path##*/}
  tool_name=${tool_name%.lpr}
  "$HOST_COMPILER" -n -Mobjfpc -Sh -O2 \
    -FU"$HOST_TOOLS/units" -FE"$HOST_TOOLS/bin" \
    "$ROOT/$tool_path" > "$HOST_TOOLS/$tool_name.compile.log" 2>&1 || {
      cat "$HOST_TOOLS/$tool_name.compile.log" >&2
      echo "FPC UEFI preparation tool failed to compile: $tool_name" >&2
      exit 1
    }
done

SRC="$OUT/bootloader-source"
TARGET="$OUT/bootloader-target"
rm -rf "$SRC" "$TARGET"
git init -q "$SRC"
git -C "$SRC" remote add origin "$BOOTLOADER_REPOSITORY"
git -C "$SRC" fetch --quiet --depth 1 origin "$BOOTLOADER_COMMIT"
git -C "$SRC" checkout --quiet --detach FETCH_HEAD
actual_commit=$(git -C "$SRC" rev-parse HEAD)
[[ "$actual_commit" == "$BOOTLOADER_COMMIT" ]] || {
  echo "bootloader source commit mismatch: $actual_commit" >&2; exit 1;
}
"$HOST_TOOLS/bin/wsm_patch_uefi_bootloader" "$SRC/uefi/src/main.rs"
grep -Fq 'm.info().resolution() == (width, height)' "$SRC/uefi/src/main.rs" || {
  echo "exact GOP mode preference transform was not applied" >&2; exit 1;
}
grep -Fq 'gop.modes()' "$SRC/uefi/src/main.rs" || {
  echo "GOP fallback mode search is missing" >&2; exit 1;
}
[[ $(grep -Fc '.min_by_key(|m|' "$SRC/uefi/src/main.rs") -eq 3 ]] || {
  echo "GOP fallback does not prefer the smallest acceptable mode" >&2; exit 1;
}

# Build only the pinned UEFI executable. No BIOS loader, Rust userland or Rust
# kernel is part of WSM; this is the existing third-party pre-boot component.
SOURCE_DATE_EPOCH=$(git -C "$SRC" show -s --format=%ct "$BOOTLOADER_COMMIT")
export SOURCE_DATE_EPOCH
export ZERO_AR_DATE=1
cargo +"$RUST_TOOLCHAIN" build \
  --manifest-path "$SRC/Cargo.toml" \
  --package "$RUST_PACKAGE" \
  --locked --release --target "$RUST_TARGET" \
  --target-dir "$TARGET" \
  -Zbuild-std=core -Zbuild-std-features=compiler-builtins-mem

mapfile -t EFI_FILES < <(find "$TARGET/$RUST_TARGET/release" -maxdepth 1 -type f -name '*.efi' -print)
[[ ${#EFI_FILES[@]} -eq 1 && -s "${EFI_FILES[0]}" ]] || {
  printf 'expected one UEFI executable, found %s\n' "${#EFI_FILES[@]}" >&2
  find "$TARGET/$RUST_TARGET/release" -maxdepth 1 -type f -printf '%f\n' >&2 || true
  exit 1
}
cp "${EFI_FILES[0]}" "$OUT/BOOTX64.EFI"
[[ $(od -An -N2 -tx1 "$OUT/BOOTX64.EFI" | tr -d ' \n') == "4d5a" ]] || {
  echo "built bootloader is not a PE/COFF executable" >&2; exit 1;
}
efi_sha=$(sha256sum "$OUT/BOOTX64.EFI" | sed -n 's/ .*//p')
transformer_sha=$(sha256sum "$ROOT/$BOOTLOADER_TRANSFORMER" | sed -n 's/ .*//p')
echo "K0_BOOTLOADER_SOURCE=PASS tag=$BOOTLOADER_TAG commit=$actual_commit"
echo "K0_BOOTLOADER_TRANSFORM=PASS sha256=$transformer_sha"
echo "K0_BOOTLOADER_EFI=PASS sha256=$efi_sha"

# Preserve the immutable upstream BootConfig template, then set the WSM target
# GOP minimum through a small host-side Free Pascal generator. The FPC kernel
# embeds this exact 133-byte result; no Rust-side WSM policy or kernel is added.
CONFIG_COMMIT=f5b78005d448d91bb3f1e3688e49cd47bc49ea88
BASE="https://raw.githubusercontent.com/juv4uk/wsm-os-lisp/$CONFIG_COMMIT"
TEMPLATE="$OUT/bootloader-config.template.bin"
curl --fail --location --retry 3 "$BASE/src/bootloader-config.bin" -o "$TEMPLATE"
template_sha=$(git hash-object "$TEMPLATE")
[[ "$template_sha" == "3eec812997bbd748b9fb8ae5dd9694985f32181b" ]] || {
  echo "boot config template blob mismatch: $template_sha" >&2; exit 1;
}
GENERATOR_OUT="$HOST_TOOLS"
"$GENERATOR_OUT/bin/wsm_boot_config" "$TEMPLATE" "$OUT/bootloader-config.bin" \
  > "$GENERATOR_OUT/generate.log" 2>&1 || {
    cat "$GENERATOR_OUT/generate.log" >&2
    echo "FPC GOP config generation failed" >&2
    exit 1
  }
cat "$GENERATOR_OUT/generate.log"
cfg_sha=$(git hash-object "$OUT/bootloader-config.bin")
[[ "$cfg_sha" == "5d7b0c72c2ec8670bc0883d91bda657d8727b20d598617520b96f177fe93f1c7" ]] || {
  echo "generated Full HD boot config blob mismatch: $cfg_sha" >&2; exit 1;
}
echo "K0_BOOT_CONFIG_BLOB=PASS sha256=$cfg_sha width=1920 height=1080"
