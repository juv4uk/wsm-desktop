#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Evidence for the FPC bootstrap stage; this is not a DDC verdict.
set -euo pipefail
fail() { printf 'kistochka provenance: %s\n' "$*" >&2; exit 1; }
hash_file() { [[ -f "$1" ]] || fail "missing file: $1"; sha256sum < "$1" | cut -d' ' -f1; }
for cmd in git jq make sha256sum readlink cut find; do
  command -v "$cmd" >/dev/null || fail "missing command: $cmd"
done
root="$(git rev-parse --show-toplevel 2>/dev/null)" || fail 'not in a Git worktree'
cd "$root"
git diff --quiet && git diff --cached --quiet || fail 'tracked source tree is dirty'
[[ -z "$(git status --porcelain --untracked-files=all)" ]] || fail 'worktree contains untracked or modified files'

fpc=${FPC:-fpc}
driver="$(command -v "$fpc" || true)"
[[ -n "$driver" && -x "$driver" ]] || fail "FPC not found: $fpc"
driver="$(readlink -f "$driver")"
version="$("$fpc" -iV)"
cpu="$("$fpc" -iTP)"
os="$("$fpc" -iTO)"
[[ -n "$version" && -n "$cpu" && -n "$os" ]] || fail 'FPC identity query failed'

config_path=${PPC_CONFIG_PATH:-}
config_file=
if [[ -n "$config_path" ]]; then
  if [[ -f "$config_path" ]]; then
    config_file="$config_path"
  elif [[ -f "${config_path%/}/fpc.cfg" ]]; then
    config_file="${config_path%/}/fpc.cfg"
  fi
fi
config_hash=null
[[ -z "$config_file" ]] || config_hash="$(hash_file "$config_file")"

backend="$driver"
backend_kind=fpc-driver-fallback
case "${cpu,,}" in
  x86_64|amd64) backend_name=ppcx64 ;;
  aarch64|arm64) backend_name=ppca64 ;;
  i386|i486|i586|i686) backend_name=ppc386 ;;
  arm*) backend_name=ppcarm ;;
  *) backend_name= ;;
esac
if [[ -n "$backend_name" && -n "${PPC_EXEC_PATH:-}" && -x "${PPC_EXEC_PATH%/}/$backend_name" ]]; then
  backend="$(readlink -f "${PPC_EXEC_PATH%/}/$backend_name")"
  backend_kind=fpc-code-generator
fi

candidate=${KISTOCHKA_CANDIDATE:-build/fpc/kistochka-test/kistochka}
candidate_rel="$candidate"
[[ "$candidate" == /* ]] || candidate="$root/$candidate"
selftest=${KISTOCHKA_SELFTEST_OUTCOME:-not-recorded}
candidate_status=missing
candidate_hash=null
if [[ -f "$candidate" && -x "$candidate" ]]; then
  candidate_status=present
  candidate_hash="$(hash_file "$candidate")"
fi
[[ "$selftest" != success || "$candidate_status" == present ]] || fail 'self-test passed but candidate executable is missing'

out=${1:-build/fpc/kistochka-stage0-provenance.json}
[[ "$out" == /* ]] || out="$root/$out"
mkdir -p "$(dirname "$out")"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
: > "$tmp/sources.tsv"
: > "$tmp/inputs.tsv"
source_count=0
while IFS= read -r -d '' path; do
  case "$path" in
    *.pas|*.pp|*.lpr|*.inc)
      printf '%s\t%s\n' "$path" "$(hash_file "$path")" >> "$tmp/sources.tsv"
      source_count=$((source_count + 1))
      ;;
  esac
done < <(git ls-files -z -- tools/pascal/kistochka)
while IFS= read -r -d '' path; do
  git ls-files --error-unmatch -- "$path" >/dev/null 2>&1 || fail "untracked Kistochka source: $path"
done < <(find tools/pascal/kistochka -type f \( -name '*.pas' -o -name '*.pp' -o -name '*.lpr' -o -name '*.inc' \) -print0)
(( source_count > 0 )) || fail 'no tracked Kistochka source files'

for path in \
  tools/pascal/Makefile \
  .github/workflows/fpc-build.yml \
  .github/actions/fpc/action.yml \
  scripts/fpc-package.sha256 \
  scripts/install-fpc-package.sh \
  scripts/kistochka-stage0-provenance.sh
do
  [[ -f "$path" ]] && git ls-files --error-unmatch -- "$path" >/dev/null 2>&1 || fail "missing/untracked build input: $path"
  printf '%s\t%s\n' "$path" "$(hash_file "$path")" >> "$tmp/inputs.tsv"
done

sources_json="$(jq -Rn '[inputs | split("\t") | {path:.[0],sha256:.[1]}]' < "$tmp/sources.tsv")"
inputs_json="$(jq -Rn '[inputs | split("\t") | {path:.[0],sha256:.[1]}]' < "$tmp/inputs.tsv")"
make -s -n -C tools/pascal kistochka-selftest > "$tmp/build-plan.txt"
plan="$out.build-plan.txt"
cp "$tmp/build-plan.txt" "$plan"
plan_hash="$(hash_file "$plan")"
source_hash="$(hash_file "$tmp/sources.tsv")"
driver_hash="$(hash_file "$driver")"
backend_hash="$(hash_file "$backend")"

jq -n \
  --arg commit "$(git rev-parse HEAD)" \
  --arg tree "$(git rev-parse 'HEAD^{tree}')" \
  --arg source_hash "$source_hash" \
  --argjson source_count "$source_count" \
  --argjson sources "$sources_json" \
  --arg fpc "$fpc" --arg version "$version" --arg cpu "$cpu" --arg os "$os" \
  --arg config_path "$config_path" --arg config_hash "$config_hash" \
  --arg driver "$driver" --arg driver_hash "$driver_hash" \
  --arg backend "$backend" --arg backend_kind "$backend_kind" --arg backend_hash "$backend_hash" \
  --arg candidate "$candidate_rel" --arg candidate_status "$candidate_status" --arg candidate_hash "$candidate_hash" \
  --arg selftest "$selftest" --arg plan_file "$(basename "$plan")" --arg plan_hash "$plan_hash" \
  --argjson inputs "$inputs_json" \
  '{
    schema:"wsm.kistochka.stage0-provenance.v1",
    stage:"stage0-fpc-bootstrap",
    ddc_status:"NOT_YET_APPLICABLE",
    ddc_reason:"Kistochka does not yet compile its complete own source tree.",
    source:{
      commit:$commit,tree:$tree,worktree_clean:true,
      manifest_sha256:$source_hash,file_count:$source_count,files:$sources
    },
    bootstrap_compiler:{
      name:"Free Pascal",command:$fpc,version:$version,target:{cpu:$cpu,os:$os},
      driver:{path:$driver,sha256:$driver_hash},
      configuration:{path:$config_path,file_sha256:(if $config_hash=="null" then null else $config_hash end)},
      code_generator:{kind:$backend_kind,path:$backend,sha256:$backend_hash}
    },
    candidate:{
      kind:"Kistochka executable candidate (not self-hosted)",path:$candidate,
      status:$candidate_status,sha256:(if $candidate_hash=="null" then null else $candidate_hash end)
    },
    checks:{kistochka_selftest_workflow_outcome:$selftest,ddc:"NOT_RUN"},
    build:{plan_file:$plan_file,plan_sha256:$plan_hash,inputs:$inputs}
  }' > "$tmp/manifest.json"
mv "$tmp/manifest.json" "$out"
printf 'Kistochka Stage-0 provenance: %s\nDDC: NOT_YET_APPLICABLE\n' "$out"
