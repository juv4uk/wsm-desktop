#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 Vyshnia authors
#
# Спільний прохід по workflow для сторожів виконання самотестів.
#
# Віддає текст лише тих рядків, які справді щось виконують:
#   - тіло `run:` (і inline, і блок `run: |`);
#   - не з кроку під `if: false` або `continue-on-error: true`;
#   - не з цілого job під `if: false`;
#   - не з команди, замаскованої `|| true` чи `|| :`.
#
# Коментарі, `name:`, `paths:`, `uses:`, `with:` і `env:` не потрапляють сюди
# ніколи: згадка імені в коментарі чи в тригері — не доказ, що щось виконалося.
#
# Чому не порядково, а блоками. Ключі кроку в YAML можна писати в будь-якому
# порядку, тому `run:` перед `if: false` — це той самий вимкнений крок. Перша
# версія цієї бібліотеки вирішувала по рядку й маскувала лише те, що бачила
# раніше; крок із `run:` вище за `if: false` вважався виконаним. Друга діра
# була в тому, що будь-який рядок, який починається з `- `, скидав маску —
# досить було списку в `env:`-блоці всередині вимкненого кроку. Тепер крок
# збирається в буфер, маска вирішується по всьому блоку, і лише потім
# виводяться його команди. Те саме — на рівні job.
#
# Межа доказу: розбір лексичний і структурний (відступи), не YAML-парсер.
# Вкладені `run:` у `with:`-блоках і динамічні імена (`make ${{ ... }}`) він не
# розуміє; тому сторожі, що ним користуються, лишаються лексичними.
#
# Використання:
#   . "$(dirname "$0")/lib/workflow-run-lines.sh"
#   wsm_run_lines "$ROOT"

# Чи тіло рядка відкриває літеральний блок YAML (`|`, `>`, `|-`, `>+` тощо).
_wsm_opens_literal() {
  case $1 in
    *'|'|*'>'|*'|-'|*'>-'|*'|+'|*'>+') return 0 ;;
  esac
  return 1
}

# Чи тіло рядка вимикає крок або job.
_wsm_masks() {
  case $1 in
    'if:'*false*) return 0 ;;
    'continue-on-error:'*true*) return 0 ;;
  esac
  return 1
}

# Чи команду замасковано так, що її провал не видно.
_wsm_masked_command() {
  case $1 in
    *'|| true'*|*'|| :'*) return 0 ;;
  esac
  return 1
}

# Команди одного кроку (файл-буфер) — у stdout, якщо крок не вимкнено.
_wsm_emit_step() {
  _s_step_file=$1
  _s_skip_literal=0
  _s_literal_indent=0
  _s_step_indent=-1
  _s_masked=0
  _s_run_indent=-1
  _s_in_run=0

  # Прохід 1: маска кроку. Літеральні блоки всередині кроку не рахуються.
  while IFS= read -r _s_l || [ -n "$_s_l" ]; do
    _s_i=${_s_l%%[! ]*}
    _s_b=${_s_l#"$_s_i"}
    _s_d=${#_s_i}
    if [ "$_s_step_indent" -lt 0 ]; then
      case $_s_b in
        '- '*) _s_step_indent=$_s_d; _s_b=${_s_b#- } ;;
        '-') _s_step_indent=$_s_d; continue ;;
        *) continue ;;
      esac
    fi
    if [ "$_s_skip_literal" -eq 1 ]; then
      if [ "$_s_d" -gt "$_s_literal_indent" ]; then
        continue
      fi
      _s_skip_literal=0
    fi
    case $_s_b in
      '#'*) continue ;;
    esac
    if _wsm_opens_literal "$_s_b"; then
      _s_skip_literal=1
      _s_literal_indent=$_s_d
      continue
    fi
    if _wsm_masks "$_s_b"; then
      _s_masked=1
      break
    fi
  done <"$_s_step_file"

  [ "$_s_masked" -eq 0 ] || return 0

  # Прохід 2: команди кроку.
  _s_skip_literal=0
  _s_literal_indent=0
  while IFS= read -r _s_l || [ -n "$_s_l" ]; do
    _s_i=${_s_l%%[! ]*}
    _s_b=${_s_l#"$_s_i"}
    _s_d=${#_s_i}
    # Перший рядок кроку — це `- run: ...` або `- name: ...`; дефіс списку не
    # частина ключа.
    case $_s_b in
      '- '*) _s_b=${_s_b#- } ;;
      '-') continue ;;
    esac
    if [ "$_s_in_run" -eq 1 ]; then
      # Порожній рядок усередині блоку не закінчує його: у YAML він не має
      # відступу, і без цього правила команда після порожнього рядка губилась.
      # (Цю ваду в старому розборі виправили окремо; блочний розбір потребує
      # того самого правила.)
      if [ -z "$_s_b" ]; then
        continue
      fi
      if [ "$_s_d" -gt "$_s_run_indent" ]; then
        _wsm_masked_command "$_s_b" && continue
        printf '%s\n' "$_s_b"
        continue
      fi
      _s_in_run=0
    fi
    if [ "$_s_skip_literal" -eq 1 ]; then
      if [ "$_s_d" -gt "$_s_literal_indent" ]; then
        continue
      fi
      _s_skip_literal=0
    fi
    case $_s_b in
      '#'*) continue ;;
    esac
    case $_s_b in
      'run:'*) ;;
      *)
        if _wsm_opens_literal "$_s_b"; then
          _s_skip_literal=1
          _s_literal_indent=$_s_d
        fi
        continue
        ;;
    esac
    _s_b=${_s_b#run:}
    # `run: |` або `run: >` відкривають блок; сам маркер не є командою.
    if _wsm_opens_literal "$_s_b"; then
      _s_in_run=1
      _s_run_indent=$_s_d
      continue
    fi
    # Прибираємо провідні пробіли inline-команди.
    _s_b=${_s_b#"${_s_b%%[! ]*}"}
    [ -n "$_s_b" ] || continue
    _wsm_masked_command "$_s_b" && continue
    printf '%s\n' "$_s_b"
  done <"$_s_step_file"
}

# Команди одного job (файл-буфер) — у stdout, якщо job не вимкнено.
_wsm_emit_job() {
  _j_job_file=$1
  _j_skip_literal=0
  _j_literal_indent=0

  # Прохід 1: маска job — ключ на рівні 4 під `jobs:` (не крок і не тригер).
  while IFS= read -r _j_l || [ -n "$_j_l" ]; do
    _j_i=${_j_l%%[! ]*}
    _j_b=${_j_l#"$_j_i"}
    _j_d=${#_j_i}
    if [ "$_j_skip_literal" -eq 1 ]; then
      if [ "$_j_d" -gt "$_j_literal_indent" ]; then
        continue
      fi
      _j_skip_literal=0
    fi
    case $_j_b in
      '#'*) continue ;;
    esac
    if _wsm_opens_literal "$_j_b"; then
      _j_skip_literal=1
      _j_literal_indent=$_j_d
      continue
    fi
    if [ "$_j_d" -eq 4 ] && _wsm_masks "$_j_b"; then
      return 0
    fi
  done <"$_j_job_file"

  # Прохід 2: кроки. Крок починається рядком `- ` (або `-`) у переліку
  # `steps:` і тягнеться, доки наступний рядок глибший за нього. Дефіс у
  # літеральному блоці (список у `env:` чи `with:`) кроком не є: інакше він
  # обривав би справжній крок і його `run:` губився.
  _j_step_buf=$(mktemp) || return 1
  _j_step_indent=-1
  _j_steps_indent=-1
  _j_skip_literal=0
  _j_literal_indent=0
  while IFS= read -r _j_l || [ -n "$_j_l" ]; do
    _j_i=${_j_l%%[! ]*}
    _j_b=${_j_l#"$_j_i"}
    _j_d=${#_j_i}
    if [ "$_j_skip_literal" -eq 1 ]; then
      if [ "$_j_d" -gt "$_j_literal_indent" ]; then
        printf '%s\n' "$_j_l" >>"$_j_step_buf"
        continue
      fi
      _j_skip_literal=0
    fi
    case $_j_b in
      'steps:')
        _j_steps_indent=$_j_d
        continue
        ;;
    esac
    _j_opens_step=0
    case $_j_b in
      '- '*) [ "$_j_steps_indent" -ge 0 ] && _j_opens_step=1 ;;
      '-') [ "$_j_steps_indent" -ge 0 ] && _j_opens_step=1 ;;
    esac
    if [ "$_j_opens_step" -eq 1 ] && [ "$_j_step_indent" -ge 0 ] &&
       [ "$_j_d" -ne "$_j_step_indent" ]; then
      _j_opens_step=0
    fi
    if [ "$_j_opens_step" -eq 1 ]; then
      if [ "$_j_step_indent" -ge 0 ]; then
        _wsm_emit_step "$_j_step_buf"
        : >"$_j_step_buf"
      fi
      _j_step_indent=$_j_d
      printf '%s\n' "$_j_l" >>"$_j_step_buf"
      continue
    fi
    [ "$_j_step_indent" -ge 0 ] || continue
    if [ -n "$_j_b" ] && [ "$_j_d" -le "$_j_step_indent" ]; then
      _wsm_emit_step "$_j_step_buf"
      : >"$_j_step_buf"
      _j_step_indent=-1
      continue
    fi
    if _wsm_opens_literal "$_j_b"; then
      _j_skip_literal=1
      _j_literal_indent=$_j_d
    fi
    printf '%s\n' "$_j_l" >>"$_j_step_buf"
  done <"$_j_job_file"
  if [ "$_j_step_indent" -ge 0 ]; then
    _wsm_emit_step "$_j_step_buf"
  fi
  rm -f "$_j_step_buf"
}

wsm_run_lines() {
  _r_root=$1
  _r_job_buf=$(mktemp) || return 1
  for _r_workflow in "$_r_root"/.github/workflows/*.yml "$_r_root"/.github/workflows/*.yaml; do
    [ -f "$_r_workflow" ] || continue
    _r_job_open=0
    : >"$_r_job_buf"
    while IFS= read -r _r_line || [ -n "$_r_line" ]; do
      _r_indent=${_r_line%%[! ]*}
      _r_body=${_r_line#"$_r_indent"}
      _r_depth=${#_r_indent}
      _r_is_job=0
      case $_r_body in
        ''|-*|'#'*) _r_is_job=0 ;;
        *:)
          [ "$_r_depth" -eq 2 ] && _r_is_job=1
          ;;
      esac
      if [ "$_r_is_job" -eq 1 ]; then
        if [ "$_r_job_open" -eq 1 ]; then
          _wsm_emit_job "$_r_job_buf"
          : >"$_r_job_buf"
        fi
        _r_job_open=1
        continue
      fi
      [ "$_r_job_open" -eq 1 ] || continue
      printf '%s\n' "$_r_line" >>"$_r_job_buf"
    done <"$_r_workflow"
    if [ "$_r_job_open" -eq 1 ]; then
      _wsm_emit_job "$_r_job_buf"
    fi
  done
  rm -f "$_r_job_buf"
}
