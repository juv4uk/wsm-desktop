#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Фільтр журналу: розпізнає KOI8-U і UTF-8 в одному потоці й віддає UTF-8.
#
# Навіщо: джерела Вишні тепер у KOI8-U (вказівка власника), а журнал GitHub
# Actions рендерить лише UTF-8 — без цього українські рядки в логах стають
# «какозябрами». Фільтр не змінює файли й не перекодовує систему: він працює
# лише на межі «наш вивід → журнал».
#
# Розпізнавання по рядку: якщо рядок є коректним UTF-8 — лишаємо як є
# (повідомлення Python, git, FPC — ASCII/UTF-8); інакше вважаємо його KOI8-U
# і перекодовуємо в UTF-8. Обидві перевірки без втрат: iconv або проходить,
# або відмовляє.
set -eu

while IFS= read -r line || [ -n "$line" ]; do
  if printf '%s' "$line" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1; then
    printf '%s\n' "$line"
  else
    printf '%s\n' "$(printf '%s' "$line" | iconv -f KOI8-U -t UTF-8 2>/dev/null || printf '%s' "$line")"
  fi
done
