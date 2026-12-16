#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Exercise the public Bazar Nix-base32 command and its fail-closed input contract.
set -eu

ROOT="$(CDPATH= cd -P "$(dirname "$0")/.." && pwd)"
BAZAR="$ROOT/tools/pascal/bazar"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/bazar-nix32-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM

[ -x "$BAZAR" ] || {
  echo "Bazar binary is missing; run make -C tools/pascal bazar first." >&2
  exit 2
}

EMPTY_SHA256=e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855
EMPTY_NIX32=0mdqa9w1p6cmli6976v4wi0sw9r4p5prkj7lzfd1877wk11c9c73
ABC_SHA256=ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad
ABC_NIX32=1b8m03r63zqhnjf7l5wnldhh7c134ap5vpj0850ymkq1iyzicy5s
FPC_WASI_SHA256=acc81b5153f5759d247b7f079c24cfc87865a70f7498d98af72ebc67fad0b3f6
FPC_WASI_NIX32=1xmks3x6gg1fyy5dk63l1yknay68rwj9q1vzgcj9sxgmad8ipj5c

actual="$("$BAZAR" hash nix-base32 "$EMPTY_SHA256")"
[ "$actual" = "$EMPTY_NIX32" ]
actual="$("$BAZAR" hash nix-base32 "$ABC_SHA256")"
[ "$actual" = "$ABC_NIX32" ]
actual="$("$BAZAR" hash nix-base32 "$FPC_WASI_SHA256")"
[ "$actual" = "$FPC_WASI_NIX32" ]
actual="$("$BAZAR" hash nix-base32 "$(printf '%s' "$ABC_SHA256" | tr 'abcdef' 'ABCDEF')")"
[ "$actual" = "$ABC_NIX32" ]

expect_invalid() {
  label="$1"
  digest="$2"
  set +e
  "$BAZAR" hash nix-base32 "$digest" >"$TMP/stdout" 2>"$TMP/stderr"
  status=$?
  set -e
  [ "$status" -eq 1 ] || {
    echo "$label: expected exit 1, got $status" >&2
    cat "$TMP/stderr" >&2
    exit 1
  }
  [ ! -s "$TMP/stdout" ] || {
    echo "$label: invalid digest produced stdout" >&2
    exit 1
  }
  grep -Fq 'SHA-256 має бути рівно 64 hex-символи' "$TMP/stderr"
}

expect_invalid "short digest" "$(printf '%063d' 0)"
expect_invalid "non-hex digest" "$(printf '%064d' 0 | sed 's/0$/z/')"

set +e
"$BAZAR" hash other "$ABC_SHA256" >"$TMP/stdout" 2>"$TMP/stderr"
wrong_mode_status=$?
set -e
[ "$wrong_mode_status" -eq 2 ]

set +e
"$BAZAR" hash nix-base32 >"$TMP/stdout" 2>"$TMP/stderr"
missing_digest_status=$?
set -e
[ "$missing_digest_status" -eq 2 ]

printf '%s\n' 'BAZAR_NIX_BASE32_CLI_SELFTEST_PASS'
