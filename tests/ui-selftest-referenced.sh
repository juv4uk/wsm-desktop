#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 WSM Desktop authors
#
# Самотест доводить щось лише тоді, коли його хтось кличе.
#
# У дереві лежали два самотести, на які не посилався жоден запускач:
#   ui/tests/vy_actions_source_selftest.lpr        (55 перевірок походження дій)
#   ui/tests/vy_text_encoding_render_selftest.lpr  (537 перевірок KOI8-U рендерингу)
# Компілятор їх не бачив, жоден workflow їх не кликав, і «зелений CI» про них не
# казав нічого. Це той самий клас, що kernel/tests/wsm_heap_selftest.lpr у
# #3119, лише в ui/.
#
# Сторож тримає одне правило: на кожен ui/tests/*.lpr і ui/tools/*_selftest.lpr
# має посилатись якийсь запускач - workflow, ui/Makefile, кореневий Makefile,
# scripts/*.sh або tests/*.sh.
#
# Що він ловить: самотест, якого ніхто не кличе; новий самотест, доданий без
# кроку; файл, згаданий лише в коментарі іншого самотесту (це все одно посилання,
# і його досить, щоб хтось помітив файл при рев'ю).
#
# Чого він не доводить: що запуск справді відбувся й завершився успіхом. Це
# доводять самі кроки в CI. Сторож - дешева перешкода забуттю, не заміна
# виконанню.
#
# --selftest доводить, що сторож відмовляє, а не світиться зеленим: будує
# тимчасові дерева з шістьох випадків і вимагає відповіді на кожен.
set -eu

SELF=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/$(basename -- "$0")
SELF_NAME=$(basename -- "$0")
ROOT=${WSM_SELFTEST_ROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)}
WORKFLOWS=.github/workflows

fail() {
    printf '%s\n' "UI-SELFTEST-REFERENCED-FAIL: $1" >&2
    exit 1
}

# Список файлів-самотестів: ui/tests/*.lpr і ui/tools/*_selftest.lpr.
collect_tests() {
    for file in "$ROOT"/ui/tests/*.lpr; do
        [ -f "$file" ] || continue
        printf '%s\n' "$file"
    done
    for file in "$ROOT"/ui/tools/*_selftest.lpr; do
        [ -f "$file" ] || continue
        printf '%s\n' "$file"
    done
}

# Один текст із усіх запускачів. Сам сторож не рахується: у ньому живуть імена
# випадків --selftest, і без цього виключення він «посилався» б на все підряд.
collect_runners() {
    for file in "$ROOT/$WORKFLOWS"/*.yml "$ROOT/$WORKFLOWS"/*.yaml \
                "$ROOT/ui/Makefile" "$ROOT/Makefile" \
                "$ROOT"/scripts/*.sh "$ROOT"/tests/*.sh; do
        [ -f "$file" ] || continue
        [ "$(basename -- "$file")" = "$SELF_NAME" ] && continue
        cat "$file"
        printf '\n'
    done
}

# Чи є цикл на кшталт
#   for t in vy_sysicons vy_devicons; do ... ui/tests/${t}_selftest.lpr; done
# Тоді ім'я файла в тексті не зустрічається, а запуск усе одно є.
loop_reference() {
    short=$1
    grep -E 'for[[:space:]]+[A-Za-z0-9_]+[[:space:]]+in[[:space:]]' "$RUNNERS" |
        grep -E "(^|[[:space:];])${short}([[:space:];]|$)" >/dev/null 2>&1 || return 1
    grep -F '_selftest.lpr' "$RUNNERS" | grep -F '${' >/dev/null 2>&1
}

check_tree() {
    tests_list=$1
    RUNNERS=$(mktemp)
    trap 'rm -f "$RUNNERS"' EXIT HUP INT TERM
    collect_runners > "$RUNNERS"
    count=0
    missing=0
    while IFS= read -r file; do
        [ -n "$file" ] || continue
        count=$((count + 1))
        stem=$(basename -- "$file" .lpr)
        short=${stem%_selftest}
        if grep -F "$stem" "$RUNNERS" >/dev/null 2>&1; then
            continue
        fi
        if loop_reference "$short"; then
            continue
        fi
        printf '%s\n' "UI-SELFTEST-REFERENCED-MISSING: ${file#"$ROOT"/}" >&2
        missing=$((missing + 1))
    done < "$tests_list"
    if [ "$missing" -ne 0 ]; then
        printf '%s\n' "UI-SELFTEST-REFERENCED-FAIL: $missing з $count самотестів не кличе жоден запускач" >&2
        return 1
    fi
    printf '%s\n' "UI-SELFTEST-REFERENCED-PASS: усі $count самотестів ui мають запускач"
}

selftest() {
    base=$(mktemp -d)
    trap 'rm -rf "$base"' EXIT HUP INT TERM
    cases=0
    failures=0

    expect() {
        want=$1
        label=$2
        tree=$3
        cases=$((cases + 1))
        set +e
        WSM_SELFTEST_ROOT="$tree" sh "$SELF" >"$base/out" 2>&1
        got=$?
        set -e
        if [ "$want" -eq 0 ] && [ "$got" -eq 0 ]; then
            printf '%s\n' "PASS case: $label"
        elif [ "$want" -ne 0 ] && [ "$got" -ne 0 ]; then
            printf '%s\n' "PASS case: $label"
        else
            printf '%s\n' "FAIL case: $label (очікували $want, отримали $got)"
            sed -n '1,3p' "$base/out" >&2
            failures=$((failures + 1))
        fi
    }

    new_tree() {
        dir=$1
        mkdir -p "$dir/ui/tests" "$dir/ui/tools" "$dir/$WORKFLOWS" "$dir/scripts"
        printf '%s\n' '# порожній workflow' > "$dir/$WORKFLOWS/ci.yml"
        printf '%s\n' '# порожній Makefile' > "$dir/ui/Makefile"
    }

    # 1. Самотест, на який ніхто не посилається: сторож мусить відмовити.
    tree="$base/orphan"
    new_tree "$tree"
    printf '%s\n' 'program nobody_calls_selftest; begin end.' > "$tree/ui/tests/nobody_calls_selftest.lpr"
    expect 1 "самотест без запускача відхилено" "$tree"

    # 2. Той самий файл, згаданий у Makefile: сторож мусить пропустити.
    tree="$base/referenced"
    new_tree "$tree"
    printf '%s\n' 'program called_selftest; begin end.' > "$tree/ui/tests/called_selftest.lpr"
    printf '%s\n' 'selftest: build/called' '	$(FPC) -obuild/called tests/called_selftest.lpr' > "$tree/ui/Makefile"
    expect 0 "самотест із Makefile пропущено" "$tree"

    # 3. Запуск через цикл `${t}_selftest.lpr`: імені файла в тексті немає.
    tree="$base/loop"
    new_tree "$tree"
    printf '%s\n' 'program looped_selftest; begin end.' > "$tree/ui/tests/looped_selftest.lpr"
    printf '%s\n' 'for t in looped; do' '  fpc -o$t ui/tests/${t}_selftest.lpr' '  ./$t' 'done' > "$tree/$WORKFLOWS/ci.yml"
    expect 0 "самотест у циклі пропущено" "$tree"

    # 4. ui/tools/*_selftest.lpr теж під правилом.
    tree="$base/tools"
    new_tree "$tree"
    printf '%s\n' 'program tool_selftest; begin end.' > "$tree/ui/tools/tool_selftest.lpr"
    expect 1 "самотест ui/tools без запускача відхилено" "$tree"

    # 5. Не-самотест у ui/tools не рахується: інструменти мають право не мати запускача.
    tree="$base/plain"
    new_tree "$tree"
    printf '%s\n' 'program generator; begin end.' > "$tree/ui/tools/generator.lpr"
    expect 0 "інструмент без запускача не заважає" "$tree"

    # 6. Порожнє дерево: нема на що скаржитись.
    tree="$base/empty"
    new_tree "$tree"
    expect 0 "порожнє дерево проходить" "$tree"

    printf '\n'
    printf '%s\n' "Випадків: $cases, провалів: $failures"
    [ "$failures" -eq 0 ] || exit 1
    printf '%s\n' "UI-SELFTEST-REFERENCED-SELFTEST-PASS"
}

case "${1:-}" in
    --selftest)
        selftest
        ;;
    '')
        list=$(mktemp)
        trap 'rm -f "$list"' EXIT HUP INT TERM
        collect_tests > "$list"
        check_tree "$list"
        ;;
    *)
        fail "невідомий аргумент: $1"
        ;;
esac
