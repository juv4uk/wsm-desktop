# Інсталятор WSM у «Вишні»: потік кроків, обладнання та докази

<!-- SPDX-License-Identifier: LicenseRef-Volnist -->

- Статус: **proposed / model-only** — реалізована лише модель стану, не інтегрований UI.
- Дата: 2026-12-14
- Рішення-власник: [ADR 0012](decisions/0012-installer-as-system-module.md)
- Канонічні контракти: [INSTALLER-HANDOFF.md](INSTALLER-HANDOFF.md), [PARTITIONING.md](PARTITIONING.md), [STATELESS-CONFIGURATION.md](STATELESS-CONFIGURATION.md), [HARDWARE-PROFILE-EVIDENCE.md](HARDWARE-PROFILE-EVIDENCE.md), [installer-lifecycle.md](../agents/skills/installer-lifecycle.md)
- Системна основа: [UI-SYSTEM.md](UI-SYSTEM.md), [ADR 0011](decisions/0011-unified-ui-system.md)

## 1. Призначення й межі

Інсталятор — **модуль цілісної системи «Вишня»**, не окрема програма. Він не створює власного вікна, стрічки меню, діалогів, циклу подій, input backend, IPC або протоколу. Система володіє вікнами, меню, подіями, командами, елементами керування та фокусом. Модуль інсталятора надає системі модель кроків, стан команд і дані для показу.

Це однопроцесна Toolbox-модель ADR 0011: модуль напряму використовує системні бібліотеки. Питання окремих клієнтів/процесів і способу підключення програм відкладене власником. Не додавати vy_proto, PTY, ncurses, сокети, клієнтські адаптери або паралельний UI.

**Поточна реалізація не має інтегрованого UI.** У гілці є чиста FPC-модель ui/src/wsm_install_steps.pas та її self-test. Вона не малює, не реєструє app-команди, не має власного циклу подій і не викликає Python backend. Це підготовчий модуль даних до появи затверджених системних API.

## 2. Джерело апаратного контексту

Кожен крок отримує той самий базовий контекст обладнання й профілю. Перехід між кроками не повинен скидати джерело, версію, ідентичність звіту чи категорії доказів.

- wsm_hwcheck — read-only збирач, який формує версійований JSON report. Схема 1.1.0 не скасовує заморожену схему 1.0.0; звіт перевіряється за власною оголошеною версією.
- wsm_install/profile.py — єдиний валідатор evidence bundle wsm-profile-evidence/2, прив'язаного до точних байтів hardware report, profile.scm і артефактів за SHA-256.
- profiles/hardware/<виробник>/<модель>/ — місце профілів, однак у перевіреному дереві є шаблони/README; реальних профілів з evidence bundle наразі немає.
- wsm_install/profile_match.py порівнює PCI vendor:device, але цей matcher не підключений до побудови плану. Не заявляти автоматичне призначення профілю як наявну функцію.

Модель приймає стан звіту й профілю як вхідні дані. Вона не читає sysfs, не відкриває пристрої, не парсить evidence.json і не видає доказів самостійно.

## 3. Три категорії доказовості

| Категорія | Що побачить користувач | Умова |
|---|---|---|
| **Підтверджено** | конкретний observation або функцію з посиланням на джерело | звіт або functional-test artifact підтверджує саме це твердження |
| **Відоме обмеження** | fail, часткову підтримку або відомий blocker | є явний limitation або негативний функціональний тест із джерелом |
| **Не оцінювалося** | статус невідомий | відсутній доказ; невідоме не можна трактувати як успіх чи невдачу |

**Inventory observation ≠ functional test.** PCI ID, sysfs driver binding, boot mode, наявність firmware або USB enumeration самі по собі не доводять, що функція працює. Статус functional pass допустимий лише за конкретного тесту, методу й артефакту.

## 4. Потік кроків

Наведені labels та IDs — **пропозиція для глобального меню**, не зареєстровані команди. Поточний vy_cmd уміє зберегти custom ID, але vy_core.RunAction не диспетчеризує handler активного модуля. Тому не призначати клавіші й не стверджувати, що ці команди вже виконуються.

| # | Крок | Команди глобального меню (проєкт) | Апаратний контекст | Джерело доказу | Умова «Далі» |
|---:|---|---|---|---|---|
| 0 | Огляд обладнання | Журнал · Попередній перегляд · Скасувати · Далі | повний поточний report | report ID, schema, source, hash; inventory observations | лише валідний report; інакше Далі вимкнено з причиною |
| 1 | Апаратний профіль і докази | Назад · Далі · Попередній перегляд · Журнал · Скасувати | той самий report + обраний vendor/model профілю | profile.py, profile_match.py, evidence.json, profile.scm, artifacts | «Далі» лише за валідного report і валідного evidence; без профілю, без evidence або з невалідним evidence доступний preview, перехід вимкнено з причиною |
| 2 | Цільовий диск | Назад · Далі · Попередній перегляд · Журнал · Скасувати | той самий валідний report/profile + inventory дисків і явно обрана ціль | disk_identity.py: стабільна identity, size, major/minor, topology, live-media check | потрібні валідний report, валідний profile evidence і target зі станом ready; ambiguous/live media/changed блокує перехід |
| 3 | Попередній перегляд розбиття | Назад · Далі · Попередній перегляд · Журнал · Скасувати | той самий report/profile/target | partition.py повертає layout як дані; install_steps.py повертає argv як дані з абсолютними TRUSTED_TOOLS | лише валідний layout preview; нічого не виконується |
| 4 | Перевірка плану | Назад · Попередній перегляд · Журнал · Скасувати; Далі вимкнено | report/profile/target/layout + digest | consent.py — grant на digest; journal.py — append-only/fsync; executor.py — preview-only | перехід до APPLY недоступний; dry_run=False відхиляється executor-ом |

Недоступна команда має лишатися видимою та вимкненою з поясненням, коли її майбутній системний API буде реалізовано. Зараз ця таблиця є специфікацією поведінки, а не працездатним меню.

## 5. Режим і межа безпеки

**Єдиний режим FPC-моделі — preview-only.** Відсутність профілю або evidence не блокує діагностичний перегляд того, що вже відомо, але блокує «Далі» на кроці профілю та всі наступні кроки планування. `psValid` означає, що зовнішній власник (Python `wsm_install/profile.py`) уже перевірив bundle; FPC-модель сама не читає і не валідовує `evidence.json`. Наявність валідного profile/evidence також не вмикає APPLY.

wsm_install/executor.py наразі безумовно відхиляє dry_run=False. Модель інтерфейсу не має повноважень змінювати цей контракт.

FPC unit лише зберігає:
- 5 кроків і proposed command IDs;
- enabled/disabled state та причину;
- summary report/profile на кожному кроці;
- observations з type, source і категорією доказу;
- стани report/profile/target/layout.

FPC unit не:
- читає /sys, /proc, block devices або evidence.json;
- вибирає профіль чи диск і не створює partition layout;
- генерує команди TRUSTED_TOOLS;
- видає consent, digest або журнал;
- запускає APPLY, mkfs, mount, repartition, guix system init чи зовнішні команди;
- підтверджує postconditions.

Планування, disk identity, consent, журнал, executor і verify залишаються власністю наявних модулів Python wsm_install.

## 6. Системні прогалини, які не можна обходити

| Прогалина | Фактичний стан у коді | Що потрібне від системи |
|---|---|---|
| App command dispatch | vy_cmd зберігає custom ID, але Action=-1; vy_core.RunAction не викликає app handler | системний registry з owner ID, stable ID, enabled state, reason і in-process handler dispatch |
| Меню активного модуля | vy_wm зберігає menu item і MiDisabled, але повного lifecycle/ownership/dispatch немає | API системи для внесення/оновлення/видалення пунктів активного модуля |
| Контроли/діалоги | vy_ctrl.pas відсутній | системний control/dialog layer |
| Фокус | kTab, kEnter, kEsc є в events; traversal controls у vy_core відсутній | системний focus order, Tab/Shift+Tab, Enter/Esc і спільні mouse actions |
| Гарячі клавіші | docs/UI-SHORTCUTS.md відсутній; ADR 0013/0014 у дереві не знайдено | власник має надати/затвердити канонічні bindings та їхні джерела |
| In-process handoff | узгодженого виклику з FPC до Python wsm_install немає | окреме системне рішення про typed call boundary; не використовувати socket, vy_proto, PTY, ncurses або shell bridge |

Ці прогалини означають, що інтегрований інсталятор поки не може бути реалізований без зміни самої Вишні. У цьому PR не створюються клієнти, adapter-и, transport-и або вигадані контроли.

## 7. Перевірки та рівні доказу

| Рівень | Що доводить | Стан |
|---|---|---|
| Статичний огляд | відповідність моделі її контракту | виконано оглядом коду й документів |
| FPC 3.2.2 build + --selftest | Pascal компіляцію та поведінку моделі, зокрема profile/evidence gate | останній раніше перевірений CI не є доказом для нових комітів; для поточного HEAD потрібен новий exact-head run |
| make check-ui-m0 | базові UI тести плюс доступний локальний installer self-test | тест зареєстрований; без локального FPC Pascal частина буде явним skip |
| Replay/PBM | відтворюваність системного кадру | наявні M0–M5 кадри не є кадрами інсталятора |
| Guix evaluation | пакетну інтеграцію | окремий CI status; це не QEMU acceptance |
| QEMU TCG/KVM | майбутній інтегрований UI та сценарій на disposable qcow2 | цей UI ще не інтегрований; приймання не виконано |
| Фізичне обладнання | роботу конкретної машини | не перевірялося |

Офіційний upstream snapshot для Linux x86_64 FPC trunk 3.3.1, доступний на 2026-12-14, має build-запис від 2026-12-13: `3.3.1-22674-g87a6a69434-unpushed` ([README snapshot](https://downloads.freepascal.org/fpc/snapshot/trunk/x86_64-linux/README-fpc-3.3.1.x86_64-linux)). Це development snapshot, а не стабільний реліз; upstream прямо попереджає, що development versions не підтримуються й можуть містити нові помилки ([політика development builds](https://docs.freepascal.org/docs/coding/develop/)). У цьому PR snapshot не встановлювався й FPC 3.3.1 build/self-test не виконувався. Поточні Guix UI package та CI workflow усе ще використовують FPC 3.2.2. Не підмінювати системний компілятор development snapshot без окремого рішення про package closure; наступний безпечний крок — окрема ізольована exact-snapshot CI-перевірка FPC 3.3.1, а не неперевірена заміна toolchain усієї системи.
