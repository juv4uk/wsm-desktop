#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Source this file from the repository root or by its absolute path.

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'Source this file: . scripts/activate-local-tools.sh\n' >&2
  exit 2
fi

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P) || return 2
tool_root=$repo/bazar/local-tools
native_env=$tool_root/native/env.sh
local_config=$tool_root/toolchain-paths.sh

if [[ -r "$local_config" ]]; then
  # shellcheck disable=SC1090
  . "$local_config"
fi

if [[ -r "$native_env" ]]; then
  # shellcheck disable=SC1090
  . "$native_env"
  if [[ -n "${FPC_KOI8U_REAL:-}" ]]; then
    FPC_PREFIX=${FPC_KOI8U_REAL%/bin/fpc}
  fi
fi
embedded_toolchain=${WSM_EMBEDDED_TOOLCHAIN:-$tool_root/embedded/toolchain}
wasi_root=${WSM_WASI_ROOT:-$tool_root/wasi}

if [[ ! -x "$FPC_PREFIX/bin/fpc" || ! -r "$PPC_CONFIG_PATH/fpc.cfg" || ! -d "$PPC_EXEC_PATH" ]]; then
  printf 'Set valid FPC_PREFIX, PPC_CONFIG_PATH, and PPC_EXEC_PATH in %s\n' "$local_config" >&2
  return 2
fi
if [[ ! -x "$embedded_toolchain/bin/x86_64-linux/ppcrossx64" || ! -d "$embedded_toolchain/units/x86_64-embedded/rtl" ]]; then
  printf 'Embedded FPC toolchain is missing under %s\n' "$embedded_toolchain" >&2
  return 2
fi
if [[ ! -x "$wasi_root/compiler/ppcrosswasm32" || ! -d "$wasi_root/rtl/units/wasm32-wasip1" ]]; then
  printf 'WASI FPC compiler or RTL is missing under %s\n' "$wasi_root" >&2
  return 2
fi
for wasi_package in rtl-objpas fcl-base fcl-json; do
  if [[ ! -d "$wasi_root/packages/$wasi_package/units/wasm32-wasip1" ]]; then
    printf 'WASI package units are missing under %s/packages/%s\n' "$wasi_root" "$wasi_package" >&2
    return 2
  fi
done

FPC=$FPC_PREFIX/bin/fpc
if [[ -x "$tool_root/native/bin/fpc" ]]; then
  FPC=$tool_root/native/bin/fpc
fi
if [[ $(PPC_CONFIG_PATH=$PPC_CONFIG_PATH PPC_EXEC_PATH=$PPC_EXEC_PATH "$FPC" -iV) != 3.3.1 ]]; then
  printf 'Expected FPC 3.3.1 at %s\n' "$FPC" >&2
  return 2
fi
mkdir -p "$tool_root/bazar"
mkdir -p "$tool_root/build"
export FPC_PREFIX
export PPC_CONFIG_PATH PPC_EXEC_PATH FPC
export BAZAR_ROOT=$tool_root/bazar
export WSM_PROGRAM_CACHE=$tool_root/build
export FPC_COMPILER=$embedded_toolchain/bin/x86_64-linux/ppcrossx64
export FPC_RTL=$embedded_toolchain/units/x86_64-embedded/rtl
export FPC_WASI_COMPILER=$wasi_root/compiler/ppcrosswasm32
export FPC_WASI_RTL=$wasi_root/rtl/units/wasm32-wasip1
export FPC_WASI_OBJPAS=$wasi_root/packages/rtl-objpas/units/wasm32-wasip1
export FPC_WASI_FCL_BASE=$wasi_root/packages/fcl-base/units/wasm32-wasip1
export FPC_WASI_FCL_JSON=$wasi_root/packages/fcl-json/units/wasm32-wasip1
export PATH="$tool_root/build/native:$tool_root/native/dist:$FPC_PREFIX/bin:$PPC_EXEC_PATH:$embedded_toolchain/bin/x86_64-linux:$wasi_root/compiler:$repo/tools/pascal:$PATH"

if ! command -v qemu-img >/dev/null 2>&1 && command -v qemu-img.exe >/dev/null 2>&1; then
  qemu-img() { command qemu-img.exe "$@"; }
fi

printf 'WSM local tools active; BAZAR_ROOT=%s\n' "$BAZAR_ROOT"