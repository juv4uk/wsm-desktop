#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Ланцюг постачання: кожна дія в дереві мусить стояти на незмінному коміті.
#
# Попередня версія перевіряла три імені (checkout, upload-artifact,
# download-artifact) і мовчала про всі інші: нова стороння дія з плаваючим
# теґом `@v1`/`@main` проходила зеленим, а її код виконувався б на раннері з
# нашим токеном. Тепер правило одне й воно fail-closed:
#
#   1. `uses: ./...` — локальна дія з цього ж дерева, вільно;
#   2. `docker://образ` — лише з дайджестом `@sha256:` (теґ образу плаває);
#   3. усе інше — `власник/репозиторій@<40 шістнадцяткових>`, і саме ця пара
#      мусить бути в списку нижче. Нова дія без свого SHA — червоний гейт, а не
#      тихий дозвіл: спершу закріпіть коміт, тоді додайте рядок сюди.
#
# Гейт не ходить у мережу й не звіряє, чи SHA справді належить релізу: він
# тримає незмінність посилання, а не довіру до дії. Довіра — окреме рішення.
LC_ALL=C; export LC_ALL
set -euo pipefail

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$root"

# Дозволені пари «дія@коміт». Другий checkout — стара закріплена голова, яку
# ще тримають частина воркфлоу; обидві нерухомі.
readonly allowed_refs='
actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1
actions/checkout@fbc6f3992d24b796d5a048ff273f7fcc4a7b6c09
actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9
actions/download-artifact@9000827ccba6bdab643e8b6fd33ac0654aef8333
'

failures=0
fail() {
  printf 'GITHUB_ACTION_PINS_FAIL: %s\n' "$1" >&2
  failures=$((failures + 1))
}

shopt -s nullglob
files=(.github/workflows/*.yml .github/workflows/*.yaml .github/actions/*/action.yml)
shopt -u nullglob
if [ "${#files[@]}" -eq 0 ]; then
  fail 'no workflow or composite action files found'
fi

# `uses:` може стояти в кроці або першим ключем списку кроків (`- uses:`).
refs=$(
  grep -hoE '^[[:space:]]*(-[[:space:]]+)?uses:[[:space:]]*[^[:space:]#]+' "${files[@]}" \
    | sed -E 's/^[[:space:]]*(-[[:space:]]+)?uses:[[:space:]]*//' \
    | sed -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'\$//" \
    | sort -u
)

if [ -z "$refs" ]; then
  fail 'no uses: references found at all — the scan is broken, not the tree'
fi

total=0
pinned=0
local_actions=0
images=0

while IFS= read -r ref; do
  [ -n "$ref" ] || continue
  total=$((total + 1))
  case "$ref" in
    ./*)
      local_actions=$((local_actions + 1))
      ;;
    docker://*)
      images=$((images + 1))
      case "$ref" in
        *@sha256:*) ;;
        *) fail "container image without a digest: $ref" ;;
      esac
      ;;
    *@*)
      action=${ref%@*}
      sha=${ref##*@}
      if ! printf '%s' "$sha" | grep -qE '^[0-9a-f]{40}$'; then
        fail "not pinned to a full commit SHA (floating tag or branch): $ref"
        continue
      fi
      if printf '%s\n' "$allowed_refs" | grep -Fxq -- "$action@$sha"; then
        pinned=$((pinned + 1))
      else
        fail "action is not in the pinned allowlist: $action@$sha — pin the commit and add the line to tests/test-github-action-pins.sh"
      fi
      ;;
    *)
      fail "reference without a version at all: $ref"
      ;;
  esac
done <<EOF
$refs
EOF

# Окремо ловимо плаваючий теґ офіційних дій: повідомлення має бути зрозуміле
# навіть тоді, коли загальна перевірка вже поскаржилася.
if grep -rInE 'uses:[[:space:]]*["'"'"']?actions/(checkout|upload-artifact|download-artifact)@v[0-9]' "${files[@]}"; then
  fail 'floating official action tag found'
fi

if [ "$failures" -ne 0 ]; then
  printf 'GITHUB_ACTION_PINS_FAIL total=%s\n' "$failures" >&2
  exit 1
fi

printf 'GITHUB_ACTION_PINS_PASS refs=%s pinned=%s local=%s images=%s\n' \
  "$total" "$pinned" "$local_actions" "$images"
