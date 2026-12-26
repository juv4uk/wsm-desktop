#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Перевірка пінів екосистеми з docs/ECOSYSTEM-PINS.md.
#
#   scripts/check-ecosystem-pins.sh           перевірити, що кожен пін існує
#   scripts/check-ecosystem-pins.sh --update  надрукувати чинні голови
#   scripts/check-ecosystem-pins.sh --offline без мережі: машинна форма ↔ документ
#
# Скрипт нічого не оновлює сам: пін міняється рішенням, а не автоматикою.
#
# --offline не ходить у мережу: він звіряє tools/pascal/fpc-trunk.lock і
# refs/ecosystem.properties з docs/ECOSYSTEM-PINS.md. Саме цей режим стоїть у CI,
# бо він ловить розбіжність між двома джерелами правди (issue #3014), а не
# доступність віддаленого репозиторію.

set -eu

DOC="docs/ECOSYSTEM-PINS.md"
LOCK="tools/pascal/fpc-trunk.lock"
PROPS="refs/ecosystem.properties"
mode="${1:-check}"

case "$mode" in
    check|--update|--offline) ;;
    *)
        echo "FAIL: невідомий режим: $mode" >&2
        exit 2
        ;;
esac

if [ ! -f "$DOC" ]; then
    echo "FAIL: немає $DOC" >&2
    exit 1
fi

is_sha40() {
    printf '%s' "$1" | grep -Eq '^[0-9a-f]{40}$'
}

# Значення ключа з KEY=value файла; порожній рядок, якщо ключа немає.
prop() {
    file=$1
    key=$2
    [ -f "$file" ] || return 0
    sed -n "s/^${key}=//p" "$file" | head -1 | tr -d ' \t\r'
}

bad=0
total=0
skipped=0

# ---------------------------------------------------------------- офлайн-режим
if [ "$mode" = "--offline" ]; then
    # 1. Пін джерела FPC у цьому репозиторії мусить бути повним і точним.
    if [ ! -f "$LOCK" ]; then
        echo "FAIL: немає $LOCK" >&2
        bad=$((bad + 1))
    else
        lock_commit=$(prop "$LOCK" commit)
        lock_version=$(prop "$LOCK" version)
        if ! is_sha40 "$lock_commit"; then
            echo "FAIL $LOCK: commit не 40-hex: '$lock_commit'" >&2
            bad=$((bad + 1))
        fi
        if [ -z "$lock_version" ]; then
            echo "FAIL $LOCK: немає version=" >&2
            bad=$((bad + 1))
        fi
        # 2. Машинна форма мусить повторювати lock, а не жити своїм життям.
        props_commit=$(prop "$PROPS" FPC_SOURCE_COMMIT)
        props_lock=$(prop "$PROPS" FPC_SOURCE_LOCK)
        if [ -z "$props_commit" ]; then
            echo "FAIL $PROPS: немає FPC_SOURCE_COMMIT" >&2
            bad=$((bad + 1))
        elif [ "$props_commit" != "$lock_commit" ]; then
            echo "FAIL $PROPS: FPC_SOURCE_COMMIT=$props_commit, а $LOCK каже $lock_commit" >&2
            bad=$((bad + 1))
        fi
        if [ -n "$props_lock" ] && [ "$props_lock" != "$LOCK" ]; then
            echo "FAIL $PROPS: FPC_SOURCE_LOCK=$props_lock, а перевіряємо $LOCK" >&2
            bad=$((bad + 1))
        fi
        # 3. Обидва FPC-піни мусять бути записані в документі: розбіжність
        #    двох ревізій не можна тримати незаписаною.
        for pair in "FPC_SOURCE_COMMIT:$lock_commit" \
                    "FPC_TOOLCHAIN_SHA:$(prop "$PROPS" FPC_TOOLCHAIN_SHA)"; do
            key=${pair%%:*}
            sha=${pair#*:}
            total=$((total + 1))
            if ! is_sha40 "$sha"; then
                echo "FAIL $PROPS: $key не 40-hex: '$sha'" >&2
                bad=$((bad + 1))
                continue
            fi
            if grep -Fq "$sha" "$DOC"; then
                echo "OK    $key@$sha — записано в $DOC"
            else
                echo "FAIL  $key@$sha — немає в $DOC" >&2
                bad=$((bad + 1))
            fi
        done
    fi
fi

# ------------------------------------------------- пари «репозиторій коміт»
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

if [ -f "$PROPS" ]; then
    awk -F= '
        /^[A-Z_]+_REPO=/  { repo=$2;
                            sub(/^https:\/\/github\.com\//, "", repo);
                            sub(/\.git$/, "", repo); next }
        /^[A-Z_]+_COMMIT=/ { sha=$2; gsub(/[ \t\r]/, "", sha);
                             if (repo != "" && length(sha) == 40) print repo, sha }
    ' "$PROPS" >> "$tmp"
fi
awk -F'|' '
    {
        repo = $2; sha = $4
        gsub(/[` \t]/, "", repo)
        gsub(/[` \t]/, "", sha)
        if (repo ~ /^juv4uk\// && length(sha) == 40) print repo, sha
    }
' "$DOC" >> "$tmp"

sort -u "$tmp" -o "$tmp"

if [ ! -s "$tmp" ] && [ "$mode" != "--offline" ]; then
    echo "FAIL: у $DOC не знайдено жодного піна" >&2
    exit 1
fi

while read -r repo sha; do
    [ -n "$repo" ] || continue
    # GitHub-форма: owner/repo. Усе інше (gitlab, повний URL) мережею тут не
    # перевіряється — інакше хибний FAIL на кожному не-GitHub піні.
    norm=${repo#https://github.com/}
    norm=${norm%.git}
    case "$norm" in
        *://*|*:*|*[!A-Za-z0-9._/-]*|/*)
            skipped=$((skipped + 1))
            echo "SKIP  $repo@$sha — не GitHub-пін; звіряється локально (--offline)"
            continue
            ;;
    esac
    case "$norm" in
        */*/*)
            skipped=$((skipped + 1))
            echo "SKIP  $repo@$sha — не owner/repo; звіряється локально (--offline)"
            continue
            ;;
    esac
    total=$((total + 1))
    if [ "$mode" = "--offline" ]; then
        if grep -Fq "$sha" "$DOC"; then
            echo "OK    $norm@$sha — записано в $DOC"
        else
            echo "FAIL  $norm@$sha — немає в $DOC" >&2
            bad=$((bad + 1))
        fi
        continue
    fi
    if [ "$mode" = "--update" ]; then
        heads=$(git ls-remote "https://github.com/$norm.git" 2>/dev/null || true)
        head=$(printf '%s\n' "$heads" | awk '$2 == "HEAD" {print $1}')
        if [ "$head" = "$sha" ]; then
            echo "OK    $norm  пін актуальний: $sha"
        else
            echo "STALE $norm  пін $sha, чинний HEAD $head"
        fi
    else
        # ls-remote показує лише гілки й теги, тому довільний коміт ним не
        # перевірити: пін на історичний коміт давав би хибний FAIL.
        if gh api "repos/$norm/commits/$sha" --jq .sha >/dev/null 2>&1; then
            echo "OK    $norm@$sha — коміт існує"
        else
            echo "FAIL  $norm@$sha — коміт не знайдено у віддаленому репозиторії"
            bad=$((bad + 1))
        fi
    fi
done < "$tmp"

if [ "$bad" -gt 0 ]; then
    echo "FAIL: $bad з $total пінів не перевірено (пропущено не-GitHub: $skipped)" >&2
    exit 1
fi

if [ "$mode" = "--offline" ]; then
    echo "OK: офлайн звірено пінів — $total (пропущено не-GitHub: $skipped)"
else
    echo "OK: перевірено пінів — $total (пропущено не-GitHub: $skipped)"
fi
