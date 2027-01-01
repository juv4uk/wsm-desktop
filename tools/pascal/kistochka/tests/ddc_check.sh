#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Run a separately attested Diverse Double-Compilation check for Kistochka.
set -eu
LC_ALL=C; export LC_ALL

not_applicable() {
  printf 'KISTOCHKA-DDC-NOT_YET_APPLICABLE: %s\n' "$*"
  exit 2
}

fail() {
  printf 'KISTOCHKA-DDC-FAIL: %s\n' "$*" >&2
  exit 1
}

if [ "$#" -ne 7 ]; then
  not_applicable 'provide trusted FPC driver/backend, config directory, candidate, reviewed trust record, source directory, and exact FPC flags'
fi

trusted_fpc=$1
trusted_backend=$2
config_dir=$3
candidate=$4
trust_record=$5
source_dir=$6
fpc_flags=$7

if [ -z "$trusted_fpc" ] || [ -z "$trusted_backend" ] ||
   [ -z "$config_dir" ] || [ -z "$candidate" ] ||
   [ -z "$trust_record" ] || [ -z "$fpc_flags" ]; then
  not_applicable 'one or more DDC inputs are not configured'
fi

resolve_executable() {
  path=$1
  case "$path" in
    */*) ;;
    *) path=$(command -v "$path" 2>/dev/null || true) ;;
  esac
  [ -n "$path" ] && [ -f "$path" ] && [ -x "$path" ] || return 1
  dir=$(CDPATH= cd -- "$(dirname -- "$path")" && pwd -P) || return 1
  printf '%s/%s\n' "$dir" "$(basename -- "$path")"
}

trusted_fpc=$(resolve_executable "$trusted_fpc") ||
  not_applicable 'trusted FPC driver is unavailable'
trusted_backend=$(resolve_executable "$trusted_backend") ||
  not_applicable 'trusted FPC backend is unavailable'
[ "$(basename -- "$trusted_backend")" = ppcx64 ] ||
  not_applicable 'trusted backend must be the explicitly selected ppcx64 executable'
candidate=$(resolve_executable "$candidate") ||
  not_applicable 'candidate compiler executable is unavailable'
[ -f "$trust_record" ] || not_applicable 'reviewed DDC trust record is unavailable'
[ -d "$config_dir" ] || not_applicable 'pinned FPC config directory is unavailable'
[ -f "$config_dir/fpc.cfg" ] || not_applicable 'pinned FPC config has no fpc.cfg'
[ -d "$source_dir" ] || fail "source directory does not exist: $source_dir"
source_dir=$(CDPATH= cd -- "$source_dir" && pwd -P) ||
  fail 'cannot resolve source directory'
config_dir=$(CDPATH= cd -- "$config_dir" && pwd -P) ||
  fail 'cannot resolve FPC config directory'

read_field() {
  key=$1
  field_count=0
  field_value=
  field_line=
  while IFS= read -r field_line || [ -n "$field_line" ]; do
    case "$field_line" in
      "$key"=*)
        field_count=$((field_count + 1))
        field_value=${field_line#*=}
        ;;
    esac
  done < "$trust_record"
  [ "$field_count" -eq 1 ] || return 1
  FIELD_VALUE=$field_value
  [ -n "$FIELD_VALUE" ]
}

required_field() {
  read_field "$1" || not_applicable "trust record is incomplete or ambiguous: $1"
}

required_field format; record_format=$FIELD_VALUE
required_field reviewed; reviewed=$FIELD_VALUE
required_field source_revision; source_revision=$FIELD_VALUE
required_field source_manifest_sha256; expected_source_manifest=$FIELD_VALUE
required_field trusted_compiler_version; expected_version=$FIELD_VALUE
required_field trusted_compiler_driver_sha256; expected_driver_sha=$FIELD_VALUE
required_field trusted_compiler_backend_sha256; expected_backend_sha=$FIELD_VALUE
required_field compiler_config_manifest_sha256; expected_config_sha=$FIELD_VALUE
required_field trusted_compiler_source; compiler_source=$FIELD_VALUE
required_field trusted_compiler_source_commit; compiler_source_commit=$FIELD_VALUE
required_field trusted_compiler_bootstrap_sha256; bootstrap_sha=$FIELD_VALUE
required_field dependency_manifest_sha256; dependencies_sha=$FIELD_VALUE
required_field compiler_flags_sha256; expected_flags_sha=$FIELD_VALUE
required_field target_abi; expected_target=$FIELD_VALUE
required_field build_environment; build_environment=$FIELD_VALUE
required_field candidate_sha256; expected_candidate_sha=$FIELD_VALUE

[ "$record_format" = 1 ] || fail "unsupported trust-record format: $record_format"
[ "$reviewed" = yes ] || not_applicable 'trust record has not been explicitly reviewed'

is_sha256() {
  case "$1" in
    *[!0-9a-f]*|'') return 1 ;;
  esac
  [ "${#1}" -eq 64 ]
}

sha256_field() {
  IFS=' ' read -r sha_value sha_name || return 1
  is_sha256 "$sha_value" || return 1
  printf '%s\n' "$sha_value"
}

sha256_file() {
  sha_output=$(sha256sum "$1") || return 1
  printf '%s\n' "$sha_output" | sha256_field
}

sha256_stdin() {
  sha_output=$(sha256sum) || return 1
  printf '%s\n' "$sha_output" | sha256_field
}

for digest in "$expected_source_manifest" "$expected_driver_sha" \
  "$expected_backend_sha" "$expected_config_sha" "$bootstrap_sha" \
  "$dependencies_sha" "$expected_flags_sha" "$expected_candidate_sha"; do
  is_sha256 "$digest" || fail "invalid SHA-256 value in trust record: $digest"
done
for value in "$source_revision" "$compiler_source" "$compiler_source_commit" \
  "$expected_target" "$build_environment"; do
  case "$value" in *[[:space:]]*) fail "trust-record values must not contain whitespace: $value" ;; esac
done

tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT HUP INT TERM

write_source_manifest() {
  file_list=$tmp_dir/source-files
  (
    cd "$source_dir"
    find . \( -type f -o -type l \) \
      \( -name '*.pas' -o -name '*.pp' -o -name '*.lpr' -o -name '*.inc' \) \
      -print0
  ) > "$file_list" || fail 'cannot enumerate Kistochka source files'
  [ -s "$file_list" ] || fail 'Kistochka source manifest is empty'
  (cd "$source_dir" && sort -z "$file_list" | xargs -0 sha256sum) > "$1" ||
    fail 'cannot hash Kistochka source files'
}

write_config_manifest() {
  file_list=$tmp_dir/config-files
  (
    cd "$config_dir"
    find . \( -type f -o -type l \) -print0
  ) > "$file_list" || fail 'cannot enumerate FPC config files'
  [ -s "$file_list" ] || fail 'FPC config manifest is empty'
  (cd "$config_dir" && sort -z "$file_list" | xargs -0 sha256sum) > "$1" ||
    fail 'cannot hash FPC config files'
}

write_source_manifest "$tmp_dir/source-manifest.before"
source_manifest_sha=$(sha256_file "$tmp_dir/source-manifest.before")
[ "$source_manifest_sha" = "$expected_source_manifest" ] ||
  fail "source manifest mismatch: expected $expected_source_manifest, got $source_manifest_sha"
write_config_manifest "$tmp_dir/config-manifest.before"
config_manifest_sha=$(sha256_file "$tmp_dir/config-manifest.before")
[ "$config_manifest_sha" = "$expected_config_sha" ] ||
  fail "FPC config manifest mismatch: expected $expected_config_sha, got $config_manifest_sha"

PPC_CONFIG_PATH=$config_dir
PPC_EXEC_PATH=$(dirname -- "$trusted_backend")
export PPC_CONFIG_PATH PPC_EXEC_PATH
version=$("$trusted_fpc" -iV) || fail 'trusted FPC driver could not report its version'
backend_version=$("$trusted_backend" -iV) || fail 'trusted FPC backend could not report its version'
processor=$("$trusted_fpc" -iTP) || fail 'trusted FPC driver could not report target processor'
target_os=$("$trusted_fpc" -iTO) || fail 'trusted FPC driver could not report target OS'
[ "$version" = "$expected_version" ] ||
  fail "trusted compiler version mismatch: expected $expected_version, got $version"
[ "$backend_version" = "$expected_version" ] ||
  fail "trusted backend version mismatch: expected $expected_version, got $backend_version"
target_abi=$processor-$target_os
[ "$target_abi" = "$expected_target" ] ||
  fail "target mismatch: expected $expected_target, got $target_abi"

driver_sha=$(sha256_file "$trusted_fpc")
backend_sha=$(sha256_file "$trusted_backend")
candidate_sha=$(sha256_file "$candidate")
flags_sha=$(printf '%s\n' "$fpc_flags" | sha256_stdin)
[ "$driver_sha" = "$expected_driver_sha" ] ||
  fail 'trusted FPC driver hash does not match the reviewed record'
[ "$backend_sha" = "$expected_backend_sha" ] ||
  fail 'trusted FPC backend hash does not match the reviewed record'
[ "$candidate_sha" = "$expected_candidate_sha" ] ||
  fail 'candidate hash does not match the reviewed record'
[ "$flags_sha" = "$expected_flags_sha" ] ||
  fail 'compiler flags do not match the reviewed record'

# FPC flags are a space-delimited, reviewed Make variable, not shell code.
set -f
# Intentional word splitting preserves the same individual flags passed by Make.
set -- $fpc_flags
set +f
mkdir -p "$tmp_dir/stage1-units"
(
  cd "$source_dir"
  "$trusted_fpc" "$@" -Fu. "-FU$tmp_dir/stage1-units" "-FE$tmp_dir" \
    "-o$tmp_dir/stage1" kistochka.lpr
) || fail 'trusted FPC failed to produce Stage 1'
[ -s "$tmp_dir/stage1" ] || fail 'trusted FPC produced no Stage 1 executable'
chmod +x "$tmp_dir/stage1"

(
  cd "$source_dir"
  "$tmp_dir/stage1" --diag -o "$tmp_dir/stage2" -Fu . kistochka.lpr
) || fail 'Stage 1 failed to produce Stage 2'
[ -s "$tmp_dir/stage2" ] || fail 'Stage 1 produced no Stage 2 executable'

write_source_manifest "$tmp_dir/source-manifest.after"
after_source_manifest_sha=$(sha256_file "$tmp_dir/source-manifest.after")
[ "$after_source_manifest_sha" = "$source_manifest_sha" ] ||
  fail 'Kistochka sources changed while the DDC check was running'
write_config_manifest "$tmp_dir/config-manifest.after"
after_config_manifest_sha=$(sha256_file "$tmp_dir/config-manifest.after")
[ "$after_config_manifest_sha" = "$config_manifest_sha" ] ||
  fail 'FPC config changed while the DDC check was running'
[ "$(sha256_file "$candidate")" = "$candidate_sha" ] ||
  fail 'candidate executable changed while the DDC check was running'
[ "$(sha256_file "$trusted_fpc")" = "$driver_sha" ] ||
  fail 'trusted FPC driver changed while the DDC check was running'
[ "$(sha256_file "$trusted_backend")" = "$backend_sha" ] ||
  fail 'trusted FPC backend changed while the DDC check was running'

if ! cmp -s "$tmp_dir/stage2" "$candidate"; then
  stage2_sha=$(sha256_file "$tmp_dir/stage2")
  printf 'KISTOCHKA-DDC-FAIL: Stage 2 differs from candidate (stage2_sha256=%s candidate_sha256=%s)\n' \
    "$stage2_sha" "$candidate_sha" >&2
  exit 1
fi

printf 'KISTOCHKA-DDC-PASS source_revision=%s source_manifest_sha256=%s trusted_compiler_version=%s trusted_compiler_driver_sha256=%s trusted_compiler_backend_sha256=%s compiler_config_manifest_sha256=%s trusted_compiler_source=%s trusted_compiler_source_commit=%s trusted_compiler_bootstrap_sha256=%s dependency_manifest_sha256=%s compiler_flags_sha256=%s target_abi=%s build_environment=%s candidate_sha256=%s stage2_sha256=%s\n' \
  "$source_revision" "$source_manifest_sha" "$version" "$driver_sha" \
  "$backend_sha" "$config_manifest_sha" "$compiler_source" \
  "$compiler_source_commit" "$bootstrap_sha" "$dependencies_sha" \
  "$flags_sha" "$target_abi" "$build_environment" "$candidate_sha" \
  "$candidate_sha"
