# Архів: попередня лінія GNU Guix

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Статус станом на 2026-12-16: не є активною build-інструкцією.**
> Поточний напрям VOLNOSTI/«Вишні» — Free Pascal Compiler 3.3.1 і пакетний
> менеджер Bazar. GNU Guix більше не є build backend, package manager або
> залежністю активного CI.

## Поточний контракт

- Активні системні програми, ядро та UI збираються FPC.
- Пакування, NAR, залежності та довіра пакетів належать Bazar.
- Старий Scheme package `(wsm packages wsm)` / `wsm-tools` видалено разом із
  `wsm/packages/wsm.scm` та Python runtime у PR #1615.
- `wsm/packages/fpc-tools.scm` містить лише історичні/допоміжні Guix recipes
  для нативних FPC-інструментів; це не активний runtime менеджер пакетів.
- `systems/compatibility.scm` збережений як окремий opt-in system recipe.
  Він не є live ISO, installer або частиною FPC/Bazar CI.

## Межа архівних матеріалів

Ця сторінка лишається для розуміння попередніх експериментів із Guix channels,
профілями, lock-файлами та оцінками. Команди, результати збірок і package
імена, наведені в старій редакції цього документа, є історичними: частина
джерельних модулів і пакетів видалена й ці команди не відтворюють поточну
систему.

Не повертати `wsm-tools`, Python installer runtime або Guix jobs у звичайні
збірки. Будь-яке майбутнє використання Guix має бути окремим, явно погодженим
дослідженням і не змінювати канонічний FPC/Bazar шлях.

## Історичні джерела

- [FPC kernel / ADR 0032](decisions/0032-fpc-kernel.md)
- [Архітектура поточної системи](ARCHITECTURE.md)
- [Перехід на нативний FPC preview](INSTALLER.md)
- [PR #1615 — вилучення старого live/Python стека](https://github.com/juv4uk/wsm-desktop/pull/1615)
- Попередні revisions цієї сторінки та `wsm/packages/wsm.scm` зберігаються в Git history.
