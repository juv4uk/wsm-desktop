#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# У дереві не місце скомпільованим артефактам: їх збирає Makefile і CI, а не git.
# Інакше бінарник потрапляє в коміт, росте в кожному клоні й тихо розходиться з
# джерелом: саме так у #2486 з'явилися шість файлів на ~1,9 МБ, а пізніше —
# `latunka-selftest-bin` і `text-profile-selftest-bin` на 853 КБ разом.
# Перевірка йде по `git ls-files`, тобто дивиться рівно те, що піде в коміт.
set -euo pipefail
LC_ALL=C; export LC_ALL
root=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
cd "$root"

bad=""
while IFS= read -r -d '' path; do
  case "$path" in
    # Розширення, які не бувають текстом за визначенням.
    *.o|*.ppu|*.a|*.so|*.so.*)
      bad="$bad $path"
      continue
      ;;
    # Скрипт лінкування й ресурси FPC: лишаються після кожного прогону `fpc`
    # у робочому каталозі й містять абсолютні шляхи машини, яка збирала.
    */link[0-9]*.res|*/ppas.sh)
      bad="$bad $path"
      continue
      ;;
  esac
  [ -f "$path" ] || continue
  # `file` є не на кожному раннері, тож читаємо магію самі.
  magic=$(head -c 4 -- "$path" | od -An -tx1 | tr -d ' \n')
  case "$magic" in
    7f454c46) bad="$bad $path" ;;   # ELF: виконуваний файл або об'єктник
    213c6172) bad="$bad $path" ;;   # !<ar — статичний архів
  esac
done < <(git ls-files -z)

if [ -n "$bad" ]; then
  echo "TRACKED_BINARY_FAIL: скомпільовані артефакти під контролем версій:$bad" >&2
  echo "Зніміть їх із контролю (git rm --cached) і додайте правило в .gitignore:" >&2
  echo "ці файли збирає Makefile і CI, у коміті вони не потрібні (#2486)." >&2
  exit 1
fi
echo "TRACKED_BINARY_PASS: у дереві немає скомпільованих артефактів"
