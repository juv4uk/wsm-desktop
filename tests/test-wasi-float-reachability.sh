#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перевіряє wsm_wasi_float_check на двох рукописних модулях: float у
# досяжному тілі й float лише в недосяжному. Модулі зібрано байтами, щоб
# тест не залежав ні від компілятора, ні від wabt.
set -euo pipefail
export LC_ALL=C.UTF-8

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

fpc_bin="${FPC:-fpc}"
command -v "$fpc_bin" >/dev/null 2>&1 || {
  echo "WASI_FLOAT_CHECK_TEST_SKIP: fpc не знайдено" >&2
  exit 0
}

"$fpc_bin" -Mobjfpc -Sh -O2 -vewn -FU"$work" -o"$work/float-check" \
  "$root/tools/pascal/wsm_wasi_float_check.pas" >"$work/fpc.log" || {
  cat "$work/fpc.log" >&2
  echo "WASI_FLOAT_CHECK_TEST_FAIL: інструмент не компілюється" >&2
  exit 1
}

# Магія + версія, тип ()->(), одна функція, експорт "f", тіло з f64.abs (0x99).
printf '\000asm\001\000\000\000' > "$work/reachable.wasm"
printf '\001\004\001\140\000\000' >> "$work/reachable.wasm"   # type section
printf '\003\002\001\000' >> "$work/reachable.wasm"           # function section
printf '\007\005\001\001f\000\000' >> "$work/reachable.wasm"  # export "f" -> 0
printf '\012\005\001\003\000\231\013' >> "$work/reachable.wasm" # code: 00 99 0B

# Той самий float, але у другій, не експортованій функції.
printf '\000asm\001\000\000\000' > "$work/unreachable.wasm"
printf '\001\004\001\140\000\000' >> "$work/unreachable.wasm"
printf '\003\003\002\000\000' >> "$work/unreachable.wasm"
printf '\007\005\001\001f\000\000' >> "$work/unreachable.wasm"
printf '\012\010\002\002\000\013\003\000\231\013' >> "$work/unreachable.wasm"

out_reach="$("$work/float-check" --module "$work/reachable.wasm")"
grep -Fq 'досяжних float-тіл 1' <<< "$out_reach" || {
  echo "WASI_FLOAT_CHECK_TEST_FAIL: досяжне float-тіло не знайдено" >&2
  echo "$out_reach" >&2
  exit 1
}
if "$work/float-check" --module "$work/reachable.wasm" --strict >/dev/null 2>&1; then
  echo "WASI_FLOAT_CHECK_TEST_FAIL: --strict не впав на досяжному float" >&2
  exit 1
fi

out_unreach="$("$work/float-check" --module "$work/unreachable.wasm")"
grep -Fq 'досяжних float-тіл 0' <<< "$out_unreach" || {
  echo "WASI_FLOAT_CHECK_TEST_FAIL: недосяжне float-тіло пораховано як досяжне" >&2
  echo "$out_unreach" >&2
  exit 1
}
"$work/float-check" --module "$work/unreachable.wasm" --strict >/dev/null || {
  echo "WASI_FLOAT_CHECK_TEST_FAIL: --strict упав там, де float недосяжний" >&2
  exit 1
}

printf '%s\n' 'WASI_FLOAT_CHECK_TEST_PASS'
