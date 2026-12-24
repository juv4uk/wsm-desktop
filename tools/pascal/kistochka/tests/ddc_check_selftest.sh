#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Exercise DDC applicability, provenance checks, and exact candidate comparison.
set -eu
LC_ALL=C; export LC_ALL

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
ddc_check=$here/ddc_check.sh
tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT HUP INT TERM

sha256_field() {
  IFS=' ' read -r sha_value sha_name || return 1
  case "$sha_value" in
    *[!0-9a-f]*|'') return 1 ;;
  esac
  [ "${#sha_value}" -eq 64 ] || return 1
  printf '%s\n' "$sha_value"
}

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

mkdir "$tmp_dir/no-awk"
cat > "$tmp_dir/no-awk/awk" <<'NO_AWK'
#!/bin/sh
printf 'unexpected AWK invocation\n' >&2
exit 127
NO_AWK
chmod +x "$tmp_dir/no-awk/awk"
PATH="$tmp_dir/no-awk:${PATH:-/usr/bin:/bin}"
export PATH

if sh "$ddc_check" >"$tmp_dir/not-applicable.log" 2>&1; then
  fail 'DDC without inputs must not report success'
else
  rc=$?
  [ "$rc" -eq 2 ] || fail "missing inputs returned $rc instead of 2"
fi
grep -F 'KISTOCHKA-DDC-NOT_YET_APPLICABLE:' "$tmp_dir/not-applicable.log" >/dev/null ||
  fail 'missing inputs did not report NOT_YET_APPLICABLE'
if grep -F 'KISTOCHKA-DDC-PASS' "$tmp_dir/not-applicable.log" >/dev/null; then
  fail 'NOT_YET_APPLICABLE was mislabeled as PASS'
fi

mkdir -p "$tmp_dir/source" "$tmp_dir/config"
printf 'program DdcFixture; begin end.\n' > "$tmp_dir/source/kistochka.lpr"
printf '# compiler config fixture\n' > "$tmp_dir/config/fpc.cfg"
cat > "$tmp_dir/fpc" <<'FPC'
#!/bin/sh
case "${1:-}" in
  -iV) printf '3.3.1\n'; exit 0 ;;
  -iTP) printf 'x86_64\n'; exit 0 ;;
  -iTO) printf 'linux\n'; exit 0 ;;
esac
output=
for arg do
  case "$arg" in -o*) output=${arg#-o} ;; esac
done
[ -n "$output" ] || exit 90
cat > "$output" <<'STAGE1'
#!/bin/sh
[ "${1:-}" = '--diag' ] && [ "${2:-}" = '-o' ] || exit 91
if [ "${DDC_TEST_MISMATCH:-0}" = 1 ]; then
  printf 'different candidate bytes\n' > "$3"
else
  cp "$DDC_TEST_CANDIDATE" "$3"
fi
STAGE1
chmod +x "$output"
FPC
chmod +x "$tmp_dir/fpc"
cp "$tmp_dir/fpc" "$tmp_dir/ppcx64"

cat > "$tmp_dir/candidate" <<'CANDIDATE'
#!/bin/sh
exit 0
CANDIDATE
chmod +x "$tmp_dir/candidate"

source_manifest_sha=$(cd "$tmp_dir/source" &&
  find . -type f \( -name '*.pas' -o -name '*.pp' -o -name '*.lpr' -o -name '*.inc' \) -print0 |
    sort -z | xargs -0 sha256sum | sha256sum | sha256_field)
config_manifest_sha=$(cd "$tmp_dir/config" &&
  find . -type f -print0 | sort -z | xargs -0 sha256sum |
    sha256sum | sha256_field)
driver_sha=$(sha256sum "$tmp_dir/fpc" | sha256_field)
backend_sha=$(sha256sum "$tmp_dir/ppcx64" | sha256_field)
candidate_sha=$(sha256sum "$tmp_dir/candidate" | sha256_field)
flags='-Mfpc -Sh -O2'
flags_sha=$(printf '%s\n' "$flags" | sha256sum | sha256_field)
zeros=0000000000000000000000000000000000000000000000000000000000000000
cat > "$tmp_dir/trust-record" <<RECORD
format=1
reviewed=yes
source_revision=selftest
source_manifest_sha256=$source_manifest_sha
trusted_compiler_version=3.3.1
trusted_compiler_driver_sha256=$driver_sha
trusted_compiler_backend_sha256=$backend_sha
compiler_config_manifest_sha256=$config_manifest_sha
trusted_compiler_source=https://example.invalid/fpc
trusted_compiler_source_commit=0000000000000000000000000000000000000000
trusted_compiler_bootstrap_sha256=$zeros
dependency_manifest_sha256=$zeros
compiler_flags_sha256=$flags_sha
target_abi=x86_64-linux
build_environment=selftest-linux-x86_64
candidate_sha256=$candidate_sha
RECORD

DDC_TEST_CANDIDATE="$tmp_dir/candidate" sh "$ddc_check" \
  "$tmp_dir/fpc" "$tmp_dir/ppcx64" "$tmp_dir/config" "$tmp_dir/candidate" \
  "$tmp_dir/trust-record" "$tmp_dir/source" "$flags" >"$tmp_dir/match.log" 2>&1 || {
    cat "$tmp_dir/match.log"
    fail 'matching Stage 2 and candidate should pass the byte comparison'
  }
grep -F 'KISTOCHKA-DDC-PASS ' "$tmp_dir/match.log" >/dev/null ||
  fail 'matching DDC run did not report PASS'

cp "$tmp_dir/trust-record" "$tmp_dir/duplicate-record"
printf 'candidate_sha256=%s\n' "$candidate_sha" >> "$tmp_dir/duplicate-record"
if DDC_TEST_CANDIDATE="$tmp_dir/candidate" sh "$ddc_check" \
  "$tmp_dir/fpc" "$tmp_dir/ppcx64" "$tmp_dir/config" "$tmp_dir/candidate" \
  "$tmp_dir/duplicate-record" "$tmp_dir/source" "$flags" >"$tmp_dir/duplicate.log" 2>&1; then
  fail 'duplicate trust-record fields must not be accepted'
else
  rc=$?
  [ "$rc" -eq 2 ] || fail "duplicate trust-record field returned $rc instead of 2"
fi
grep -F 'KISTOCHKA-DDC-NOT_YET_APPLICABLE: trust record is incomplete or ambiguous: candidate_sha256' \
  "$tmp_dir/duplicate.log" >/dev/null ||
  fail 'duplicate candidate hash did not report an ambiguous trust record'

if DDC_TEST_CANDIDATE="$tmp_dir/candidate" DDC_TEST_MISMATCH=1 sh "$ddc_check" \
  "$tmp_dir/fpc" "$tmp_dir/ppcx64" "$tmp_dir/config" "$tmp_dir/candidate" \
  "$tmp_dir/trust-record" "$tmp_dir/source" "$flags" >"$tmp_dir/mismatch.log" 2>&1; then
  fail 'mismatched Stage 2 and candidate must fail'
else
  rc=$?
  [ "$rc" -eq 1 ] || fail "byte mismatch returned $rc instead of 1"
fi
grep -F 'KISTOCHKA-DDC-FAIL: Stage 2 differs from candidate' "$tmp_dir/mismatch.log" >/dev/null ||
  fail 'byte mismatch did not produce the expected failure'

printf 'changed source\n' >> "$tmp_dir/source/kistochka.lpr"
if DDC_TEST_CANDIDATE="$tmp_dir/candidate" sh "$ddc_check" \
  "$tmp_dir/fpc" "$tmp_dir/ppcx64" "$tmp_dir/config" "$tmp_dir/candidate" \
  "$tmp_dir/trust-record" "$tmp_dir/source" "$flags" >"$tmp_dir/source-change.log" 2>&1; then
  fail 'source differing from the reviewed manifest must fail'
else
  rc=$?
  [ "$rc" -eq 1 ] || fail "source-manifest mismatch returned $rc instead of 1"
fi
grep -F 'KISTOCHKA-DDC-FAIL: source manifest mismatch' "$tmp_dir/source-change.log" >/dev/null ||
  fail 'source-manifest mismatch did not produce the expected failure'

printf 'KISTOCHKA-DDC-SELFTEST-PASS cases=5\n'
