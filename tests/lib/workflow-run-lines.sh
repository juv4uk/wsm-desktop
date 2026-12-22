#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 Vyshnia authors
#
# Спільний прохід по workflow для сторожів виконання самотестів.
#
# Віддає текст лише тих рядків, які справді щось виконують:
#   - тіло `run:` (і inline, і блок `run: |`);
#   - не з блоку `path:` — це перелік файлів артефакту, не запуск;
#   - не з кроку під `if: false` або `continue-on-error: true`;
#   - не з команди, замаскованої `|| true` чи `|| :`.
#
# Коментарі, `name:`, `paths:`, `uses:` і `with:` не потрапляють сюди ніколи:
# згадка імені в коментарі чи в тригері — не доказ, що щось виконалося.
#
# Використання:
#   . "$(dirname "$0")/lib/workflow-run-lines.sh"
#   wsm_run_lines "$ROOT"

wsm_run_lines() {
  _root=$1
  for _workflow in "$_root"/.github/workflows/*.yml "$_root"/.github/workflows/*.yaml; do
    [ -f "$_workflow" ] || continue
    _in_path=0
    _path_indent=0
    _in_run=0
    _run_indent=0
    _masked=0
    while IFS= read -r _line || [ -n "$_line" ]; do
      _indent=${_line%%[! ]*}
      _body=${_line#"$_indent"}
      _depth=${#_indent}

      case $_body in
        '#'*) continue ;;
      esac

      # Блок `path:` — перелік файлів, а не команда.
      if [ "$_in_path" -eq 1 ]; then
        if [ "$_depth" -gt "$_path_indent" ]; then
          continue
        fi
        _in_path=0
      fi

      # Тіло блоку `run: |` — доки відступ глибший за сам ключ.
      if [ "$_in_run" -eq 1 ]; then
        if [ "$_depth" -gt "$_run_indent" ]; then
          case $_body in
            *'|| true'*|*'|| :'*) continue ;;
          esac
          [ "$_masked" -eq 0 ] || continue
          printf '%s\n' "$_body"
          continue
        fi
        _in_run=0
      fi

      case $_body in
        path:*)
          _in_path=1
          _path_indent=$_depth
          continue
          ;;
        '- '*) _masked=0; _body=${_body#- } ;;
        '-') _masked=0; continue ;;
      esac

      case $_body in
        'if:'*false*) _masked=1; continue ;;
        'continue-on-error:'*true*) _masked=1; continue ;;
      esac

      case $_body in
        'run:'*) _body=${_body#run:} ;;
        *) continue ;;
      esac

      case $_body in
        *'|| true'*|*'|| :'*) continue ;;
      esac
      [ "$_masked" -eq 0 ] || continue

      # `run: |` або `run: >` відкривають блок; сам маркер не є командою.
      case $_body in
        *'|'|*'>')
          _in_run=1
          _run_indent=$_depth
          continue
          ;;
      esac

      printf '%s\n' "$_body"
    done <"$_workflow"
  done
}
