#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Read-only evidence collector for the pinned FPC trunk Guix root.
# It never builds, exports, signs, uploads, publishes, or authorizes substitutes.
set -euo pipefail
export LC_ALL=C

GUIX_BASE32='0123456789abcdfghijklmnpqrsvwxyz'
EXPECTED_SOURCE_COMMIT='9f09d0a4273d3a5430196b8404a32978938af0c1'
EXPECTED_SOURCE_SHA256='0as02bjhln2dprzmrlra3lrmkx146nr0xjvxiah12fiqw8k0r93w'
EXPECTED_OUTPUT_NAME='fpc-trunk-3.3.1-0.9f09d0a'

root_store_path=''
derivation_path=''
wsm_channel_commit=''
guix_channel_commit=''
source_commit=''
source_sha256=''
guix_bin='guix'
output=''
force=false

usage() {
  cat >&2 <<'USAGE'
Usage: capture-fpc-trunk-cache-manifest.sh
  --root-store-path PATH
  --derivation-path PATH
  --wsm-channel-commit SHA40
  --guix-channel-commit SHA40
  --source-commit SHA40
  --source-sha256 GUIX_BASE32_52
  --output FILE
  [--guix-bin PATH]
  [--force]
USAGE
}

while (($#)); do
  case "$1" in
    --root-store-path) root_store_path="${2:?missing value}"; shift 2 ;;
    --derivation-path) derivation_path="${2:?missing value}"; shift 2 ;;
    --wsm-channel-commit) wsm_channel_commit="${2:?missing value}"; shift 2 ;;
    --guix-channel-commit) guix_channel_commit="${2:?missing value}"; shift 2 ;;
    --source-commit) source_commit="${2:?missing value}"; shift 2 ;;
    --source-sha256) source_sha256="${2:?missing value}"; shift 2 ;;
    --guix-bin) guix_bin="${2:?missing value}"; shift 2 ;;
    --output) output="${2:?missing value}"; shift 2 ;;
    --force) force=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage; exit 2 ;;
  esac
done

fail() {
  echo "capture-fpc-trunk-cache-manifest: $*" >&2
  exit 2
}

[[ -n "$root_store_path" && -n "$derivation_path" &&
   -n "$wsm_channel_commit" && -n "$guix_channel_commit" &&
   -n "$source_commit" && -n "$source_sha256" && -n "$output" ]] ||
  { usage; exit 2; }

[[ "$root_store_path" =~ ^/gnu/store/[$GUIX_BASE32]{32}-$EXPECTED_OUTPUT_NAME$ ]] ||
  fail "invalid FPC trunk output path: $root_store_path"
[[ "$derivation_path" =~ ^/gnu/store/[$GUIX_BASE32]{32}-$EXPECTED_OUTPUT_NAME\.drv$ ]] ||
  fail "invalid FPC trunk derivation path: $derivation_path"
[[ "$wsm_channel_commit" =~ ^[0-9a-f]{40}$ ]] ||
  fail "invalid WSM channel commit: $wsm_channel_commit"
[[ "$guix_channel_commit" =~ ^[0-9a-f]{40}$ ]] ||
  fail "invalid Guix channel commit: $guix_channel_commit"
[[ "$source_commit" =~ ^[0-9a-f]{40}$ ]] ||
  fail "invalid FPC source commit: $source_commit"
[[ "$source_sha256" =~ ^[$GUIX_BASE32]{52}$ ]] ||
  fail "invalid Guix source SHA-256: $source_sha256"
[[ "$source_commit" == "$EXPECTED_SOURCE_COMMIT" ]] ||
  fail "FPC source commit does not match the collector's pinned recipe"
[[ "$source_sha256" == "$EXPECTED_SOURCE_SHA256" ]] ||
  fail "FPC source SHA-256 does not match the collector's pinned recipe"
command -v jq >/dev/null 2>&1 || fail "jq is required"
command -v sha256sum >/dev/null 2>&1 || fail "sha256sum is required"

tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/wsm-fpc-cache.XXXXXX")"
trap 'rm -rf "$tmpdir"' EXIT HUP INT TERM
evidence_file="$tmpdir/command-evidence.ndjson"
: > "$evidence_file"

# Run a query directly as argv; preserve both streams and their digests.
run_query() {
  local label="$1"
  shift
  local stdout_file="$tmpdir/$label.stdout"
  local stderr_file="$tmpdir/$label.stderr"
  local exit_code=0
  "$@" >"$stdout_file" 2>"$stderr_file" || exit_code=$?

  local stdout_sha stderr_sha
  stdout_sha="$(sha256sum "$stdout_file" | cut -d' ' -f1)"
  stderr_sha="$(sha256sum "$stderr_file" | cut -d' ' -f1)"
  jq -n --args \
    --argjson exit_code "$exit_code" \
    --arg encoding "utf-8" \
    --rawfile stdout_utf8 "$stdout_file" \
    --rawfile stderr_utf8 "$stderr_file" \
    --arg stdout_sha256 "$stdout_sha" \
    --arg stderr_sha256 "$stderr_sha" \
    '$ARGS.positional as $argv |
      {argv:$argv,exit_code:$exit_code,encoding:$encoding,
       stdout_utf8:$stdout_utf8,stderr_utf8:$stderr_utf8,
       stdout_sha256:$stdout_sha256,stderr_sha256:$stderr_sha256}' \
    -- "$@" >> "$evidence_file"

  if ((exit_code != 0)); then
    local detail
    detail="$(cat "$stderr_file")"
    [[ -n "$detail" ]] || detail="$(cat "$stdout_file")"
    [[ -n "$detail" ]] || detail="no command output"
    fail "command failed (exit $exit_code): $*: $detail"
  fi
  printf '%s\n' "$stdout_file"
}

parse_store_paths() {
  local input_file="$1"
  local label="$2"
  local output_file="$3"
  local raw item line_number=0
  : > "$output_file"

  while IFS= read -r raw || [[ -n "$raw" ]]; do
    ((line_number += 1))
    item="${raw///}"
    item="${item#"${item%%[![:space:]]*}"}"
    item="${item%"${item##*[![:space:]]}"}"
    [[ -z "$item" ]] && continue
    [[ "$item" =~ ^/gnu/store/[$GUIX_BASE32]{32}-[^/[:space:]]+$ ]] ||
      fail "invalid store path in $label output at line $line_number: $item"
    printf '%s\n' "$item" >> "$output_file"
  done < "$input_file"

  [[ -s "$output_file" ]] || fail "$label returned no store paths"
  local total unique
  total="$(wc -l < "$output_file" | tr -d ' ')"
  unique="$(sort -u "$output_file" | wc -l | tr -d ' ')"
  [[ "$total" == "$unique" ]] || fail "$label returned duplicate store paths"
  LC_ALL=C sort "$output_file" -o "$output_file"
}

version_file="$(run_query guix-version "$guix_bin" --version)"
guix_version="$(tr -d '\r\n' < "$version_file")"
[[ -n "$guix_version" ]] || fail "guix --version returned empty output"

derivers_raw="$(run_query root-derivers "$guix_bin" gc --derivers "$root_store_path")"
parse_store_paths "$derivers_raw" "guix gc --derivers" "$tmpdir/derivers.txt"
while IFS= read -r item; do
  [[ "$item" =~ ^/gnu/store/[$GUIX_BASE32]{32}-[A-Za-z0-9+._=-]+\.drv$ ]] ||
    fail "guix gc --derivers returned a non-.drv store path: $item"
done < "$tmpdir/derivers.txt"
grep -Fxq "$derivation_path" "$tmpdir/derivers.txt" ||
  fail "provided derivation is not reported by guix gc --derivers for the root"

closure_raw="$(run_query root-requisites "$guix_bin" gc --requisites "$root_store_path")"
parse_store_paths "$closure_raw" "guix gc --requisites" "$tmpdir/closure.txt"
grep -Fxq "$root_store_path" "$tmpdir/closure.txt" ||
  fail "transitive closure does not contain the FPC root"

size_file="$(run_query root-size "$guix_bin" size "$root_store_path")"
[[ -s "$size_file" ]] || fail "guix size returned an empty report"

derivers_json="$(jq -R -s 'split("\n") | map(select(length > 0))' "$tmpdir/derivers.txt")"
closure_json="$(jq -R -s 'split("\\n") | map(select(length > 0))' "$tmpdir/closure.txt")"
evidence_json="$(jq -s '.' "$evidence_file")"
guix_size_report="$(cat "$size_file")"
captured_at_utc="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

out_dir="$(dirname "$output")"
out_name="$(basename "$output")"
mkdir -p "$out_dir"
if [[ -e "$output" && "$force" != true ]]; then
  fail "output already exists (use --force to replace): $output"
fi
temp_output="$out_dir/.$out_name.tmp.$$"
trap 'rm -rf "$tmpdir"; rm -f "$temp_output"' EXIT HUP INT TERM

jq -S -n \
  --arg captured_at_utc "$captured_at_utc" \
  --arg guix_version "$guix_version" \
  --arg root_store_path "$root_store_path" \
  --arg derivation_path "$derivation_path" \
  --arg wsm_channel_commit "$wsm_channel_commit" \
  --arg guix_channel_commit "$guix_channel_commit" \
  --arg source_commit "$source_commit" \
  --arg source_sha256 "$source_sha256" \
  --arg guix_size_report "$guix_size_report" \
  --argjson derivers "$derivers_json" \
  --argjson closure "$closure_json" \
  --argjson evidence "$evidence_json" \
  '{
    schema:"wsm-fpc-trunk-cache-root/1",
    evidence_status:"captured_for_review",
    publication_authorized:false,
    captured_at_utc:$captured_at_utc,
    package:{
      name:"fpc-trunk",
      version:"3.3.1",
      license_metadata_status:"not_evaluated_by_this_collector"
    },
    asserted_inputs:{
      wsm_channel_commit:$wsm_channel_commit,
      guix_channel_commit:$guix_channel_commit,
      fpc_source_repository:"https://gitlab.com/freepascal.org/fpc/source.git",
      fpc_source_commit:$source_commit,
      fpc_source_sha256_base32:$source_sha256
    },
    input_binding:{
      status:"UNVERIFIED",
      required_external_evidence:
        "A separately signed or attested build-provenance record must bind the WSM commit, Guix lock commit, FPC source commit/hash, root store path, and derivation path. This collector does not verify that binding."
    },
    root:{
      store_path:$root_store_path,
      derivation_path:$derivation_path,
      derivers_reported_by_guix:$derivers
    },
    closure:{
      store_paths:$closure,
      store_path_count:($closure|length),
      guix_size_report:$guix_size_report
    },
    tool:{guix_version:$guix_version},
    command_evidence:$evidence,
    policy:{
      scope:"fpc-trunk-root-and-its-measured-transitive-closure-only",
      publication:"blocked_pending_channel_trust_and_license_review",
      notes:[
        "This file records paths; it does not authorize redistribution.",
        "Review license/provenance per closure member before publication.",
        "Do not add vyshnia-m0, vyshnia-fp, or the whole image implicitly.",
        "Do not add these WSM-owned paths to the upstream H170 Free cache."
      ]
    }
  }' > "$temp_output"

if [[ -e "$output" && "$force" != true ]]; then
  fail "output appeared during capture (use --force to replace): $output"
fi
mv -f -- "$temp_output" "$output"
trap 'rm -rf "$tmpdir"' EXIT HUP INT TERM

printf 'Captured %s measured store paths for fpc-trunk root; publication_authorized=false; %s\n' \
  "$(jq -r '.closure.store_path_count' "$output")" "$output"
\r'/}"
    item="${item#"${item%%[![:space:]]*}"}"
    item="${item%"${item##*[![:space:]]}"}"
    [[ -z "$item" ]] && continue
    [[ "$item" =~ ^/gnu/store/[$GUIX_BASE32]{32}-[^/[:space:]]+$ ]] ||
      fail "invalid store path in $label output at line $line_number: $item"
    printf '%s\n' "$item" >> "$output_file"
  done < "$input_file"

  [[ -s "$output_file" ]] || fail "$label returned no store paths"
  local total unique
  total="$(wc -l < "$output_file" | tr -d ' ')"
  unique="$(sort -u "$output_file" | wc -l | tr -d ' ')"
  [[ "$total" == "$unique" ]] || fail "$label returned duplicate store paths"
  LC_ALL=C sort "$output_file" -o "$output_file"
}

version_file="$(run_query guix-version "$guix_bin" --version)"
guix_version="$(tr -d '\\r\\n' < "$version_file")"
[[ -n "$guix_version" ]] || fail "guix --version returned empty output"

derivers_raw="$(run_query root-derivers "$guix_bin" gc --derivers "$root_store_path")"
parse_store_paths "$derivers_raw" "guix gc --derivers" "$tmpdir/derivers.txt"
while IFS= read -r item; do
  [[ "$item" =~ ^/gnu/store/[$GUIX_BASE32]{32}-[A-Za-z0-9+._=-]+\.drv$ ]] ||
    fail "guix gc --derivers returned a non-.drv store path: $item"
done < "$tmpdir/derivers.txt"
grep -Fxq "$derivation_path" "$tmpdir/derivers.txt" ||
  fail "provided derivation is not reported by guix gc --derivers for the root"

closure_raw="$(run_query root-requisites "$guix_bin" gc --requisites "$root_store_path")"
parse_store_paths "$closure_raw" "guix gc --requisites" "$tmpdir/closure.txt"
grep -Fxq "$root_store_path" "$tmpdir/closure.txt" ||
  fail "transitive closure does not contain the FPC root"

size_file="$(run_query root-size "$guix_bin" size "$root_store_path")"
[[ -s "$size_file" ]] || fail "guix size returned an empty report"

derivers_json="$(jq -R -s 'split("\\n") | map(select(length > 0))' "$tmpdir/derivers.txt")"
closure_json="$(jq -R -s 'split("\\n") | map(select(length > 0))' "$tmpdir/closure.txt")"
evidence_json="$(jq -s '.' "$evidence_file")"
guix_size_report="$(cat "$size_file")"
captured_at_utc="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

out_dir="$(dirname "$output")"
out_name="$(basename "$output")"
mkdir -p "$out_dir"
if [[ -e "$output" && "$force" != true ]]; then
  fail "output already exists (use --force to replace): $output"
fi
temp_output="$out_dir/.$out_name.tmp.$$"
trap 'rm -rf "$tmpdir"; rm -f "$temp_output"' EXIT HUP INT TERM

jq -S -n \
  --arg captured_at_utc "$captured_at_utc" \
  --arg guix_version "$guix_version" \
  --arg root_store_path "$root_store_path" \
  --arg derivation_path "$derivation_path" \
  --arg wsm_channel_commit "$wsm_channel_commit" \
  --arg guix_channel_commit "$guix_channel_commit" \
  --arg source_commit "$source_commit" \
  --arg source_sha256 "$source_sha256" \
  --arg guix_size_report "$guix_size_report" \
  --argjson derivers "$derivers_json" \
  --argjson closure "$closure_json" \
  --argjson evidence "$evidence_json" \
  '{
    schema:"wsm-fpc-trunk-cache-root/1",
    evidence_status:"captured_for_review",
    publication_authorized:false,
    captured_at_utc:$captured_at_utc,
    package:{
      name:"fpc-trunk",
      version:"3.3.1",
      license_metadata_status:"not_evaluated_by_this_collector"
    },
    asserted_inputs:{
      wsm_channel_commit:$wsm_channel_commit,
      guix_channel_commit:$guix_channel_commit,
      fpc_source_repository:"https://gitlab.com/freepascal.org/fpc/source.git",
      fpc_source_commit:$source_commit,
      fpc_source_sha256_base32:$source_sha256
    },
    input_binding:{
      status:"UNVERIFIED",
      required_external_evidence:
        "A separately signed or attested build-provenance record must bind the WSM commit, Guix lock commit, FPC source commit/hash, root store path, and derivation path. This collector does not verify that binding."
    },
    root:{
      store_path:$root_store_path,
      derivation_path:$derivation_path,
      derivers_reported_by_guix:$derivers
    },
    closure:{
      store_paths:$closure,
      store_path_count:($closure|length),
      guix_size_report:$guix_size_report
    },
    tool:{guix_version:$guix_version},
    command_evidence:$evidence,
    policy:{
      scope:"fpc-trunk-root-and-its-measured-transitive-closure-only",
      publication:"blocked_pending_channel_trust_and_license_review",
      notes:[
        "This file records paths; it does not authorize redistribution.",
        "Review license/provenance per closure member before publication.",
        "Do not add vyshnia-m0, vyshnia-fp, or the whole image implicitly.",
        "Do not add these WSM-owned paths to the upstream H170 Free cache."
      ]
    }
  }' > "$temp_output"

if [[ -e "$output" && "$force" != true ]]; then
  fail "output appeared during capture (use --force to replace): $output"
fi
mv -f -- "$temp_output" "$output"
trap 'rm -rf "$tmpdir"' EXIT HUP INT TERM

printf 'Captured %s measured store paths for fpc-trunk root; publication_authorized=false; %s\n' \
  "$(jq -r '.closure.store_path_count' "$output")" "$output"
