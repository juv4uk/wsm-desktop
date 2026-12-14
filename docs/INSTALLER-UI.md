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
| vy_install | чиста FPC-модель кроків, нормалізований evidence state та доступність семантичних команд |
| vy_install_hw | THwSnapshot і абстрактний THwProvider; без читання файлів та парсингу JSON |
| vy_install_dlg | InstallerBuildStep: заповнює TDialog на кожному кроці, показує причини блокування й ділить диски на сторінки |
| vy_install_shell | передає TDialog системному WmAddDialog, під'єднує меню/чергу команд і віддає host-у обраний індекс диска |
| vy_install_view | окремий тестовий evidence-view для перевірки повного переліку доказів і часткового малювання |
| wsm_install/ | модуль Python: перевірка звіту/профілю, plan, disk identity, consent, journal, executor та verify |

InstallerShellAttach використовує системні WmAddDialog, WmAppReplaceMenu та app-scoped command IDs. Host передає власний THwProvider через InstallerShellSetHardwareFromProvider; модуль зчитує один готовий THwSnapshot і не володіє provider-ом. Shell малює активний крок через InstallerBuildStep, не через окремий renderer. Host оболонки отримує команду через системний WmTakeAppCmd і передає її в InstallerShellDispatchAppCommand; кнопки діалогу проходять через той самий handler через InstallerShellConsumeDialogResult. Перед переходом «Далі» shell повторно перевіряє ті самі hardware-gates, що й діалог, тому app-command із черги не обходить ідентифікацію цілі.

Це **не окремий event loop**: модуль не викликає RunDesktop, не читає /dev/input і не споживає чужі app-команди. Окреме підключення lifecycle модуля до системного host-а ще потребує узгодження в межах ADR 0014/0016; поточні shell entrypoints не слід видавати за завершений системний app lifecycle.

### Команди й клавіатура

Модуль заявляє семантичні дії, а не власні клавіші:

| Command ID | Назва | Коли доступна |
| --- | --- | --- |
| installer.back | Назад | коли існує попередній крок |
| installer.next | Далі | лише коли evidence gate поточного кроку пройдено |
| installer.cancel | Скасувати | до завершення сеансу |
| installer.preview | Попередній перегляд | коли є report, який можна показати |
| installer.journal | Журнал | коли система перевірки повідомила про доступний журнал |

App-owned команди мають стабільні ID у діапазоні CmdAppBase + 24 + Ord(Command) та йдуть через системну чергу Вишні. **Власних Alt/Ctrl/Function-key скорочень у модуля немає.** Відповідно до ADR 0013 програма заявляє команду, а клавішу/підказку визначає система. Не додавати окремі Alt+B/N/C/P/J або власний key parser.

У вікні Tab/Shift+Tab переміщують фокус системних контролів; Enter активує сфокусовану кнопку; Esc повертає ту саму команду скасування, що й глобальне меню; миша працює через DlgClick. Недоступні дії позначаються MiDisabled у глобальному меню; у короткому Hint показується причина (до 31 байта), а повне пояснення лишається в діалозі. Недоступні кнопки не додаються як активні.

## 2. Потік кроків

Станова модель у ui/src/vy_install.pas має послідовність:

    Обладнання → Профіль → Ціль (диск) → Розмітка (перегляд)
               → Згода (перегляд) → Підсумок

Це Послідовність інтерфейсу, а не окремий процес системи перевірки. На кожному кроці InstallerBuildStep отримує THwSnapshot і вже перевірений TInstallerEvidence; FPC не виводить статус із відсутніх даних і не підтверджує hardware функціональність.

| Крок | Команди глобального меню | Обладнання / контекст | Доказ і gate |
| --- | --- | --- | --- |
| **Обладнання** | Далі, Скасувати, Попередній перегляд, Журнал | звіт wsm-hwcheck, його ідентифікатор і версія схеми | лише наявний і свіжий звіт дозволяє відкрити крок профілю |
| **Профіль** | Назад, Далі лише з доказами, Скасувати, Попередній перегляд, Журнал | ідентифікатор профілю, стан і джерело пакета доказів, деталі зіставлення, обмеження й неоцінені властивості | модуль Python підтверджує валідний wsm-profile-evidence/2 і точний збіг із поточним звітом; інакше «Далі» вимкнено з причиною |
| **Ціль (диск)** | Назад, Далі лише після перевірки, Скасувати, Попередній перегляд, Журнал | список дисків, сторінка, обраний індекс, модель і стан ідентичності; приватні серійні значення не показуються | обраний індекс має посилатися на незнімний диск із оціненою збіжною ідентичністю, а disk_identity.py — повернути підтвердження; «не оцінено» не є збігом |
| **Розмітка (перегляд)** | Назад, Далі лише за наявності плану, Скасувати, Попередній перегляд, Журнал | переданий план як дані, його відбиток, кількість обмежень і неоцінених властивостей | partition.py/plan.py передає перевірений план; відсутній план або відбиток вимикає «Далі» |
| **Згода (перегляд)** | Назад, Далі лише з усіма дані, Скасувати, Попередній перегляд, Журнал | відбиток плану, індекс і призначення кроку, відбиток кроку згоди | consent.py передає вже сформовані дані; FPC лише показує їх, не створює та не схвалює згоду |
| **Підсумок** | Назад, Скасувати, Попередній перегляд, Журнал | короткий підсумок звіту, профілю, відбитків плану/згоди та трьох категорій доказу | останній крок лише для читання; APPLY, форматування, розмітка й `guix system init` не існують у цьому модулі |

Кроки виконання й post-install verification **не активуються** цією FPC-моделлю: чинний executor.py підтримує лише режим попереднього перегляду, тому UI не може створити вигаданий «успіх» без фактично виконаного backend workflow.

### Суміжний крок «Екран» — ADR 0018

Власник окремо визначив, що вибір екрана має посилатися на [ADR 0018](decisions/0018-screen-canvas-and-scale.md) та передавати назви ключів конфігурації **`screen.canvas`** і **`screen.scale`**. Це налаштування системи, а не доказ функціональності hardware profile і не частина підтвердження цільового диска.

Контракт значень у `vy_screen` / ADR 0018:
- `screen.canvas`: ціле значення `0..2` — відповідно 480×270, 960×540 або 1920×1080;
- `screen.scale`: ціле значення `0..4` — `0` означає «Авто», `1..4` — примусовий цілий масштаб.

Фізичний розмір поточного framebuffer доступний системі як `TFbInfo.Width/Height`; `TWm.ScreenW/ScreenH` відображають розміри полотна оболонки. Ці величини не можна ототожнювати. Host повинен передати фактичний вихідний розмір у знімок екрана; якщо його немає, придатність варіанта є **«не оцінено»**, а не pass. Перевірка вміщення використовує наявну системну функцію `ScreenEffectiveScale`, а не власний FPC-валідатор.

**Межа цієї реалізації:** шість основних safety-кроків вище вже визначені в `TInstallerStep`; окремий крок «Екран» ще не підключено до навігації. Його не можна мовчки вважати реалізованим: потрібне рішення власника, чи це сьомий необов'язковий крок після профілю, чи окрема сторінка налаштування. Також host має визначити, як передати `TScreenCfg` і розміри framebuffer та як забрати вибір назад як дані. До появи цього handoff крок лишається неоціненим/недоступним із поясненням.

Інсталяторний FPC-модуль **не викликає** `SettingsSave`, не пише `/var/lib/vyshnia/settings.conf` і не змінює `ScreenCfg` глобально. Він може лише показати й повернути обрані значення як дані system-owned host-у. Збереження підтвердженої системної конфігурації, якщо воно потрібне, належить окремому системному модулю за ADR 0018, не шляху встановлення.

## 3. Hardware evidence: чотири окремі перевірки

1. **Наявність і свіжість звіту.** wsm-hwcheck надає звіт про перелік обладнання; наявність пристрою або прив'язаного driver-а не є функціональним тестом. Застарілий або відсутній звіт не дозволяє перейти до профілю/цілі.
2. **Перевірка пакета доказів.** wsm_install/profile.py — єдиний валідатор wsm-profile-evidence/2, перевіряє джерело профілю, evidence.json, відбитки артефактів та function-test logs.
3. **Збіг профілю зі звітом.** wsm_install/profile_match.py розрізняє matched, ambiguous, skipped; лише один strict match придатний для поточної машини. Валідність пакета доказів **не доводить** його збігу з поточним звітом про обладнання.
4. **Target identity captured.** disk_identity.py перевіряє саме обраний індекс із THwSnapshot; диски з `IdentityEvaluated=False`, без точного збігу або з removable=true не проходять. Повторна ідентифікація перед майбутньою руйнівною фазою не замінюється FPC state.

У view окремо показуються три категорії: **підтверджено**, **відомі обмеження**, **не оцінювалося**. Вони не зводяться до одного «балла сумісності».

### Що відбувається без доказів

- Немає звіту або він застарів: «Далі» вимкнено, причина видима; обладнання лишається «не оцінено».
- Профіль відсутній, без пакета доказів, невалідний, не збігається або має неоднозначний збіг: можна побачити звіт і причину, але «Далі» на кроці профілю вимкнено; до згоди перейти неможливо.
- Навіть за валідного bundle, єдиного match та вибраної target identity модель залишається лише попередній перегляд — це обмеження чинного executor, а не статус hardware evidence.

У profiles/hardware/ на момент перевірки є шаблони/документація; підтверджених native Linux functional evidence bundles для acceptance цього PR не виявлено. Синтетичні сценарії відтворення не є доказами реального обладнання.

## 4. Безпека й межі системи перевірки

FPC-код не читає evidence.json/JSON Schema, не відкриває block devices, не запускає shell/процеси, не обчислює plan або step digest, не записує журнал і не має APPLY.

Правила залишаються у власних модулях wsm_install/:

- partition.py: plan як дані, а не операція над диском;
- install_steps.py: тільки абсолютні інструменти з TRUSTED_TOOLS;
- executor.py: поточний executor лише попередній перегляд; dry_run=False відхиляється;
- profile.py / profile_match.py: пакет доказів і точне зіставлення;
- disk_identity.py: повторна ідентифікація target перед майбутньою руйнівною фазою;
- consent.py: окрема згода на крок, прив'язана до plan_digest, step_index, step_digest;
- journal.py: append-only JSONL, O_APPEND, fsync;
- verify.py: лише читання postcondition observer; невідоме лишається unverified.

FPC показує отримані значення. Він не перераховує SHA-256 і не створює ConsentGrant. Жодної фізичної інсталяції, repartition, formatting або guix system init цей модуль не виконує.

## 5. Самоперевірка, replay та еталонний кадр

- ui/src/vy_install.pas має InstallerSelfTest для report freshness, profile evidence/match, target identity, плану, consent digests та лише попередній перегляд.
- ui/src/vy_install_dlg.pas має InstallerDialogSelfTest: усі шість кроків для чотирьох синтетичних машин, причини вимкнення, ліміти CtlMax/ListMax, сторінки дисків та відмову для невідповідної цілі.
- ui/src/vy_install_view.pas має InstallerViewSelfTest: Tab/Shift+Tab, Enter/Esc, миша, контроль системної місткості CtlMax і fingerprint фактично намальованого TFrame.
- ui/src/vy_install_hw.pas має абстрактний THwProvider і чотири синтетичні знімки; джерело для продуктивного запуску надає система.
- ui/tests/vy_install_hw_selftest.lpr виконує runtime-перевірки чотирьох синтетичних машин, звіряє report ID/schema/profile slug/selected disk index у докази системи перевірки та перевіряє причини блокування. Runner запускається через `make selftest`, UI core workflow, FPC 3.2.2 і pinned FPC 3.3.1 acceptance.
- ui/src/vy_install_shell.pas має InstallerShellSelfTest: системний менеджер вікон, глобальне меню програми, черга команд, однаковий dispatch для меню/кнопки, лише читання preview/journal request та окремий gate для «Далі».
- ui/src/vy_install_selftest.lpr підтримує --selftest і `--replay` з вбудованими сценаріями `no-profile`, `verified-profile`, `no-report`, `disk-mismatch`. Сценарії зберігаються в коді; runner не читає fixture-файлів, не відкриває диски й не пише backend journal.
- Еталонний кадр: `InstallerGoldenFrameFingerprint = E2875A06`. Значення отримане з фактичного кадру системного view; self-test порівнює повний кадр із golden та окремо перевіряє побітову рівність часткового й повного перемалювання. Перевірка pinned FPC trunk 3.3.1 зараховується лише після зеленого acceptance job на тому самому HEAD.

### Команди

    cd ui
    make selftest
    make installer-selftest-331 FPC_TRUNK=/absolute/path/to/fpc-3.3.1

make selftest використовує доступний FPC системної оболонки та запускає модельний, діалоговий, апаратний і shell self-tests плюс чотири replay-сценарії. Target `installer-selftest-331` вимагає точний `FPC_TRUNK -iV = 3.3.1`, збирає `vyshnia_m0.lpr`, installer runner і self-test у окремий каталог `build/fpc-331` (щоб не змішувати PPU різних компіляторів), потім запускає UI, installer self-test та чотири in-memory replay-сценарії. UI-core workflow має окремий job, який будує компілятор з pinned `wsm/packages/fpc-trunk.scm` через locked Guix і запускає цей target. Результат для поточного HEAD треба брати лише з exact-head job; наявність target у Makefile не є доказом компіляції. QEMU acceptance та фізичне обладнання — окремі, ще не виконані рівні.

## 6. Системні питання, що лишаються відкритими

1. Який системний owner/lifecycle викликає InstallerShellAttach, передає app-команди із WmTakeAppCmd до InstallerShellDispatchAppCommand і передає лише читання preview/journal requests власнику системи перевірки?
2. Як нативний FPC installer module співвідноситься з ADR 0016 про WASM application modules: чи це затверджений системний виняток/вбудований module, чи ADR 0016 потребує уточнення власником?
3. Чи достатній чинний контракт свіжості звіту для фізичної інсталяції, чи потрібна окрема versioned live-session envelope?
4. Які реальні vendor/model evidence bundles першими проходять перевірку функціональності на Linux?
5. Чи слід зберігати installer frame fingerprint як окремий golden після підтвердженого запуску FPC у CI/QEMU?
6. Чи є цей модуль додатковим desktop шляхом до CLI/TUI/Calamares або частиною одного з їхніх UX? Цей PR не скасовує #10.



## Потрібно від системи

Цей PR не створює production collector/provider і не підключає модуль до production lifecycle. System host має визначити AppId, надати нормалізований `THwSnapshot` через власний `THwProvider`, а перевірені Python-результати передавати як `TInstallerEvidence`. Наявні API системи достатні; нових API у `vy_wm`/`vy_ctrl`, окремого event loop чи writer-операцій не потрібно.

### Контракт production host/lifecycle

`TInstallerShellSession` та переданий `THwProvider` належать system-owned host-у. Адреса session має бути стабільною, доки вікно `Wm` зберігає адресу `@Session.Dialog`. Підключення host-а очікує таку послідовність:

1. Створити session через `InstallerShellInit(Session, Evidence)`, задати provider через `InstallerShellSetHardwareFromProvider`, отримати `AppId` від реєстру системних програм і під'єднати модуль через `InstallerShellAttach(Wm, Session, AppId, Damage)`.
2. Для апаратного знімка й результату backend-оцінки викликати `InstallerShellUpdateHardware` / `InstallerShellSetEvidence`, а після оновлення стану вікна — `InstallerShellRefresh`.
3. Єдиний цикл подій залишається у «Вишні»: host забирає пару `App, Cmd` через `WmTakeAppCmd(var Wm: TWm; out App, Cmd: LongInt): Boolean` і передає її в `InstallerShellDispatchAppCommand(Wm, Session, App, Cmd, Damage)`. Інсталятор не опитує й не споживає глобальну чергу самостійно.
4. Після обробки події діалогу host викликає `InstallerShellConsumeDialogResult`; далі окремо забирає одноразові запити `InstallerShellTakePreviewRequest` / `InstallerShellTakeJournalRequest` і передає їх системі перевірки лише для читання.
5. Під час закриття системне вікно від'єднується через `InstallerShellDetach`; host звільняє власні session/provider лише після від'єднання вікна.

Це контракт очікуваного підключення, а не твердження, що production host уже його виконує. Власнику системи треба вказати чинний модуль/точку lifecycle, де буде створено session, визначено AppId/provider і викликано ці функції. PR не додає альтернативного event loop чи окремого драйвера.


### Наявні сигнатури (перевірено в feat/fpc-trunk)

| Потреба | Модуль | Сигнатура |
|---|---|---|
| елементи керування | `vy_ctrl` | `DlgInit`, `DlgLabel`, `DlgButton`, `DlgCheck`, `DlgField`, `DlgList`, `DlgListAdd`, `DlgListSel`, `DlgFieldText`, `DlgTakeResult` |
| вікно під діалог | `vy_wm` | `WmAddDialog(Wm, X, Y, W, H, @Dlg, Title, AppId)` |
| меню програми | `vy_wm` | `WmAppSetName`, `WmAppSetMenuName`, `WmAppAddItem` (команди ≥ `CmdAppBase`) |
| черга команд | `vy_wm` | `WmPostAppCmd`, `WmTakeAppCmd` |

**Ліміти:** до 16 елементів на діалог; до 16 рядків списку по 47 байт.
Список дисків показується сторінками по 14 рядків. Host опитує вибраний індекс через `InstallerShellSelectedDiskIndex` і передає його системі перевірки; лише повернена системою перевірки target identity разом зі збігом вибраного диска дозволяє перейти далі. Недоступна дія не додається як активна кнопка, а причина відображається в діалозі й коротко — у Hint глобального меню.

Глобальні скорочення визначає система за ADR 0013 та
[docs/UI-SHORTCUTS.md](UI-SHORTCUTS.md); інсталятор не призначає власних.
