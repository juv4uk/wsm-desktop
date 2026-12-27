#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Самоперевірка ратчета FPC mode: свіжий, новий і застарілий випадки.
set -eu
LC_ALL=C
export LC_ALL

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

base="$tmp/base.txt"
cat > "$base" <<'LIST'
# коментар і порожні рядки не рахуються
ui/src/vy_one.pas
kernel/src/wsm.two.pas
LIST

inv="$tmp/inv.tsv"
printf '%s\t%s\t%s\t%s\t%s\n' \
  'ui/src/vy_one.pas' 'pas' 'unit' 'objfpc' 'ui/src' \
  'kernel/src/wsm.two.pas' 'pas' 'unit' 'objfpc' 'kernel/src' \
  'kernel/src/wsm.three.pas' 'pas' 'unit' 'fpc' 'kernel/src' > "$inv"

run() {
  FPC_MODE_RATCHET_BASE="$base" FPC_MODE_RATCHET_INVENTORY="$1" \
    sh "$root/scripts/check-fpc-mode-ratchet.sh"
}

failures=0
check() {
  name=$1 expected=$2
  shift 2
  if "$@" > "$tmp/out" 2> "$tmp/err"; then got=PASS; else got=FAIL; fi
  if [ "$got" = "$expected" ]; then
    echo "PASS $name"
  else
    echo "FAIL $name: wanted $expected, got $got"
    cat "$tmp/out" "$tmp/err"
    failures=$((failures + 1))
  fi
}

# 1. Той самий набір, що й у базі (файл у {$mode fpc} не рахується) — зелено.
check "fresh" PASS run "$inv"

# 2. Новий {$mode objfpc} — червоно, і в тексті є саме той шлях.
printf '%s\t%s\t%s\t%s\t%s\n' \
  'ui/src/vy_one.pas' 'pas' 'unit' 'objfpc' 'ui/src' \
  'kernel/src/wsm.two.pas' 'pas' 'unit' 'objfpc' 'kernel/src' \
  'ui/src/vy_new.pas' 'pas' 'unit' 'objfpc' 'ui/src' > "$tmp/new.tsv"
if run "$tmp/new.tsv" > "$tmp/out" 2> "$tmp/err"; then got=PASS; else got=FAIL; fi
if [ "$got" = FAIL ] && grep -q 'FPC_MODE_RATCHET_NEW: ui/src/vy_new.pas' "$tmp/err"; then
  echo "PASS new-objfpc"
else
  echo "FAIL new-objfpc"; cat "$tmp/out" "$tmp/err"; failures=$((failures + 1))
fi

# 3. Файл із бази вже не {$mode objfpc} — не блокер, але гейт називає його STALE.
printf '%s\t%s\t%s\t%s\t%s\n' \
  'ui/src/vy_one.pas' 'pas' 'unit' 'objfpc' 'ui/src' > "$tmp/stale.tsv"
if run "$tmp/stale.tsv" > "$tmp/out" 2> "$tmp/err"; then got=PASS; else got=FAIL; fi
if [ "$got" = PASS ] &&
   grep -q 'FPC_MODE_RATCHET_STALE: kernel/src/wsm.two.pas' "$tmp/err" &&
   grep -q 'FPC_MODE_RATCHET_PASS:' "$tmp/out" &&
   ! grep -q 'FPC_MODE_RATCHET_NEW:' "$tmp/err"; then
  echo "PASS stale-base-notice"
else
  echo "FAIL stale-base-notice"; cat "$tmp/out" "$tmp/err"; failures=$((failures + 1))
fi

# 4. Failure while generating the inventory must remain a failure, not a green
# empty scan hidden by a pipeline's final command.
fake_bin="$tmp/fake-bin"
mkdir -p "$fake_bin"
cat > "$fake_bin/git" <<'GIT'
#!/bin/sh
exit 42
GIT
chmod +x "$fake_bin/git"
if PATH="$fake_bin:$PATH" sh "$root/scripts/check-fpc-mode-ratchet.sh" > "$tmp/out" 2> "$tmp/err"; then
  echo "FAIL inventory-command-error: expected nonzero exit"
  failures=$((failures + 1))
else
  echo "PASS inventory-command-error"
fi

if [ "$failures" -ne 0 ]; then
  echo "FPC_MODE_RATCHET_SELFTEST=FAIL failures=$failures"
  exit 1
fi
echo "FPC_MODE_RATCHET_SELFTEST=PASS"
