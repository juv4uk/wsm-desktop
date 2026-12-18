# Псевдограф╕чний режим ╕нсталятора WSM

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХ╤В / LEGACY - стан 2026-12-17.** Цей документ опису╓ попередню Guix System/Linux-libre, Python та/або Calamares/CLI/TUI л╕н╕ю. Ц╕ backend-и, runtime й frontend-и не ╓ активним продуктом, build path, package manager або required CI. Увесь текст нижче, включно з╕ статусами, командами, тестами й вимогами, збережено для ╕стор╕╖ та provenance; в╕н не ╓ чинною специф╕кац╕╓ю й не повинен виконуватися чи в╕дновлюватися.
>
> **Актуальна межа:** user-facing ╕нсталятор - в╕кна FPC "Вишн╕"; нин╕ це read-only preview без повного production lifecycle та без destructive APPLY на ф╕зичн╕ диски. Див. [INSTALLER-UI.md](INSTALLER-UI.md) та наступн╕ кроки [#1651-#1655](https://github.com/juv4uk/wsm-desktop/issues/1651). Не плутати ц╕ ╕сторичн╕ вимоги з чинною реал╕зац╕╓ю.


- Арх╕вний статус: **Python/Free Vision TUI preview; user-facing frontend видалено**
- Код: `wsm_install/tui.py` (Python) ╕ `tools/pascal/wsm_tui_fv.pas` (Free Vision)
- Тести: `tests/test_tui.py`, `tests/test_tui_fv_source.py`
- Сп╕льний UX-контракт трьох режим╕в: INSTALLER.md

## М╕сце TUI серед трьох вар╕ант╕в

Основний ╕нсталяц╕йний Live-сеанс пропону╓ три режими: **консольний CLI**, **псевдограф╕чний TUI** та **граф╕чний Calamares**. Цей документ опису╓ лише другий режим.

TUI - це повноекранний текстовий ╕нтерфейс у терм╕нал╕ з рамками, п╕дсв╕ченим вибором та керуванням стр╕лками. В╕н не потребу╓ desktop, Qt, Calamares або GPU. Це не те саме, що звичайний консольний CLI: CLI використову╓ посл╕довн╕ текстов╕ prompt-и без повноекранного перемальовування.

## Поточна повед╕нка

TUI дозволя╓ вибрати диск ╕ firmware mode, перев╕рити точний шлях ц╕л╕ та отримати read-only план. Install callback в╕дсутн╕й. П╕сля preview ╕нтерфейс пов╕домля╓, що APPLY вимкнено, команди розбиття/форматування/монтування не виконувалися, а WSM не встановлено.

Клав╕ш╕: стр╕лки або j/k; на укра╖нськ╕й розкладц╕ - о/л; вих╕д - q/й. У пол╕ п╕дтвердження шляху ц╕ символи залишаються звичайними символами назви пристрою.

## Вимоги для завершеного TUI

- Запуска╓ться як окремий пункт Installer Selector, а не як неявна зам╕на CLI чи Calamares.
- Проходить реальний ╕нтерактивний smoke на ISO у BIOS та UEFI.
- Кирилиця, рамки, US/UA перемикання, backspace, Esc ╕ нав╕гац╕я працюють на tty.
- Використову╓ сп╕льн╕ hardware report, typed plan ╕ ╓диний Guix backend.
- Показу╓ т╕ сам╕ перев╕рки ц╕л╕ та п╕дтвердження, що й CLI/Calamares.
- Не заявля╓ усп╕шне встановлення, доки backend не виконав APPLY ╕ не пройшов post-install verification.

## Нативний Free Vision frontend

`tools/pascal/wsm_tui_fv.pas` - другий renderer того самого read-only потоку, написаний на FPC з Unicode-вар╕антом Free Vision (`UDrivers`, `UViews`, `UMenus`, `UApp`, `UDialogs`, `cwstring`). На в╕дм╕ну в╕д `tui.py`, в╕н не малю╓ рамки вручну: `TApplication` волод╕╓ екраном ╕ чергою под╕й, тому виб╕р диска, режим завантаження й п╕дтвердження шляху ╓ под╕ями, а не рядками виводу.

Межа frontend-а навмисно вузька:

- `ListDisks` чита╓ `/sys/block`, в╕дкида╓ `loop`, `ram`, `zram`, `sr`, `dm-`, `md` ╕ сорту╓ кандидат╕в за назвою - т╕ сам╕ правила, що й у Python-ekв╕валент╕;
- план створю╓ться лише сус╕дн╕м `wsm-partition` п╕сля повторного введення шляху диска; FV-застосунок н╕коли не виклика╓ `sgdisk`, `mkfs` чи `mount`;
- APPLY лиша╓ться вимкненим у сп╕льному backend; цей frontend не ма╓ жодного прапорця, щоб в╕дкрити його;
- програма працю╓ т╕льки з FPC 3.3.1 (`FV_UNICODE` + `cwstring`); Guix 3.2.2 ма╓ однобайтов╕ FV-юн╕ти й не може з╕брати цей renderer, тому ц╕ль `wsm-tui` винесено з `all` у Makefile. Рецепт цього комп╕лятора вже ╓ в канал╕ як `(wsm packages fpc-trunk)` (PR #911, злито в `main`); зб╕рку вказу╓мо через `make FPC=/path/to/fpc-3.3.1/bin/fpc wsm-tui`;
- екранний smoke у pty п╕дтверджу╓ UTF-8 кирилицю, рамки, виб╕р ╕ появу плану з `executed:false`; це не BIOS/UEFI acceptance ╕ не доказ реального ╕нсталятора.

Перев╕рка джерела (`tests/test_tui_fv_source.py`) ф╕ксу╓ Unicode-юн╕ти, в╕дсутн╕сть прямих руйн╕вних команд, повторне п╕дтвердження диска й в╕дмову в╕д APPLY. Вона не п╕дм╕ня╓ ╕нтерактивний smoke на реальному tty.

## Поточн╕ меж╕

TUI сьогодн╕ ╓ preview, а не робочим ╕нсталятором. Unit-тести Python використовують FakeScreen ╕ не доводять фактичне в╕дображення у tty; FV-frontend перев╕рено в pty, але не на ф╕зичному BIOS/UEFI-сеанс╕. Реальне APPLY ма╓ бути реал╕зоване в сп╕льному backend, а не додане до TUI як окремий шлях обходу безпеки.