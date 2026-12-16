# Інсталятор WSM як системний модуль «Вишня»

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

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
| vy_install_app | точка входу: створює THostHwProvider і передає знімок у модель |
| vy_hw_sysfs | **host-адаптер**: читає `/proc`, `/sys`, `/run/wsm/hwcheck.json` (`FileExists`, `TFileStream`, `FindFirst`) |
| vy_hw_report | **host-адаптер**: розбирає звіт через `fpjson`/`jsonparser` |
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

Це послідовність інтерфейсу, а не окремий процес системи перевірки. На кожному кроці InstallerBuildStep отримує THwSnapshot і вже перевірений TInstallerEvidence; FPC не виводить статус із відсутніх даних і не підтверджує функціональність обладнання.

| Крок | Команди глобального меню | Обладнання / контекст | Доказ і gate |
| --- | --- | --- | --- |
| **Обладнання** | Далі, Скасувати, Попередній перегляд, Журнал | звіт wsm-hwcheck, його ідентифікатор і версія схеми | лише наявний і свіжий звіт дозволяє відкрити крок профілю |
| **Профіль** | Назад, Далі лише з доказами, Скасувати, Попередній перегляд, Журнал | ідентифікатор профілю, стан і джерело пакета доказів, деталі зіставлення, обмеження й неоцінені властивості | модуль Python підтверджує валідний wsm-profile-evidence/2 і точний збіг із поточним звітом; інакше «Далі» вимкнено з причиною |
| **Ціль (диск)** | Назад, Далі лише після перевірки, Скасувати, Попередній перегляд, Журнал | список дисків, сторінка, обраний індекс, модель і стан ідентичності; приватні серійні значення не показуються | обраний індекс має посилатися на незнімний диск із оціненою збіжною ідентичністю, а disk_identity.py — повернути підтвердження; «не оцінено» не є збігом |
| **Розмітка (перегляд)** | Назад, Далі лише за наявності плану, Скасувати, Попередній перегляд, Журнал | переданий план як дані, його відбиток, кількість обмежень і неоцінених властивостей | partition.py/plan.py передає перевірений план; відсутній план або відбиток вимикає «Далі» |
| **Згода (перегляд)** | Назад, Далі лише за наявності всіх даних, Скасувати, Попередній перегляд, Журнал | відбиток плану, індекс і призначення кроку, відбиток кроку згоди | consent.py передає вже сформовані дані; FPC лише показує їх, не створює та не схвалює згоду |
| **Підсумок** | Назад (Esc теж «Назад»), Попередній перегляд, Журнал. **Скасувати вимкнено** | короткий підсумок звіту, профілю, відбитків плану/згоди та трьох категорій доказу | останній крок лише для читання; APPLY, форматування, розмітка й `guix system init` не існують у цьому модулі |

### Покриття звіту wsm-hwcheck v0.3 та межа поточного знімка

Схема звіту 1.1.0 містить більше даних, ніж поточний тип `THwSnapshot`. Це важлива межа цього першого UI-зрізу, а не твердження, що збирач не отримав таких даних.

Нинішній `THwSnapshot` і екран показують: стан/ID/версію схеми звіту, джерело звіту, модель CPU, обсяг пам'яті, режим firmware, список дисків, вибраний індекс ідентифікації, slug/джерело профілю, збіг профілю, відомі обмеження та неоцінені властивості профілю.

У контракті HWCHECK 1.1.0 також є такі поля, які поточний `THwSnapshot` ще не моделює та UI не показує:

| Поля звіту | Спостереження | Стан у цьому UI-зрізі |
| --- | --- | --- |
| `environment.platform.*`, `environment.boot_mode_evidence` | виробник/модель системи й плати, BIOS vendor/version/date/release, джерело визначення режиму завантаження | не передається в `THwSnapshot`; не відображається |
| `devices[].cpu.*` | family, model number, stepping, microcode, logical processors та `unavailable` | не передається; крім загальної моделі CPU, не відображається |
| `devices[].identity`, `devices[].driver`, `devices[].firmware` | PCI identity, прив'язка драйвера, статус runtime firmware та їхні джерела | не передається як перелік пристроїв; не відображається |
| `devices[].gpu.*` | boot VGA, DRM cards, PCIe link та `unavailable` | не передається; не відображається |
| `devices[].network.*` | стан мережевого пристрою, інтерфейси та `unavailable` | не передається; не відображається |
| `devices[].storage.*` | capacity, розміри секторів, rotational/removable/read-only, transport, partitions та `unavailable` | UI показує окремий список дисків із базовими полями; повна топологія не передається |

Відсутність цих полів у Pascal-знімку **не** означає `not-detected`, `unsupported` або `pass` у вихідному звіті. FPC не читає JSON і не має права реконструювати ці факти з назв пристроїв чи інших непрямих ознак.

**Потрібне рішення власника системи для наступного зрізу:** чи затверджується цей обмежений набір як тимчасовий UI scope, чи system host має передавати нормалізовані типізовані записи platform/device (разом із явними `unavailable`) через розширений `THwSnapshot`? Будь-яке розширення має відповідати опублікованій схемі й provenance; Pascal-модуль не додає JSON parser, collector або адаптер. Це питання зафіксоване також у коментарі PR #980.

Кроки виконання й післяінсталяційна перевірка **не активуються** цією FPC-моделлю: чинний executor.py підтримує лише режим попереднього перегляду, тому UI не може створити вигаданий «успіх» без фактично виконаного процесу системи перевірки.

### Суміжний preview-підкрок «Екран» — ADR 0018

Системний UI-агент запропонував **необов'язковий preview-підкрок після вибору профілю**. Це не сьомий safety gate і не частина перевірки disk identity, partition plan чи згоди. Остаточне затвердження форми лишається за власником. Шість основних кроків і preview-only межа не змінюються.

Контракт значень у `vy_screen` / ADR 0018:
- `screen.canvas`: ціле значення `0..2` — 480×270, 960×540 або 1920×1080;
- `screen.scale`: ціле значення `0..4` — `0` означає «Авто», `1..4` — примусовий цілий масштаб.

**Дані на вході від system-owned host:** фізичні розміри framebuffer `TFbInfo.Width` і `TFbInfo.Height`, передані двома числами. Інсталятор не відкриває фреймбуфер; `TWm.ScreenW/ScreenH` — розміри логічного полотна оболонки, їх не можна видавати за фізичні розміри дисплея.

**Дані на виході:** одне значення `TScreenCfg` з `vy_screen` (`Canvas` 0..2, `ScaleSel` 0..4). Можливі значення та перевірка вміщення беруться лише з чистих `ScreenFitScale` і `ScreenEffectiveScale`; власна таблиця розмірів або інший валідатор не створюються. Якщо host не передав розміри framebuffer, підкрок недоступний з причиною «не оцінено», а не вдає, що виміряв екран.

**Пропуск:** `ScreenCfgDefault` залишає типовий вибір збірки (за звичайної конфігурації 960×540 та «Авто»). Пропуск не створює файл налаштувань і не змінює поточну оболонку.

**Попередній перегляд запису:** `SettingsSerialize(Cfg)` з `vy_settings` дає точний текст для цільового `/var/lib/vyshnia/settings.conf` з ключами `screen.canvas` та `screen.scale`. Інсталятор лише показує/повертає цей текст як дані плану. Він **не викликає** `SettingsSave`, не пише файл і не змінює глобальний `ScreenCfg`. Фактичний запис, якщо його затвердять у майбутньому, лишається дією виконавця в цільовому корені та підпадає під той самий майбутній preview/consent контракт.

Не змішуйте цей підкрок із системною сторінкою «Екран»: вона змінює живу оболонку й має 10-секундний відкат, тоді як інсталятор лише готує конфігурацію для нової системи.


## 3. Hardware evidence: чотири окремі перевірки

1. **Наявність і свіжість звіту.** wsm-hwcheck надає звіт про перелік обладнання; наявність пристрою або прив'язаного driver-а не є функціональним тестом. Застарілий або відсутній звіт не дозволяє перейти до профілю/цілі.
2. **Перевірка пакета доказів.** wsm_install/profile.py — єдиний валідатор wsm-profile-evidence/2, перевіряє джерело профілю, evidence.json, відбитки артефактів та function-test logs.
3. **Збіг профілю зі звітом.** wsm_install/profile_match.py розрізняє matched, ambiguous, skipped; лише один strict match придатний для поточної машини. Валідність пакета доказів **не доводить** його збігу з поточним звітом про обладнання.
4. **Target identity captured.** disk_identity.py перевіряє саме обраний індекс із THwSnapshot; диски з `IdentityEvaluated=False`, без точного збігу або з removable=true не проходять. Повторна ідентифікація перед майбутньою руйнівною фазою не замінюється FPC state.

У view окремо показуються три категорії: **підтверджено**, **відомі обмеження**, **не оцінювалося**. Вони не зводяться до одного «балла сумісності».

### Межа покриття апаратного знімка

Поточний `THwSnapshot` і перший екран — це **мінімальний inventory-зріз, а не повне подання звіту wsm-hwcheck v0.3 / hardware-report 1.1.0**. Наразі знімок передає report ID/schema/source, CPU model, RAM, boot mode (поле `Firmware` тут означає саме UEFI/BIOS), диски, selected disk і profile verdict. Він ще не моделює й не показує повний вміст `environment.platform` та `devices[]`.

Зокрема, поза поточним FPC snapshot лишаються такі поля вже опублікованої схеми:

| Поля report 1.1.0 | Що ще не представлено в THwSnapshot |
| --- | --- |
| `environment.architecture`, `kernel_release`, `kernel_version`, `virtualization`, `boot_mode_evidence`, `platform.*` (DMI/BIOS) | Платформа, материнська плата, BIOS version/date/release та походження визначення режиму завантаження |
| `devices[].cpu` | CPU family/model number, stepping, microcode, logical processors і `unavailable` |
| `devices[].identity`, `driver` | PCI vendor/device/subsystem IDs, class/modalias, виробник/модель, шлях спостереження та стан прив'язки драйвера |
| `devices[].gpu` | boot VGA, DRM nodes, PCIe link speed/width |
| `devices[].network` | NIC interfaces, carrier, operstate, duplex, speed і MTU |
| `devices[].storage` | логічний/фізичний сектор, rotational, read-only, transport, partition facts та `unavailable` |
| `devices[].firmware`, `functional_tests`, `evidence` | runtime firmware requirement/status, окремі функціональні результати та provenance кожного факту |

Це відома прогалина реалізації, а не висновок про відсутність такого обладнання чи успішне проходження його перевірки. Знімок не повинен синтезувати значення для пропущених полів: `unavailable`, порожнє значення або непідтримана schema revision лишаються «не оцінено»/недоступно з поясненням. Інвентаризаційні факти не стають `passed`.

**Потрібне рішення власника перед розширенням FPC-моделі:** затвердити типізоване відображення цих полів (platform, CPU facts, PCI identity/driver, GPU, network, storage, firmware, functional tests і evidence provenance) у `THwSnapshot` / `THwDevice`, включно з тим, як показувати масиви понад ліміти одного діалогу. Паскаль лише показуватиме готові нормалізовані дані; валідація schema/evidence лишається у Python. До такого рішення поточна модель не заявляє повного покриття звіту hardware-report 1.1.0.

### Що відбувається без доказів

- Немає звіту або він застарів: «Далі» вимкнено, причина видима; обладнання лишається «не оцінено».
- Профіль відсутній, без пакета доказів, невалідний, не збігається або має неоднозначний збіг: можна побачити звіт і причину, але «Далі» на кроці профілю вимкнено; до згоди перейти неможливо.
- Навіть за валідного bundle, єдиного match та вибраної target identity модель залишається лише попередній перегляд — це обмеження чинного executor, а не статус hardware evidence.

У profiles/hardware/ на момент перевірки є шаблони/документація; підтверджених пакетів доказів функціональності, перевірених на нативному Linux, для приймальної перевірки цього PR не виявлено. Синтетичні сценарії відтворення не є доказами реального обладнання.

## 4. Безпека й межі системи перевірки

FPC-**модель і подання** (`vy_install`, `vy_install_view`, `vy_install_dlg`) не читають evidence.json/JSON Schema, не відкриває block devices, не запускає shell/процеси, не обчислює plan або step digest, не записує журнал і не має APPLY.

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
- ui/tests/vy_install_hw_selftest.lpr виконує runtime-перевірки чотирьох синтетичних машин, звіряє ідентифікатор звіту/schema/profile slug/selected disk index у докази системи перевірки та перевіряє причини блокування. Runner запускається через `make selftest`, UI core workflow, FPC 3.2.2 і pinned FPC 3.3.1 acceptance.
- ui/src/vy_install_shell.pas має InstallerShellSelfTest: системний менеджер вікон, глобальне меню програми, черга команд, однаковий dispatch для меню/кнопки, лише читання preview/journal request та окремий gate для «Далі».
- ui/src/vy_install_selftest.lpr підтримує --selftest і `--replay` з вбудованими сценаріями `no-profile`, `verified-profile`, `no-report`, `disk-mismatch`. Сценарії зберігаються в коді; runner не читає fixture-файлів, не відкриває диски й не пише backend journal.
- Еталонний кадр: `InstallerGoldenFrameFingerprint = 492E9C17` для поточного WSM системного view. Це фактичний fingerprint, який повертає системний самотест на актуальному `main`; self-test порівнює повний кадр із golden та окремо перевіряє побітову рівність часткового й повного перемалювання. Зміна golden не замінює функціональні самотести: керування контролами, фокус, клавіші та рівність partial/full мають залишатися зеленими.

### Команди

    cd ui
    make selftest
    make installer-selftest-331 FPC_TRUNK=/absolute/path/to/fpc-3.3.1

`make selftest` використовує доступний FPC системної оболонки та запускає модельний, діалоговий, апаратний і shell self-tests.

**`installer-selftest-331` не існує.** Станом на 2026-12-15 цілі немає ні в `ui/Makefile`, ні в жодному workflow, і окремого job-а, який будував би pinned `fpc-trunk` і запускав її, теж немає. Описаний нижче задум лишається нереалізованим — не запускайте цю команду, вона впаде.

Задум, коли його буде зроблено: target вимагає точний `FPC_TRUNK -iV = 3.3.1`, збирає `vyshnia_m0.lpr`, installer runner і self-test у окремий каталог `build/fpc-331` (щоб не змішувати PPU різних компіляторів), потім запускає UI, installer self-test та чотири in-memory replay-сценарії. Результат для поточного HEAD треба брати лише з exact-head job; наявність target у Makefile не є доказом компіляції. QEMU acceptance та фізичне обладнання — окремі, ще не виконані рівні.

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
