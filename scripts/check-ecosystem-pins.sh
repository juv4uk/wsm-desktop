#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Перевірка пінів екосистеми з docs/ECOSYSTEM-PINS.md.
#
#   scripts/check-ecosystem-pins.sh           перевірити, що кожен пін існує
#   scripts/check-ecosystem-pins.sh --update  надрукувати чинні голови
#
# Скрипт нічого не оновлює сам: пін міняється рішенням, а не автоматикою.

set -eu

DOC="docs/ECOSYSTEM-PINS.md"
mode="${1:-check}"

if [ ! -f "$DOC" ]; then
    echo "FAIL: немає $DOC" >&2
    exit 1
fi

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

# пари «репозиторій коміт» з таблиці пінів
awk -F'|' '
    {
        repo = $2; sha = $4
        gsub(/[` \t]/, "", repo)
        gsub(/[` \t]/, "", sha)
        if (repo ~ /^juv4uk\// && length(sha) == 40) print repo, sha
    }
' "$DOC" > "$tmp"

if [ ! -s "$tmp" ]; then
    echo "FAIL: у $DOC не знайдено жодного піна" >&2
    exit 1
fi

bad=0
total=0

while read -r repo sha; do
    [ -n "$repo" ] || continue
    total=$((total + 1))
    heads=$(git ls-remote "https://github.com/$repo.git" 2>/dev/null || true)
    if [ -z "$heads" ]; then
        echo "FAIL  $repo — не вдалося прочитати віддалений репозиторій"
        bad=$((bad + 1))
        continue
    fi
    if [ "$mode" = "--update" ]; then
        head=$(printf '%s\n' "$heads" | awk '$2 == "HEAD" {print $1}')
        if [ "$head" = "$sha" ]; then
            echo "OK    $repo  пін актуальний: $sha"
        else
            echo "STALE $repo  пін $sha, чинний HEAD $head"
        fi
    else
        if printf '%s\n' "$heads" | grep -q "^$sha"; then
            echo "OK    $repo@$sha — коміт існує"
        else
            echo "FAIL  $repo@$sha — коміт не знайдено у віддаленому репозиторії"
            bad=$((bad + 1))
        fi
    fi
done < "$tmp"

if [ "$bad" -gt 0 ]; then
    echo "FAIL: $bad з $total пінів не перевірено" >&2
    exit 1
fi

echo "OK: перевірено пінів — $total"
