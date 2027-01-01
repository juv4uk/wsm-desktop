#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Самотест ратчета покриття корпусу ядра: сам ратчет не має права тихо
# пропускати регресію. Фікстури - маленькі штучні звіти, без Кісточки й FPC.
LC_ALL=C.UTF-8; export LC_ALL
set -eu

here=$(dirname "$0")
ratchet="$here/kernel_coverage_ratchet.sh"
[ -f "$ratchet" ] || { echo "FAIL: немає $ratchet" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

base="$work/base.txt"
cat >"$base" <<'EOF'
# коментар
parse 2/3
codegen 2/3
codegen PASS wsm.alpha.pas
codegen PASS wsm.beta.pas
EOF

report="$work/report.txt"
write_report() { # $1 - рядок модуля alpha, $2 - рядок модуля beta, $3 - codegen N/M
  cat >"$report" <<EOF
== Покриття Кісточки: ../../kernel/src ==
  $1
  $2
  codegen NOT_YET wsm.gamma.pas    ceUnsupported, wsm.gamma.pas: рядок 1, байт 1 (модуль 0)

parse:   2/3 (відмов: 1)
codegen: $3 (не згенеровано: 1)
EOF
}

pass=0
fail=0
check() { # $1 - назва, $2 - очікуваний код, $3 - очікуваний підрядок у виводі
  name=$1
  want=$2
  needle=$3
  out="$work/out.txt"
  rc=0
  sh "$ratchet" "$base" "$report" >"$out" 2>&1 || rc=$?
  if [ "$rc" -ne "$want" ]; then
    echo "FAIL: $name: код $rc, чекали $want" >&2
    cat "$out" >&2
    fail=$((fail + 1))
    return
  fi
  if [ -n "$needle" ] && ! grep -Fq "$needle" "$out"; then
    echo "FAIL: $name: у виводі немає «$needle»" >&2
    cat "$out" >&2
    fail=$((fail + 1))
    return
  fi
  pass=$((pass + 1))
}

# 1. Усе як у базі - зелене.
write_report "codegen PASS    wsm.alpha.pas" "codegen PASS    wsm.beta.pas" "2/3"
check "без змін" 0 "РАТЧЕТ КОРПУСУ ЯДРА: OK"

# 2. Модуль втратив PASS - червоне, і видно причину зі звіту.
write_report "codegen NOT_YET wsm.alpha.pas    ceDuplicateName, wsm_alpha.pas: рядок 7, байт 9 (модуль 1)" \
  "codegen PASS    wsm.beta.pas" "1/3"
check "втрачений PASS" 1 "втратив codegen PASS"
check "причина зі звіту" 1 "ceDuplicateName"

# 3. Модуля немає у звіті взагалі - теж червоне.
write_report "codegen PASS    wsm.beta.pas" "codegen PASS    wsm.beta.pas" "2/3"
check "модуль зник зі звіту" 1 "модуля немає у звіті"

# 4. Числа впали, хоч модулі ті самі - червоне.
write_report "codegen PASS    wsm.alpha.pas" "codegen PASS    wsm.beta.pas" "1/3"
check "впало число codegen" 1 "codegen упав"

# 5. Новий PASS - зелене, з підказкою додати в базу.
write_report "codegen PASS    wsm.alpha.pas" "codegen PASS    wsm.beta.pas" "3/3"
cat >>"$report" <<'EOF'
EOF
sed -i 's|^parse:   2/3|parse:   3/3|' "$report"
sed -i 's|^  codegen PASS    wsm.beta.pas|  codegen PASS    wsm.beta.pas\n  codegen PASS    wsm.delta.pas|' "$report"
check "новий PASS" 0 "нове: codegen PASS wsm.delta.pas"

# 6. Битий вжиток - не мовчимо.
rc=0
sh "$ratchet" "$base" >/dev/null 2>&1 || rc=$?
if [ "$rc" -ne 1 ]; then
  echo "FAIL: без звіту код $rc, чекали 1" >&2
  fail=$((fail + 1))
else
  pass=$((pass + 1))
fi

echo "Перевірок: $((pass + fail)), провалів: $fail"
[ "$fail" -eq 0 ] || exit 1
echo "KERNEL_COVERAGE_RATCHET_SELFTEST_OK"
