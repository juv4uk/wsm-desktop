# Псевдографічний режим інсталятора WSM

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХІВ / LEGACY - стан 2026-12-17.** Цей документ описує попередню Guix System/Linux-libre, Python та/або Calamares/CLI/TUI лінію. Ці backend-и, runtime й frontend-и не є активним продуктом, build path, package manager або required CI. Увесь текст нижче, включно зі статусами, командами, тестами й вимогами, збережено для історії та provenance; він не є чинною специфікацією й не повинен виконуватися чи відновлюватися.
>
> **Актуальна межа:** user-facing інсталятор - вікна FPC "Вишні"; нині це read-only preview без повного production lifecycle та без destructive APPLY на фізичні диски. Див. [INSTALLER-UI.md](INSTALLER-UI.md) та наступні кроки [#1651-#1655](https://github.com/juv4uk/wsm-desktop/issues/1651). Не плутати ці історичні вимоги з чинною реалізацією.


- Архівний статус: **Python/Free Vision TUI preview; user-facing frontend видалено**
- Код: `wsm_install/tui.py` (Python) і `tools/pascal/wsm_tui_fv.pas` (Free Vision)
- Тести: `tests/test_tui.py`, `tests/test_tui_fv_source.py`
- Спільний UX-контракт трьох режимів: INSTALLER.md

## Місце TUI серед трьох варіантів

Основний інсталяційний Live-сеанс пропонує три режими: **консольний CLI**, **псевдографічний TUI** та **графічний Calamares**. Цей документ описує лише другий режим.

TUI - це повноекранний текстовий інтерфейс у терміналі з рамками, підсвіченим вибором та керуванням стрілками. Він не потребує desktop, Qt, Calamares або GPU. Це не те саме, що звичайний консольний CLI: CLI використовує послідовні текстові prompt-и без повноекранного перемальовування.

## Поточна поведінка

TUI дозволяє вибрати диск і firmware mode, перевірити точний шлях цілі та отримати read-only план. Install callback відсутній. Після preview інтерфейс повідомляє, що APPLY вимкнено, команди розбиття/форматування/монтування не виконувалися, а WSM не встановлено.

Клавіші: стрілки або j/k; на українській розкладці - о/л; вихід - q/й. У полі підтвердження шляху ці символи залишаються звичайними символами назви пристрою.

## Вимоги для завершеного TUI

- Запускається як окремий пункт Installer Selector, а не як неявна заміна CLI чи Calamares.
- Проходить реальний інтерактивний smoke на ISO у BIOS та UEFI.
- Кирилиця, рамки, US/UA перемикання, backspace, Esc і навігація працюють на tty.
- Використовує спільні hardware report, typed plan і єдиний Guix backend.
- Показує ті самі перевірки цілі та підтвердження, що й CLI/Calamares.
- Не заявляє успішне встановлення, доки backend не виконав APPLY і не пройшов post-install verification.

## Нативний Free Vision frontend

`tools/pascal/wsm_tui_fv.pas` - другий renderer того самого read-only потоку, написаний на FPC з Unicode-варіантом Free Vision (`UDrivers`, `UViews`, `UMenus`, `UApp`, `UDialogs`, `cwstring`). На відміну від `tui.py`, він не малює рамки вручну: `TApplication` володіє екраном і чергою подій, тому вибір диска, режим завантаження й підтвердження шляху є подіями, а не рядками виводу.

Межа frontend-а навмисно вузька:

- `ListDisks` читає `/sys/block`, відкидає `loop`, `ram`, `zram`, `sr`, `dm-`, `md` і сортує кандидатів за назвою - ті самі правила, що й у Python-ekвіваленті;
- план створюється лише сусіднім `wsm-partition` після повторного введення шляху диска; FV-застосунок ніколи не викликає `sgdisk`, `mkfs` чи `mount`;
- APPLY лишається вимкненим у спільному backend; цей frontend не має жодного прапорця, щоб відкрити його;
- програма працює тільки з FPC 3.3.1 (`FV_UNICODE` + `cwstring`); Guix 3.2.2 має однобайтові FV-юніти й не може зібрати цей renderer, тому ціль `wsm-tui` винесено з `all` у Makefile. Рецепт цього компілятора вже є в каналі як `(wsm packages fpc-trunk)` (PR #911, злито в `main`); збірку вказуємо через `make FPC=/path/to/fpc-3.3.1/bin/fpc wsm-tui`;
- екранний smoke у pty підтверджує UTF-8 кирилицю, рамки, вибір і появу плану з `executed:false`; це не BIOS/UEFI acceptance і не доказ реального інсталятора.

Перевірка джерела (`tests/test_tui_fv_source.py`) фіксує Unicode-юніти, відсутність прямих руйнівних команд, повторне підтвердження диска й відмову від APPLY. Вона не підміняє інтерактивний smoke на реальному tty.

## Поточні межі

TUI сьогодні є preview, а не робочим інсталятором. Unit-тести Python використовують FakeScreen і не доводять фактичне відображення у tty; FV-frontend перевірено в pty, але не на фізичному BIOS/UEFI-сеансі. Реальне APPLY має бути реалізоване в спільному backend, а не додане до TUI як окремий шлях обходу безпеки.