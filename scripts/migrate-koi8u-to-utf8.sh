#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перекодовує джерела репозиторію з KOI8-U (RFC 2319, CP21866) у UTF-8.
#
# Навіщо окремий скрипт, а не разова команда: міграція має бути повторюваною і
# перевірюваною. Скрипт не вгадує кодування — він бере лише ті файли, які
# НЕ читаються як UTF-8 і читаються як KOI8-U, і друкує їхній перелік.
#
# Чого скрипт НЕ робить: не чіпає бінарні файли, не змінює директиви
# {$CODEPAGE 21866} (це окремий крок, бо вимагає рішення про рядки під час
# роботи), не комітить і не перевіряє, що проєкт збирається.
set -eu
LC_ALL=C; export LC_ALL

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

dry=0
[ "${1:-}" = "--dry-run" ] && dry=1

converted=0
skipped_binary=0
for file in $(git ls-files); do
  [ -f "$file" ] || continue
  # Бінарні пропускаємо: NUL у перших 8 КіБ.
  if head -c 8192 "$file" | od -An -c | grep -q '\\0'; then
    skipped_binary=$((skipped_binary + 1))
    continue
  fi
  # Уже UTF-8 (або чистий ASCII) — не чіпаємо.
  if iconv -f UTF-8 -t UTF-8 "$file" >/dev/null 2>&1; then
    continue
  fi
  if ! iconv -f KOI8-U -t UTF-8 "$file" >/dev/null 2>&1; then
    echo "SKIP (не KOI8-U і не UTF-8): $file" >&2
    continue
  fi
  if [ "$dry" -eq 1 ]; then
    echo "WOULD CONVERT: $file"
  else
    iconv -f KOI8-U -t UTF-8 "$file" > "$file.utf8"
    # Режим мусить пережити перекодування: mv з теки створює файл із 0644 і
    # з'їдає +x, а на цьому вже падав CI (exit 126 на install-fpc-package.sh).
    chmod --reference="$file" "$file.utf8"
    mv "$file.utf8" "$file"
  fi
  converted=$((converted + 1))
done

echo "MIGRATE-KOI8U-UTF8: converted=$converted binary_skipped=$skipped_binary dry_run=$dry"
