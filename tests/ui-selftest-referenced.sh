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
# Сторож тримає одне правило: ім'я кожного ui/tests/*.lpr і
# ui/tools/*_selftest.lpr має буквально зустрічатись у якомусь запускачі -
# workflow, ui/Makefile, кореневий Makefile, scripts/*.sh або tests/*.sh.
#
# Жодних евристик. Перша версія вгадувала ще й цикл
# `for t in ...; ... ui/tests/${t}_selftest.lpr`, і незалежна перевірка показала
# діру: друга умова тієї евристики («десь є ${ і _selftest.lpr») виконується в
# цьому дереві завжди, тож будь-який самотест, чиє ім'я збіглося зі змінною
# якогось циклу (attempt, source, program, tool, unit, name...), проходив
# зеленим, не будучи ні зібраним, ні запущеним. Тому цикл у ui-core.yml більше
# не є підставою: чотири тести іконок названі явно в ui/Makefile.
#
# Що він ловить: самотест, якого ніхто не кличе; новий самотест, доданий без
# запускача; ім'я, що є хвостом імені іншого файла (`source_selftest` проти
# `vy_actions_source_selftest`) - збіг вимагає межі зліва.
#
# Чого він не доводить: що запуск справді відбувся й завершився успіхом - це
# доводять самі кроки в CI; і що згадка є саме запуском, а не коментарем -
# тобто сторож піднімає ціну забуття, а не робить його неможливим.
#
# --selftest доводить, що сторож відмовляє, а не світиться зеленим: будує
# тимчасові дерева з сімох випадків і вимагає відповіді на кожен.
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
        # Межа зліва обов'язкова: інакше `source_selftest` проходить тому, що
        # в дереві є `vy_actions_source_selftest` - ім'я одного файла є хвостом
        # імені іншого, а запускають зовсім не його.
        if grep -E "(^|[^A-Za-z0-9_])${stem}\.lpr" "$RUNNERS" >/dev/null 2>&1; then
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

    # 3. Сам цикл `${t}_selftest.lpr` більше не є підставою: імені файла в тексті
    # немає, а вгадувати цикл - це та сама діра, яку знайшла незалежна перевірка.
    tree="$base/loop"
    new_tree "$tree"
    printf '%s\n' 'program looped_selftest; begin end.' > "$tree/ui/tests/looped_selftest.lpr"
    printf '%s\n' 'for t in looped; do' '  fpc -o$t ui/tests/${t}_selftest.lpr' '  ./$t' 'done' > "$tree/$WORKFLOWS/ci.yml"
    expect 1 "самотест, якого кличе лише цикл, відхилено" "$tree"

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

    # 7. Те саме ім'я, назване у workflow явно: це вже запускач.
    tree="$base/in-workflow"
    new_tree "$tree"
    printf '%s\n' 'program explicit_selftest; begin end.' > "$tree/ui/tests/explicit_selftest.lpr"
    printf '%s\n' '      - run: fpc -oexplicit ui/tests/explicit_selftest.lpr && ./explicit' > "$tree/$WORKFLOWS/ci.yml"
    expect 0 "самотест, названий у workflow, пропущено" "$tree"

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
