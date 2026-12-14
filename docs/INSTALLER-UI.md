# Інсталятор WSM як системний модуль «Вишня»

<!-- SPDX-License-Identifier: LicenseRef-Volnist -->

- **Статус:** реалізація-модуль у PR #980; архітектурне рішення [ADR 0017](decisions/0017-installer-as-system-module.md) має статус **proposed**.
- **Канонічне завдання:** [#912 — інсталятор як модуль системи](https://github.com/juv4uk/wsm-desktop/issues/912).
- **Системний UI:** [#948](https://github.com/juv4uk/wsm-desktop/issues/948), [ADR 0011](decisions/0011-unified-ui-system.md).
- **Пов'язані рішення:** [ADR 0012](decisions/0012-fpc-ide-under-global-menu.md), [ADR 0013](decisions/0013-single-shortcut-standard.md), [ADR 0014](decisions/0014-integral-system.md), [ADR 0015](decisions/0015-no-terminal-gui-managed-system.md), [ADR 0016](decisions/0016-programs-as-wasm-modules.md).
- **Інші frontend-и інсталятора:** [#10](https://github.com/juv4uk/wsm-desktop/issues/10) — CLI, TUI та Calamares лишаються окремими шляхами.

## 1. Архітектура: модуль, не окрема програма

Інсталятор використовує системні модулі «Вишні» безпосередньо як бібліотеки. Він не створює власного вікна верхнього рівня, меню, циклу подій, framebuffer, renderer, вводу, процесу-клієнта або транспорту.

Поточне розділення в коді:

| Модуль | Власність |
| --- | --- |
| vy_wm | системне вікно, стрічка глобального меню, app-owned меню й черга app-команд |
| vy_ctrl | системний діалог, кнопки/списки, малювання контролів, Tab/Shift+Tab/Enter/Esc та миша |
| vy_events / vy_core | єдина системна черга й диспетчеризація подій |
| vy_cmd | стандартні глобальні команди й системні скорочення |
| vy_install | чиста FPC-модель кроків, evidence gate, доступність команд та read-only proof summary |
| vy_install_view | побудова TDialog через vy_ctrl; жодного власного renderer |
| vy_install_shell | під'єднання діалогу до vy_wm, меню активної програми й передавання команд host-у |
| wsm_install/ | Python backend: перевірка звіту/профілю, plan, disk identity, consent, journal, executor та verify |

InstallerShellAttach використовує системні WmAddDialog, WmAppReplaceMenu та app-scoped command IDs. Host оболонки отримує команду через системний WmTakeAppCmd і передає її в InstallerShellDispatchAppCommand; кнопки діалогу проходять через той самий handler через InstallerShellConsumeDialogResult.

Це **не окремий event loop**: модуль не викликає RunDesktop, не читає /dev/input і не споживає чужі app-команди. Окреме підключення lifecycle модуля до системного host-а ще потребує узгодження в межах ADR 0014/0016; поточні shell entrypoints не слід видавати за завершений системний app lifecycle.

### Команди й клавіатура

Модуль заявляє семантичні дії, а не власні клавіші:

| Command ID | Назва | Коли доступна |
| --- | --- | --- |
| installer.back | Назад | коли існує попередній крок |
| installer.next | Далі | лише коли evidence gate поточного кроку пройдено |
| installer.cancel | Скасувати | до завершення сеансу |
| installer.preview | Попередній перегляд | коли є report, який можна показати |
| installer.journal | Журнал | коли backend повідомив про доступний журнал |

App-owned команди мають стабільні ID у діапазоні CmdAppBase + 24 + Ord(Command) та йдуть через системну чергу Вишні. **Власних Alt/Ctrl/Function-key скорочень у модуля немає.** Відповідно до ADR 0013 програма заявляє команду, а клавішу/підказку визначає система. Не додавати окремі Alt+B/N/C/P/J або власний key parser.

У вікні Tab/Shift+Tab переміщують фокус системних контролів; Enter активує сфокусовану кнопку; Esc повертає ту саму команду скасування, що й глобальне меню; миша працює через DlgClick. Недоступні дії позначаються MiDisabled у глобальному меню й не додаються як активні кнопки.

## 2. Потік кроків

Станова модель у ui/src/vy_install.pas має послідовність:

    Обладнання → Апаратний профіль → Цільовий диск
               → План розбиття → Огляд digest згоди → Попередній перегляд

Це UI-послідовність, а не окремий backend workflow. На кожному кроці view повторно показує свіжість report, обраний профіль, збіг із поточним report, категорії доказів та доступні metadata/digest.

| Крок | Команди глобального меню | Обладнання / контекст | Доказ і gate |
| --- | --- | --- | --- |
| **Обладнання** | Далі, Скасувати, Попередній перегляд, Журнал | report wsm_hwcheck, report ID і schema version | лише наявний та позначений свіжим report дозволяє відкрити profile step |
| **Апаратний профіль** | Назад, Далі, Скасувати, Попередній перегляд, Журнал | vendor/model/slug, статус evidence bundle, source digest та match details | валідний wsm-profile-evidence/2 і рівно один strict match до поточного report; missing/invalid/unmatched/ambiguous лишають тільки preview |
| **Цільовий диск** | Назад, Далі, Скасувати, Попередній перегляд, Журнал | read-only target identity; серійні/стабільні поля не виводяться без потреби | disk_identity.py має надати зафіксовану identity; повторне звіряння перед будь-якою майбутньою руйнівною фазою лишається backend-власністю |
| **План розбиття** | Назад, Далі, Скасувати, Попередній перегляд, Журнал | partition plan як дані: типи, розміри, mount points і попередження | partition.py формує дані; PlanPreviewAvailable — лише read-only preview, не виконання |
| **Огляд digest згоди** | Назад, Далі, Скасувати, Попередній перегляд, Журнал | точний PlanDigest, ConsentStepIndex, purpose кроку та ConsentStepDigest | metadata надходять від wsm_install.plan_digest / wsm_install.consent; Pascal лише показує, не обчислює та не схвалює |
| **Попередній перегляд** | Назад, Скасувати, Попередній перегляд, Журнал | усі підтвердження, обмеження, not_assessed, plan і consent metadata | завжди PreviewOnly=True; executor.py не дозволяє dry_run=False |

Кроки виконання й post-install verification **не активуються** цією FPC-моделлю: нинішній backend має preview-only executor, отже UI не може створити вигаданий «успіх» без фактично виконаного backend workflow.

## 3. Hardware evidence: чотири окремі перевірки

1. **Report present/fresh.** wsm_hwcheck надає inventory report; наявність пристрою або прив'язаного driver-а не є функціональним тестом. Застарілий або відсутній report не дозволяє перейти до профілю/цілі.
2. **Evidence bundle valid.** wsm_install/profile.py — єдиний валідатор wsm-profile-evidence/2, перевіряє джерело профілю, evidence.json, digest-и артефактів та function-test logs.
3. **Profile matches report.** wsm_install/profile_match.py розрізняє matched, ambiguous, skipped; лише один strict match придатний для поточної машини. Валідність bundle **не доводить** збіг із поточним hardware report.
4. **Target identity captured.** disk_identity.py надає read-only identity; повторна ідентифікація перед майбутньою руйнівною фазою не замінюється FPC state.

У view окремо показуються три категорії: **підтверджено**, **відомі обмеження**, **не оцінювалося**. Вони не зводяться до одного «балла сумісності».

### Що відбувається без доказів

- Немає report або він застарів: немає переходу до профілю/цілі.
- Профіль відсутній, без evidence, невалідний, не збігається або має неоднозначний match: можна показати report та причину, але Target і наступні кроки не відкриваються.
- Навіть за валідного bundle, єдиного match та вибраної target identity модель залишається preview-only — це обмеження чинного executor, а не статус hardware evidence.

У profiles/hardware/ на момент огляду є шаблони/документація; підтверджених native Linux functional evidence bundles для acceptance цього PR не виявлено. Синтетичні replay fixture не є доказами реального обладнання.

## 4. Безпека й межі backend

FPC-код не читає evidence.json/JSON Schema, не відкриває block devices, не запускає shell/процеси, не обчислює plan або step digest, не записує журнал і не має APPLY.

Правила залишаються у власних модулях wsm_install/:

- partition.py: plan як дані, а не операція над диском;
- install_steps.py: тільки абсолютні інструменти з TRUSTED_TOOLS;
- executor.py: поточний executor preview-only; dry_run=False відхиляється;
- profile.py / profile_match.py: evidence bundle та строгий match;
- disk_identity.py: повторна ідентифікація target перед майбутньою руйнівною фазою;
- consent.py: окрема згода на крок, прив'язана до plan_digest, step_index, step_digest;
- journal.py: append-only JSONL, O_APPEND, fsync;
- verify.py: read-only postcondition observer; невідоме лишається unverified.

FPC показує отримані значення. Він не перераховує SHA-256 і не створює ConsentGrant. Жодної фізичної інсталяції, repartition, formatting або guix system init цей модуль не виконує.

## 5. Самоперевірка, replay та еталонний кадр

- ui/src/vy_install.pas має InstallerSelfTest для report freshness, profile evidence/match, target identity, плану, consent digests та preview-only.
- ui/src/vy_install_view.pas має InstallerViewSelfTest: Tab/Shift+Tab, Enter/Esc, миша, контроль системної місткості CtlMax і fingerprint фактично намальованого TFrame.
- ui/src/vy_install_shell.pas має InstallerShellSelfTest: system window manager, global app menu, command queue, однаковий dispatch для меню/кнопки, read-only preview/journal request.
- ui/src/vy_install_selftest.lpr підтримує --selftest та --replay FILE. Replay працює лише з синтетичними даними в пам'яті, не пише backend journal і не звертається до дисків.
- ui/src/scenarios/ містить сценарії без профілю та з синтетичним профілем. Installer-specific frame fingerprint виводиться runner-ом; він не вважається закріпленим golden, доки немає збереженого очікуваного значення з фактичного виконання.

### Команди

    cd ui
    make selftest
    make installer-selftest-331 FPC_TRUNK=/absolute/path/to/fpc-3.3.1

make selftest використовує доступний FPC системної оболонки. Другий target вимагає точний FPC_TRUNK -iV = 3.3.1; іншу версію він не використовує. Компіляція/виконання FPC 3.3.1, QEMU acceptance та фізичне обладнання позначаються як неперевірені, доки не будуть реально пройдені.

## 6. Системні питання, що лишаються відкритими

1. Який системний owner/lifecycle викликає InstallerShellAttach, передає app-команди із WmTakeAppCmd до InstallerShellDispatchAppCommand і передає read-only preview/journal requests backend owner-у?
2. Як нативний FPC installer module співвідноситься з ADR 0016 про WASM application modules: чи це затверджений системний виняток/вбудований module, чи ADR 0016 потребує уточнення власником?
3. Чи достатній current report freshness contract для фізичної інсталяції, чи потрібна окрема versioned live-session envelope?
4. Які реальні vendor/model evidence bundles першими проходять native Linux functional acceptance?
5. Чи слід зберігати installer frame fingerprint як окремий golden після підтвердженого запуску FPC у CI/QEMU?
6. Чи є цей модуль додатковим desktop шляхом до CLI/TUI/Calamares або частиною одного з їхніх UX? Цей PR не скасовує #10.



## Потрібно від системи

Власник оболонки визначає AppId і передає наявний THwSnapshot та вже перевірений Python результат як TInstallerEvidence. Для диска системний host передає вибраний індекс у наявний wsm_install/disk_identity.py і повертає перевірений результат; FPC лише показує його. Нових API у vy_wm/vy_ctrl чи writer-операцій PR не додає.

### Наявні сигнатури (перевірено в feat/fpc-trunk)

| Потреба | Модуль | Сигнатура |
|---|---|---|
| елементи керування | `vy_ctrl` | `DlgInit`, `DlgLabel`, `DlgButton`, `DlgCheck`, `DlgField`, `DlgList`, `DlgListAdd`, `DlgListSel`, `DlgFieldText`, `DlgTakeResult` |
| вікно під діалог | `vy_wm` | `WmAddDialog(Wm, X, Y, W, H, @Dlg, Title, AppId)` |
| меню програми | `vy_wm` | `WmAppSetName`, `WmAppSetMenuName`, `WmAppAddItem` (команди ≥ `CmdAppBase`) |
| черга команд | `vy_wm` | `WmPostAppCmd`, `WmTakeAppCmd` |

**Ліміти:** до 16 елементів на діалог; до 16 рядків списку по 47 байт.
Довші переліки — сторінками або прокруткою.

**Відкрите питання до власника:** скорочення команд інсталятора.
Глобальні скорочення не вигадуються (ADR 0013), власних програмних
інсталятор поки не реєструє.
