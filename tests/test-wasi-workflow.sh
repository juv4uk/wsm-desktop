#!/usr/bin/env bash
set -euo pipefail

root=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
workflow="$root/.github/workflows/fpc-wasi-build.yml"

test -f "$workflow"
grep -Fq 'wasmtime_sha256=a18020674fac4107f329bc9ed720ea9c88e4b30a61e8a527787bcce051123d32' "$workflow"
grep -Fq 'fpc_wasi_sha256=cc672814036883fe44942e0413b1c876b2bf09c062514fb85a7149b9b923182d' "$workflow"
grep -Fq 'printf '\''%s  %s\n'\'' "$wasmtime_sha256" /tmp/wasmtime.tar.xz | sha256sum --check --status' "$workflow"
grep -Fq 'printf '\''%s  %s\n'\'' "$fpc_wasi_sha256" /tmp/fpc-wasi.tar.gz | sha256sum --check --status' "$workflow"

wasmtime_verify_line=$(grep -nF '"$wasmtime_sha256" /tmp/wasmtime.tar.xz | sha256sum --check --status' "$workflow" | cut -d: -f1)
wasmtime_extract_line=$(grep -nF 'tar -xJf /tmp/wasmtime.tar.xz' "$workflow" | cut -d: -f1)
fpc_verify_line=$(grep -nF '"$fpc_wasi_sha256" /tmp/fpc-wasi.tar.gz | sha256sum --check --status' "$workflow" | cut -d: -f1)
fpc_extract_line=$(grep -nF 'tar -xzf /tmp/fpc-wasi.tar.gz' "$workflow" | cut -d: -f1)
test "$wasmtime_verify_line" -lt "$wasmtime_extract_line"
test "$fpc_verify_line" -lt "$fpc_extract_line"

printf '%s\n' 'WASI_WORKFLOW_CHECKSUM_GUARD_PASS'
