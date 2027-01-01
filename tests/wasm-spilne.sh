#!/usr/bin/env bash
# LicenseRef-VOLNOSTI
# Зразки WASM екосистеми під профілем witness (ADR 0016).
#   bash tests/wasm-spilne.sh <перевіряч> <профіль.json> <vy_wasm_run> <wasmtime> тека...
# Зразок: ім'я.wasm, ім'я.out (stdout байт у байт), ім'я.code (код виходу),
# за потреби ім'я.in (stdin). Без жодного зразка перевірка не проходить.
set -euo pipefail
[ "$#" -ge 5 ] || { echo "вжиток: $0 checker profile vy_run wasmtime тека..." >&2; exit 2; }
checker=$1 profile=$2 vy=$3 wt=$4
shift 4
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
found=0 bad=0
for dir in "$@"; do
  for m in "$dir"/*.wasm; do
    [ -f "${m%.wasm}.out" ] && [ -f "${m%.wasm}.code" ] || continue
    base=${m%.wasm}; found=$((found + 1)); in=/dev/null
    [ -f "$base.in" ] && in=$base.in
    echo "== $m"
    "$checker" "$m" --profile "$profile" --tier witness || { bad=1; continue; }
    want=$(tr -d ' \r\n' < "$base.code")
    for engine in vy wasmtime; do
      rc=0
      if [ "$engine" = vy ]; then "$vy" --module "$m" < "$in" > "$tmp/out" || rc=$?
      else "$wt" "$m" < "$in" > "$tmp/out" || rc=$?; fi
      if [ "$rc" = "$want" ] && cmp -s "$tmp/out" "$base.out"; then echo "  $engine: збіг"
      else echo "  $engine: РОЗБІГ, код $rc замість $want"; bad=1; fi
    done
  done
done
echo "зразків: $found"
[ "$found" -gt 0 ] || exit 1
exit "$bad"
