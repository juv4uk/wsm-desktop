# Контракт передавання: апаратний preflight -> план -> системний backend

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХ╤В / LEGACY - стан 2026-12-17.** Цей документ опису╓ попередню Guix System/Linux-libre, Python та/або Calamares/CLI/TUI л╕н╕ю. Ц╕ backend-и, runtime й frontend-и не ╓ активним продуктом, build path, package manager або required CI. Увесь текст нижче, включно з╕ статусами, командами, тестами й вимогами, збережено для ╕стор╕╖ та provenance; в╕н не ╓ чинною специф╕кац╕╓ю й не повинен виконуватися чи в╕дновлюватися.
>
> **Актуальна межа:** user-facing ╕нсталятор - в╕кна FPC "Вишн╕"; нин╕ це read-only preview без повного production lifecycle та без destructive APPLY на ф╕зичн╕ диски. Див. [INSTALLER-UI.md](INSTALLER-UI.md) та наступн╕ кроки [#1651-#1655](https://github.com/juv4uk/wsm-desktop/issues/1651). Не плутати ц╕ ╕сторичн╕ вимоги з чинною реал╕зац╕╓ю.


- Арх╕вний статус: **superseded / design-only** - Guix v0.1 був лише read-only прототипом попередньо╖ л╕н╕╖; не ╓ активним backend
- Дата: 2026-11-25
- Основне завдання: [#12](https://github.com/juv4uk/wsm-desktop/issues/12)
- Батьк╕вський напрям: [#10 - hardware-first installer](https://github.com/juv4uk/wsm-desktop/issues/10)
- Вх╕дн╕ контракти: [#5 - hardware evidence report](https://github.com/juv4uk/wsm-desktop/issues/5), [#6 - wsm-hwcheck](https://github.com/juv4uk/wsm-desktop/issues/6)
- Меж╕ ╕нтеграц╕╖: [#7 - preflight integration](https://github.com/juv4uk/wsm-desktop/issues/7), [#13 - read-only installer prototype](https://github.com/juv4uk/wsm-desktop/issues/13)
- Арх╕тектурне правило: [ADR 0004](decisions/0004-nix-guix-backend-strategy.md)

## 1. Призначення та меж╕

Цей документ визнача╓ контракт м╕ж трьома незалежними частинами WSM:

1. **Hardware collector** спостер╕га╓ обладнання та форму╓ верс╕йований зв╕т.
2. **Installer frontend** перев╕ря╓ зв╕т, поясню╓ користувачев╕ стан пристро╖в ╕ форму╓ план ╕нсталяц╕╖.
3. **Р╕вно один native backend** перев╕ря╓ та викону╓ п╕дтверджений план в╕дпов╕дно до власно╖ модел╕ системи.

Контракт не обира╓ installer frontend (Calamares, власний GUI або TUI): це окреме р╕шення #10. Системний backend першого preview уже визначений ADR 0004 - GNU Guix System; Nix/NixOS в╕дкладено. Документ не ╓ кодом ╕нсталятора й не дозволя╓ запис на диск. Прототип #13 ма╓ залишатися read-only та завершуватися створенням diagnostic-only draft plan.

**Базовий принцип:** WSM не перепису╓ системн╕ пакетн╕ менеджери, драйверн╕ бази або механ╕зми розгортання. В╕н повторно використову╓ upstream-╕нструменти, нормал╕зу╓ докази й переда╓ п╕дтриманий нам╕р користувача штатному backend-у.

## 1.1 Вза╓мод╕я з╕ штатним ╕нсталятором GNU Guix

WSM не повинен плутати три р╕зн╕ реч╕:

- **GNU Guix System guided installer** - ╕нсталяц╕йне середовище Guix ╕з д╕алоговим текстовим ╕нтерфейсом. У дов╕днику Guix його ╕сторично названо *graphical installer*, але опис прямо визнача╓ його як text-based UI. В╕н веде користувача через мережу, розм╕тку, обл╕ков╕ записи та генерац╕ю конф╕гурац╕╖.
- **`guix system init`** - штатна операц╕я розгортання конф╕гурац╕╖ Guix System на п╕дготовлену ц╕ль. Вона належить ╓диному Guix backend-у, а не QML frontend-у.
- **`guix-install.sh`** - окремий shell-╕нсталятор Guix як пакетного менеджера на вже встановлен╕й GNU/Linux систем╕. Це не механ╕зм створення WSM System ISO ╕ не точка ╕нтеграц╕╖ нашого desktop installer-а.

### Поточне р╕шення WSM

**Не форкати `gnu/installer` ╕ не зам╕нювати upstream Newt UI у першому WSM milestone.** Документований ╕нтерфейс Guix ╓ д╕алоговим TUI; оф╕ц╕йний user-facing контракт не опису╓ вбудовуваний Qt/QML plugin API. П╕дтримка власного довготривалого fork-а створила б зайву в╕дпов╕дальн╕сть за partitioning, filesystem, account provisioning ╕ bootloader flow - саме т╕ операц╕╖, якими ма╓ волод╕ти один Guix backend.

WSM збер╕га╓ власний hardware-first frontend та межу `preflight -> typed plan -> Guix backend`:

1. WSM збира╓ й перев╕ря╓ hardware evidence до показу плану.
2. Frontend створю╓ typed, reviewable plan ╕ декларац╕ю `operating-system`; текстов╕ поля н╕коли не стають shell-командами.
3. Guix залиша╓ться ╓диним власником system configuration, filesystem deployment, users/services та bootloader.
4. Будь-який майбутн╕й запуск системно╖ операц╕╖ ма╓ окремо пройти security gate, QEMU integration та явне п╕дтвердження; поточний GUI preview не виклика╓ `guix system init` ╕ не зм╕ню╓ диски.

### Коли виправлення upstream Guix справд╕ потр╕бне

Патчити Guix можна лише п╕сля в╕дтворюваного дефекту або в╕дсутнього нейтрального extension point, який неможливо реал╕зувати в WSM adapter-╕. Такий патч повинен бути м╕н╕мальним, прив'язаним до точного pinned Guix commit, мати upstream-тести та бути поданий upstream; WSM не повинен тихо п╕дтримувати приватний diverged fork. Потенц╕йна upstream-робота - generic machine-readable hardware/evidence handoff або ч╕ткий installer integration hook, але це **досл╕дницька г╕потеза, не наявний API ╕ не дозв╕л зм╕нювати диски**.

Поточн╕ reference-и: [GNU Guix - Guided Graphical Installation](https://guix.gnu.org/manual/en/html_node/Guided-Graphical-Installation.html), [Invoking `guix system`](https://guix.gnu.org/manual/en/html_node/Invoking-guix-system.html) ╕ [GNU Guix - Installation](https://guix.gnu.org/manual/en/html_node/Installation.html).

## 1.2 Перев╕рена поверхня Guix 1.5.0: installer command не ╓ embedding API

У Guix 1.5.0 ╓ штатний guided installer action:

```sh
guix system installer --dry-run
```

Reference manual прямо наводить цей виклик для тестування installer ╕з уже запущеного Guix System. Без `--dry-run` installer потр╕бно запускати в╕д root; manual окремо попереджа╓ про ризик втрати даних або непрацездатно╖ системи. Тому для WSM це лише QEMU/throwaway-environment досл╕дження, не команда з frontend ╕ не локальний preflight на H170.

У Guix 1.5.0 також додано `guix-system-installer` executable до installation system profile, щоб користувач╕ headless console могли запустити upstream guided UI. Це launcher того самого upstream installer, а не machine-readable API для передавання зовн╕шнього typed plan.

Джерела:

- [GNU Guix 1.5.0 - Invoking `guix system`](https://guix.gnu.org/manual/1.5.0/en/html_node/Invoking-guix-system.html)
- [GNU Guix 1.5.0 - stable release announcement and installer ISO](https://lists.gnu.org/archive/html/info-gnu/2026-01/msg00004.html)
- [Upstream change adding `guix-system-installer` to the installation profile](https://www.mail-archive.com/guix-commits%40gnu.org/msg321617.html)

**Що це означа╓ для WSM:**

1. Не форкати `gnu/installer` лише заради власного Qt/QML frontend. Upstream installer ма╓ власний д╕алоговий UX, але перев╕рен╕ матер╕али не описують стаб╕льний API для injection нашого hardware evidence та typed plan.
2. Зберегти WSM frontend як owner hardware preflight ╕ typed, reviewable plan. Guix лиша╓ться ╓диним власником системно╖ конф╕гурац╕╖ та deployment.
3. Пор╕внювати два п╕дтримуван╕ шляхи лише в ╕зольованому QEMU dry-run: upstream `guix system installer --dry-run` як окремий guided UX та WSM-generated `operating-system` + `guix system init` як backend handoff. Не запускати жоден ╕з них на реальному диску.
4. До upstream patch повертатися лише тод╕, коли QEMU-прототип покаже конкретну в╕дсутню нейтральну точку ╕нтеграц╕╖, яку неможливо реал╕зувати у WSM adapter. Будь-який патч ма╓ бути м╕н╕мальним, pinned до exact Guix commit, протестованим ╕ поданим upstream; приватний diverged fork не п╕дтримувати.

Цей розд╕л уточню╓ р╕шення 1.1 для Guix 1.5.0. В╕н не зм╕ню╓ backend execution policy, не дода╓ spawn до installer frontend, не вмика╓ APPLY ╕ не ╓ дозволом запускати реальну ╕нсталяц╕ю.

## 2. Вх╕дний контракт: hardware evidence report

Джерело - верс╕йований JSON-зв╕т ╕з #5, який створю╓ collector ╕з #6.

Поточний прототип #6 ма╓ такий CLI-контракт:

- `python3 -m wsm_hwcheck` - JSON у stdout;
- `python3 -m wsm_hwcheck --output PATH` - локальний JSON-файл;
- `--version` - верс╕я collector;
- за в╕дсутност╕ параметр╕в тестових корен╕в читаються лише системн╕ `/sys` та `/proc`.

╤нсталятор може приймати готовий зв╕т через `--report PATH` або запускати collector як окремий процес ╕ захопити stdout. У першому прототип╕ бажано використовувати явний файл у тимчасовому каталоз╕ live-сес╕╖: це да╓ змогу перев╕рити, показати й повторно прочитати той самий snapshot. Сам факт створення локального тимчасового зв╕ту не ╓ дозволом зм╕нювати ц╕льовий диск.

### 2.1 Перев╕рки зв╕ту

Перед використанням installer повинен:

1. Переконатися, що JSON чита╓ться повн╕стю й в╕дпов╕да╓ оч╕куваному типу даних.
2. Перев╕рити `schema_version` та вал╕довувати документ в╕дпов╕дною локальною верс╕╓ю JSON Schema.
3. Переконатися, що `report_id`, `collected_at`, `environment`, `collectors`, `devices` ╕ `privacy` присутн╕.
4. В╕дхилити неп╕дтримувану major-верс╕ю з пов╕домленням, що саме несум╕сне. Не намагатися "вгадати" семантику ново╖ схеми.
5. Перев╕рити architecture, kernel release, boot mode та `collected_at` проти поточного середовища. Для schema v1.0.0 це лише перев╕рка узгодженост╕ середовища й грубо╖ часово╖ давност╕: схема не м╕стить boot-session identity або monotonic collection time, тому ц╕ поля **не доводять**, що зв╕т створено в поточному boot session.
6. Якщо сценар╕й або пол╕тика п╕дтвердження вимага╓ доказу т╕╓╖ само╖ live-сес╕╖, а такий доказ в╕дсутн╕й у вибран╕й верс╕╖ схеми, позначити freshness як `unverifiable`, запросити новий зб╕р або окрему верс╕оновану freshness envelope. Не перетворювати `collected_at` чи зб╕г kernel/architecture/boot mode на доказ поточно╖ boot-сес╕╖.
7. Зберегти provenance кожного використаного факту: джерело, верс╕ю ╕нструмента, час, confidence та evidence kind.

Нев╕доме значення залиша╓ться `unknown`; в╕дсутн╕сть optional-╕нструмента не перетворю╓ться на `failed` чи `unsupported`. В╕дсутн╕сть пристрою у зв╕т╕ не завжди означа╓, що ф╕зичного пристрою нема╓.

### 2.2 Заборонен╕ припущення

- `discovered` не означа╓, що пристр╕й працездатний.
- `driver.status = bound` не доводить функц╕ональну працездатн╕сть.
- Наявний файл firmware не доводить, що ядро завантажило саме його.
- Наявн╕сть пакета в ╕ндекс╕ не доводить, що в╕н доступний у вибран╕й рев╕з╕╖ каналу або вже присутн╕й у live image.
- Зовн╕шн╕й запис для схожо╖ модел╕ не ╓ п╕дтвердженням для конкретно╖ рев╕з╕╖ плати, ядра та шляху п╕дключення.
- В╕дсутн╕сть запису в зовн╕шн╕й баз╕ не ╓ доказом несум╕сност╕.

### 2.3 Не згортати ф╕зичну тополог╕ю пристро╖в

Frontend збер╕га╓ р╕зницю м╕ж ф╕зичним пристро╓м, його функц╕ональними ╕нтерфейсами та п╕дключеними до нього шляхами:

- USB composite device може мати к╕лька ╕нтерфейс╕в ╕з р╕зними class/subclass/protocol та р╕зними driver bindings. Не класиф╕кувати весь пристр╕й за одним `bDeviceClass`, якщо функц╕╖ описан╕ на interface nodes.
- GPU, DRM connector ╕ ф╕зичний monitor - р╕зн╕ сутност╕. Один GPU може мати к╕лька connector-╕в; мон╕тор не можна визначати лише за назвою connector-а.
- Коли report/schema нада╓ явн╕ relationship IDs, installer показу╓ ц╕ зв'язки. Коли зв'язок не з╕браний або не представлений поточною верс╕╓ю схеми, в╕н залиша╓ться unknown; frontend не виводить його лише з под╕бних назв чи порядку пристро╖в.
- Inventory observation (наприклад, `connector status = connected`) не ╓ усп╕шним functional test. `functional_tests.status = passed` зарезервований для конкретно╖ функц╕╖ з описаним методом та результатом; сам факт читання sysfs належить до inventory/evidence.

Це правило ма╓ д╕яти нав╕ть тод╕, коли початкова схема ще не п╕дтриму╓ повну тополог╕ю. В╕дсутн╕сть relationship field означа╓, що зв'язок нев╕домий, а не що пристро╖ не пов'язан╕. Будь-яке додавання пол╕в для device/interface/connector relationships робиться в межах #5 ╕з верс╕онуванням схеми, а не локальним розширенням installer-а.

### 2.4 Меж╕ поточного collector-а

Поточний `wsm-hwcheck` v0.1.0 ╕з #6 ╓ **inventory-only** реал╕зац╕╓ю: в╕н чита╓ локальн╕ `/sys` ╕ `/proc`, але не викону╓ функц╕ональних тест╕в ╕ ще не збира╓ повн╕ driver/runtime-firmware докази. Тому installer не ма╓ п╕двищувати в╕дсутн╕ дан╕ до позитивних або негативних висновк╕в:

- Якщо поле драйвера присутн╓ у зв╕т╕ як безпосередн╓ sysfs binding, показати саме binding observation; якщо collector його не з╕брав, показати `unknown` або `not-collected`.
- Runtime firmware `loaded`, `missing` чи `load-error` не можна виводити лише з наявност╕ файлу firmware або з PCI/USB enumeration. До появи перев╕реного kernel-log/runtime collector-а цей стан залиша╓ться `unknown`.
- Функц╕ональний статус `passed` не можна генерувати на основ╕ inventory. Installer показу╓ `not-run` для тест╕в, як╕ фактично не запускалися.
- USB interface-level driver binding, GPU->DRM connector, connector->monitor та ╕нш╕ зв'язки, яких нема╓ у v1 report, залишаються unknown до верс╕йованого розширення в #18/#5.

Ц╕ обмеження - властив╕сть поточного джерела даних, а не недол╕к, який frontend може "виправити" евристикою.

## 3. Оц╕нка готовност╕: результат по пристроях, не загальний бал

Installer форму╓ пох╕дну оц╕нку для кожного критичного пристрою, збер╕гаючи ориг╕нальний evidence report незм╕нним.

Рекомендован╕ стани ╕нтерфейсу:

| Стан | Значення | Типова повед╕нка |
| --- | --- | --- |
| `ready-tested` | потр╕бна функц╕я пройшла прямо задокументований тест | показати тест, дату та джерело |
| `ready-detected` | пристр╕й виявлений, шлях/драйвер видимий, але повний тест не виконаний | попередження без твердження про повну п╕дтримку |
| `warning` | ╓ в╕домий дефект, firmware issue або обмеження, але безпечний альтернативний шлях можливий | пояснити насл╕док ╕ альтернативу |
| `unknown` | доказ╕в недостатньо або джерело недоступне | не прир╕внювати до помилки; дати ручний шлях перев╕рки |
| `blocked` | п╕дтверджено умову, за яко╖ продовження небезпечне або техн╕чно неможливе | не дозволяти перейти до плану без усунення причини |

Р╕шення прийма╓ться окремо для фактичних вимог обраного сценар╕ю. Наприклад, Wi-Fi, що не перев╕рений, не повинен автоматично блокувати встановлення, якщо ╓ перев╕рений Ethernet або offline path. Нев╕домий стан audio або Bluetooth не повинен блокувати ╕нсталяц╕ю системи. Натом╕сть в╕дсутн╕сть доступного ц╕льового диска, ненад╕йний storage path або в╕дсутн╕й працездатний input/display path можуть зробити безпечне встановлення неможливим.

**Критичн╕ нев╕дом╕ - сценар╕й-залежн╕.** Нев╕домий стан не блоку╓ ╕нсталяц╕ю сам по соб╕, але якщо нев╕дом╕сть стосу╓ться обов'язково╖ передумови саме обраного сценар╕ю, installer не створю╓ executable disk plan, доки користувач не вибере перев╕рену альтернативу або не з'явиться потр╕бний доказ. Наприклад, ╕нтерактивний сценар╕й потребу╓ принаймн╕ одного придатного шляху введення та в╕дображення; мережевий сценар╕й потребу╓ п╕дтвердженого мережевого шляху; offline-сценар╕й може продовжитися без Wi-Fi. Для storage target неоднозначна ╕дентиф╕кац╕я завжди ╓ hard stop. Draft diagnostic summary дозволений, але не повинен виглядати як план, готовий до п╕дтвердження.

Hard-stop ма╓ м╕стити стаб╕льний reason code, конкретний пристр╕й/факт, evidence reference та зрозум╕ле пояснення. Заборонено створювати один сумарний "compatibility score", який прихову╓ причину р╕шення.

## 4. План ╕нсталяц╕╖: поточний CLI v0.1 та ц╕льовий handoff-контракт

Installer не зм╕ню╓ та не допису╓ hardware report. В╕н створю╓ окремий reviewable install plan, який опису╓ **нам╕р користувача**, обраний backend ╕ майбутн╕ д╕╖.

**Важливо розр╕зняти реал╕зований JSON v0.1 та майбутню лог╕чну модель.** Поточний CLI з #19 форму╓ т╕льки diagnostic-only dry-run plan. Таблиця ц╕льових пол╕в нижче опису╓ напрям подальшого контракту; вона **не** ╓ JSON shape, який уже поверта╓ CLI v0.1. Реал╕зована структура наведена окремо в п.4.1.

| Поле | Вимога |
| --- | --- |
| `plan_version` | Верс╕я контракту install plan |
| `plan_id` | Випадковий ╕дентиф╕катор цього плану, не host ID |
| `created_at` | Час формування плану |
| `source_report` | `schema_version`, `report_id`, SHA-256 точних байт╕в зв╕ту |
| `backend.id` | Для першого preview - лише `guix-system`; майбутн╓ розширення потребуватиме окремо╖ верс╕╖ контракту й р╕шення за ADR 0004 |
| `backend.revision` | Точна рев╕з╕я канал╕в/inputs або явне `unlocked` для суто експериментального dry-run |
| `user_intent` | П╕дтриман╕ locale, timezone, keyboard, profile та ╕нш╕ вибран╕ користувачем параметри |
| `storage` | Явно обраний диск, mount plan, filesystem plan та boot target |
| `hardware_decisions` | Р╕шення користувача щодо попереджень ╕ дозволених альтернатив, прив'язан╕ до evidence refs |
| `software_policy` | Free/Compatibility policy, package sources та пол╕тика firmware |
| `execution.mode` | `dry-run` або `confirmed` |
| `execution.mutations_authorized` | За замовчуванням `false`; ста╓ `true` т╕льки п╕сля окремого п╕дтвердження незм╕нного плану |

### 4.1 Реал╕зований CLI/plan v0.1 (#19)

Поточна read-only реал╕зац╕я прийма╓ вже створений hardware report ╕ не запуска╓ collector самост╕йно:

```sh
python3 -m wsm_install --preflight \
  --report /path/to/report.json \
  --backend guix --dry-run
```

CLI contract v0.1:

- `--preflight` ╕ `--dry-run` обов'язков╕.
- `--report PATH` обов'язковий; CLI не виклика╓ `wsm_hwcheck` ╕ не чита╓ collector stdout напряму.
- `--backend` прийма╓ лише alias `guix`, що в╕добража╓ться на plan ID `guix-system`. Alias `nix` у v0.1 не п╕дтриму╓ться; можливе майбутн╓ розширення не належить до першого preview.
- JSON plan надходить у stdout за замовчуванням; optional file output зада╓ться як `--plan-output PATH`. Опц╕╖ `--output` нема╓.
- `--quiet` приглушу╓ human-readable summary у stderr ╕ не зм╕ню╓ JSON plan.
- `--version` виводить `wsm-install 0.1.0`.
- Exit codes: `0` - зв╕т вал╕дований ╕ план видано; `2` - CLI/input/JSON/schema/output-path error; `3` - critical evidence unresolved, plan не вида╓ться.
- CLI не ма╓ apply/confirm option. Кожен план v0.1 ма╓ `plan_status=diagnostic-only` та `plan_readiness.confirmable=false`; це не executable deployment plan.

Реал╕зований JSON v0.1 м╕стить:

- `plan_version=0.1.0`, `plan_mode=dry-run`, `plan_status=diagnostic-only`;
- `plan_readiness`, зокрема `confirmable=false`, `missing_required_roles`, `role_coverage` та `required_user_actions`;
- `backend.id`;
- `source_report` з schema version, report ID ╕ SHA-256 точних raw bytes;
- `environment`, `device_summary`, `warnings` та `blockers`;
- `execution` booleans: `dry_run`, `plan_confirmable`, `mutations_authorized`, `backend_invoked`, `disk_access_performed`.

Ус╕ v0.1 плани залишаються diagnostic-only, нав╕ть коли blocker list порожн╕й: це не означа╓, що вже реал╕зовано user confirmation, storage/partition plan або backend apply. Поточний CLI не реал╕зу╓ повний target model з п.4: зокрема storage partition plan, selected/pinned backend revision, повний user intent, confirmation token ╕ apply phases ще не ╕снують у його JSON output.

**Окремий acceptance gate Guix adapter-а (майбутн╕й контракт, не CLI v0.1):** щоб CLI handoff м╕г перейти до фази п╕дтвердження, майбутн╕й frontend ма╓ сформувати узгоджений snapshot з `plan_mode=dry-run`, `plan_status=confirmation-ready`, `plan_readiness.confirmable=true`, порожн╕ми `missing_required_roles` ╕ `required_user_actions` та `execution.plan_confirmable=true`. Одночасно `execution.dry_run=true`, `mutations_authorized=false`, `backend_invoked=false` ╕ `disk_access_performed=false`; blockers мають бути порожн╕ми. Backend в╕дхиля╓ будь-яку суперечн╕сть м╕ж цими маркерами. `confirmation-ready` означа╓ лише "можна показати користувачев╕ точн╕ digest-и для окремого п╕дтвердження"; це **не** означа╓, що користувач уже п╕дтвердив план або дозволив мутац╕╖. Наявний CLI v0.1 такого snapshot не створю╓, тому його diagnostic-only JSON завжди в╕дхиля╓ться Guix handoff-ом.

**Coverage marker ╕ verdict - р╕зн╕ поняття.** Якщо report не м╕стить запису потр╕бно╖ capability, CLI може в╕добразити це в `plan_readiness.role_coverage` як `not-collected` ╕ додати warning. Пох╕дний compatibility verdict ц╕╓╖ capability ма╓ залишатися `unknown` ╕з збереженням причини, coverage boundary та provenance; `not-collected` не ╓ verdict, не означа╓ `not-detected` або `not-tested` ╕ не задовольня╓ critical evidence gate. Такий missing-role план залиша╓ться diagnostic-only.

**Freshness у CLI v0.1 не реал╕зована.** CLI перев╕ря╓ schema ╕ запису╓ report timestamp/environment, але не доводить same-boot identity, monotonic collection age або незм╕нн╕сть topology у поточн╕й boot-сес╕╖. Тому зб╕г `collected_at`, architecture та kernel не можна називати перев╕ркою поточно╖ сес╕╖. PR #41 - окремий consumer-side freshness policy prototype; в╕н не ╕нтегрований у CLI та залиша╓ться pending producer/schema approval в╕д #5/#6. До появи узгоджених versioned report fields same-session freshness для confirmation ╓ `unverifiable`.

### 4.2 Канон╕чн╕ digest-и та точн╕ байти

Щоб незалежн╕ frontend/backend реал╕зац╕╖ обчислювали однаков╕ значення:

- `source_report.sha256` - SHA-256 **точних raw bytes** файлу зв╕ту до JSON parsing або будь-якого re-serialization. Не хешувати нормал╕зований JSON зам╕сть початкових байт╕в.
- Для `plan_sha256` спочатку створити весь об'╓кт плану **без поля `plan_sha256`**, сер╕ал╕зувати його як UTF-8 JSON ╕з `ensure_ascii=false`, сортуванням ключ╕в (`sort_keys=true`) ╕ розд╕льниками `(",", ":")` без проб╕л╕в/pretty-print, а пот╕м обчислити SHA-256 цих байт╕в. Лише п╕сля цього додати `plan_sha256` до об'╓кта.
- К╕нцевий newline для файлу/STDOUT не входить до hashed canonical bytes. Порядок пол╕в у вх╕дному report не зм╕ню╓ його raw-byte digest; будь-яка зм╕на байт╕в report створю╓ ╕нший digest.

Це в╕дпов╕да╓ реал╕зац╕╖ прототипу #13: canonical JSON UTF-8, sorted keys, compact separators, digest дода╓ться п╕сля хешування об'╓кта. Не вводити ╕нший canonicalization profile без зм╕ни versioned contract.

Ця таблиця визнача╓ семантику, а не остаточний JSON Schema. Точний versioned plan schema ма╓ бути окремою реал╕зац╕йною зм╕ною п╕сля затвердження контракту.

### 4.3 Посилання на ц╕льовий диск

Ц╕льовий диск не можна обирати за ╕ндексом на кшталт "перший диск" або за ран╕ше збереженим `/dev/sda` без повторно╖ перев╕рки. UI повинен показати користувачев╕ модель, м╕стк╕сть, тип п╕дключення та фактичний target path, доступн╕ у поточн╕й сес╕╖.

План може тримати короткоживучий target reference, але перед першим записом backend зобов'язаний повторно розв'язати його в поточну block-device identity та перев╕рити, що це той самий пристр╕й ╕ що вс╕ partition/mount assumptions залишаються чинними. Якщо в╕дпов╕дн╕сть зм╕нилася - п╕дтвердження плану анулю╓ться.

**Актуальн╕сть hardware report н╕коли не зам╕ню╓ повторну ╕дентиф╕кац╕ю target device.** Безпосередньо перед першою destructive д╕╓ю backend ма╓ незалежно перечитати поточну block-device identity, пор╕вняти ╖╖ з тим target, який користувач явно вибрав ╕ п╕дтвердив, а також повторно перев╕рити partition/mount assumptions. Будь-яка нев╕дпов╕дн╕сть або неоднозначн╕сть анулю╓ confirmation ╕ зупиня╓ apply.

Raw serial, WWN, UUID та ╕нш╕ чутлив╕ ╕дентиф╕катори не додаються до hardware report або загальних лог╕в. Якщо системний backend техн╕чно потребу╓ такого ╕дентиф╕катора для локально╖ операц╕╖, в╕н збер╕га╓ться лише в м╕н╕мальному локальному контекст╕, не експорту╓ться й не потрапля╓ до зв╕т╕в за замовчуванням.

### 4.4 Незм╕нн╕сть п╕сля п╕дтвердження

П╕сля п╕дтвердження плану будь-яка зм╕на backend, target disk, partition map, boot mode, profile, firmware choice або ╕ншого параметра, який вплива╓ на насл╕дки ╕нсталяц╕╖, створю╓ нову верс╕ю плану та вимага╓ нового п╕дтвердження. П╕дтвердження старо╖ верс╕╖ не переноситься автоматично.

## 5. Backend handoff: один власник одн╕╓╖ системи

Backend ╓ ╓диним компонентом, який зна╓, як конкретна система буду╓ться, активу╓ться та встановлю╓ться. Frontend не генеру╓ shell-команди з дов╕льного тексту користувача.

П╕дтримуване значення в контракт╕ v0.1 для першого preview:

- `guix-system` - ╓диний backend першого preview: Guix-native declaration ╕ Guix deployment path.

`nixos` не ╓ допустимим значенням plan v0.1 ╕ не п╕дтриму╓ться поточним installer runtime. Можливий майбутн╕й Nix/NixOS backend потребуватиме окремого р╕шення за ADR 0004, власного deployment implementation ╕ сум╕сного оновлення верс╕╖ handoff contract.

Для одн╕╓╖ ╕нсталяц╕╖ дозволено вибрати **лише один** backend. Перший preview прийма╓ т╕льки `guix-system`. Не можна об'╓днувати `/gnu/store` ╕ `/nix/store`, передавати один ╕ той самий root filesystem двом системним менеджерам, запускати обидва механ╕зми активац╕╖ або дозволяти обом встановлювати bootloader.

Backend contract ма╓ реал╕зувати окрем╕ кроки:

1. **Validate** - read-only перев╕рка плану, сум╕сност╕ backend-а, mount plan, target references, policy та потр╕бних даних.
2. **Realize/build** - побудова або отримання потр╕бного системного closure у межах обраного backend-а, без запису на ц╕льовий диск.
3. **Prepare** - повторна перев╕рка target devices та п╕дготовка точного набору операц╕й. Жодних прихованих side effects.
4. **Apply** - ╓дина контрольована точка, де п╕сля п╕дтвердження починаються операц╕╖ з ц╕льовим диском.
5. **Verify** - перев╕рка результату та формування зв╕ту про те, що фактично в╕дбулося.

Цей контракт не вимага╓ вручну комп╕лювати драйвери, kernel або пакети. Backend використову╓ сво╖ штатн╕ package definitions, дов╕рен╕ канали/inputs ╕ доступн╕ перев╕рен╕ substitutes. Власна зб╕рка пакета - звичайний механ╕зм backend-а, а не ручна процедура для кожного пристрою. WSM не дода╓ нев╕дом╕ binary caches, signing keys, сторонн╕ репозитор╕╖ чи nonfree компоненти автоматично. Якщо потр╕бного пакета нема╓ в обраних джерелах, результатом ╓ зрозум╕ле обмеження/unknown, а не ╕мпров╕зоване завантаження драйвера з випадкового сайту.

### 5.1 Власн╕сть над системними компонентами

У межах конкретного backend-а т╕льки в╕н керу╓:

- root filesystem deployment;
- системними обл╕ковими записами та системними службами;
- bootloader ╕ boot entries у межах його штатно╖ модел╕;
- активац╕╓ю конф╕гурац╕╖ та системними покол╕ннями;
- встановленням package/firmware closure.

Frontend переда╓ параметри й показу╓ план. В╕н не запуска╓ stock bootloader job паралельно з backend-ом ╕ не вважа╓ generic user-creation module зам╕ною декларативних user accounts.

## 6. Порядок виконання та точки безпеки

Стандартна посл╕довн╕сть:

```text
LIVE_BOOT
   |
   v
COLLECT_REPORT (read-only)
   |
   v
VALIDATE_REPORT
   |
   v
ASSESS_CRITICAL_DEVICES
   |
   v
BUILD_DRAFT_PLAN (no target writes)
   |
   v
SHOW_EXACT_PLAN_AND_WARNINGS
   |
   v
USER_CONFIRMATION
   |
   v
BACKEND_VALIDATE (read-only)
   |
   v
BACKEND_REALIZE (no target writes)
   |
   v
REVALIDATE_TARGET_AND_PLAN
   |
   v
BACKEND_APPLY (first target-disk mutation)
   |
   v
BACKEND_VERIFY
```

До переходу в `BACKEND_APPLY` заборонен╕:
- створення/видалення partition table або filesystem на ц╕льовому диску;
- зм╕на mount state ц╕льово╖ системи, яка не ╓ read-only inspection;
- запис у EFI variables або boot entries;
- встановлення bootloader;
- виклик `guix system init`, `nixos-install` або екв╕валентно╖ команди розгортання;
- firmware update, дов╕льне завантаження модул╕в або package installation у host environment.

Temporary files у live environment дозволен╕ лише для зв╕ту, плану та журналу без секрет╕в. Ц╕ файли не можуть непом╕тно збер╕гатися на ц╕льовому диску.

### 6.1 Помилки

- Помилка до `USER_CONFIRMATION` залиша╓ план у draft/invalid стан╕.
- Помилка у `BACKEND_VALIDATE` або `BACKEND_REALIZE` не повинна запускати disk mutation.
- Перед `BACKEND_APPLY` backend повторно перев╕ря╓ target identity та незм╕нн╕сть п╕дтвердженого плану.
- Помилка п╕сля першого запису не прихову╓ться й не запуска╓ сл╕пий "rollback". Backend збер╕га╓ стан операц╕╖, пов╕домля╓, що вже було зм╕нено, ╕ нада╓ безпечну процедуру продовження або в╕дновлення.

## 7. Приватн╕сть та аудит

- Default mode - offline; hardware report не надсила╓ться мережею.
- Network lookup або probe upload, якщо колись з'являться, ╓ окремою опц╕йною д╕╓ю з окремою згодою.
- Не передавати serial numbers, MAC, UUID, hostname, username, IP чи storage WWN за замовчуванням.
- Логи ф╕ксують верс╕╖ collector/schema/installer/backend, hash report та plan, команди як масив аргумент╕в (не shell string), exit code ╕ фазу операц╕╖.
- Секрети, парол╕, токени та приватн╕ ╕дентиф╕катори не потрапляють у логи.
- Ус╕ backend inputs мають мати точн╕ рев╕з╕╖ або явний статус незакр╕пленого експерименту; нев╕дом╕ ключ╕ дов╕ри не додаються автоматично.

## 8. М╕н╕мальн╕ acceptance assertions

Цей контракт вважа╓ться реал╕зованим лише тод╕, коли автоматичн╕ тести доводять таке:

1. Невал╕дний JSON, в╕дсутн╕й report або неп╕дтримуваний major version не дають створити install plan.
2. Вал╕дний зв╕т ╕з нев╕домими не-критичними пристроями не блоку╓ draft plan.
3. В╕дсутн╕сть зовн╕шньо╖ бази або мереж╕ не перетворю╓ться на негативний висновок.
4. Нема╓ вибраного backend-а або обрано б╕льше одного backend-а - handoff неможливий.
5. План м╕стить точн╕ посилання на report ID/version/hash та evidence refs для кожного прийнятого hardware decision.
6. Зм╕на target disk identity або будь-якого критичного параметра п╕сля п╕дтвердження анулю╓ confirmation.
7. `--dry-run` зак╕нчу╓ться до будь-якого доступу на запис до target disk та до backend apply command.
8. У тестах Guix path не запуска╓ться NixOS deployment ╕ навпаки.
9. Передача дов╕льного тексту користувача не створю╓ shell command injection; backend отриму╓ тип╕зован╕ поля й allow-listed argv.
10. Журнал не м╕стить секрет╕в та чутливих апаратних ╕дентиф╕катор╕в за замовчуванням.
11. Помилка build/realize не запуска╓ жодно╖ операц╕╖ з ц╕льовим диском.
12. Ус╕ нев╕дом╕/неперев╕рен╕ функц╕╖ залишаються позначеними як unknown/not-tested.

## 9. Розпод╕л реал╕зац╕╖

| Issue | Власник в╕дпов╕дальност╕ | Що переда╓ дал╕ |
| --- | --- | --- |
| #5 | Hardware report contract | Верс╕йований evidence JSON та правила його семантики |
| #6 | Hardware collector | Локальний report, stdout/файл, read-only гарант╕╖ |
| #7 | Installer integration | Час запуску preflight ╕ порядок до будь-якого disk write |
| #12 | Цей документ | Узгоджений handoff contract, acceptance assertions |
| #13 | Installer prototype | Draft plan та dry-run UI/CLI без виклику backend apply |
| #14 | QEMU integration harness | Доказ порядку фаз у disposable VM |
| #2 | Backend strategy | GNU Guix - backend першого preview; Nix/NixOS в╕дкладено за ADR 0004 |

Frontend реал╕зац╕я може зм╕нюватися (Calamares, ╕нший GUI або TUI), але ц╕ меж╕ залишаються стаб╕льними. Backend-specific конф╕гурац╕я, команди й пол╕тики залишаються в окремому adapter-╕.

## 10. Що не входить у цей контракт

- Повторний виб╕р backend-а першого preview. Можливий другий backend розгляда╓ться окремо за умовами ADR 0004.
- Остаточний виб╕р installer frontend.
- П╕дтримка ф╕зичного обладнання або сертиф╕кац╕я пристро╖в.
- Автоматична установка proprietary firmware чи drivers.
- Реал╕зац╕я partitioner, filesystem tools або bootloader.
- Мережеве надсилання hardware probe.
- Дозв╕л на запуск ╕нсталяц╕╖ на ф╕зичн╕й машин╕.

Це дизайн-контракт для review. Реальне встановлення на ф╕зичний диск залиша╓ться поза межами #12 ╕ #13.

## 11. Стан реал╕зац╕╖

Контракт описано повн╕стю. Реал╕зовано backend adapter ╕ окремий plan-only CLI; frontend/Calamares та фактичне застосування конф╕гурац╕╖ ще не реал╕зован╕.

**Обмеження поточного adapter prototype:**

- disk input нараз╕ обмежено простим вузлом `/dev/<name>`; `/dev/.`, `/dev/..`, п╕дрядки з newline та додатков╕ path segments в╕дхиляються. Це синтаксична allowlist, а не доказ ╕дентичност╕ block device.
- configuration staging path ф╕ксований: `/run/wsm/system.scm`; install target mount root ф╕ксований: `/mnt`. Дов╕льн╕ абсолютн╕ шляхи, `/`, `..` та вкладен╕ target mountpoints не приймаються.
- перед першою операц╕╓ю запису майбутн╕й `APPLY` все одно мусить повторно розв'язати явно обраний `/dev/...` у поточну block-device identity й пор╕вняти ╖╖ з п╕дтвердженим target; adapter поки не реал╕зу╓ цю операц╕ю.
- поля тексту, що потрапляють у Scheme, в╕дхиляють Unicode control/format/line-separator characters; regex-поля перев╕ряються повним зб╕гом, не преф╕ксом.

Ц╕ обмеження не зам╕нюють повторно╖ перев╕рки target перед `APPLY`; вони лише звужують поверхню prototype handoff.

**Реал╕зовано** - `wsm_install/backend_guix.py`, адаптер для обраного backend-а:

- в╕дмовля╓ будь-якому плану, який не п╕дтверджений, ма╓ блокери, не ╓ `dry-run` або вже заявля╓ про доступ до диска;
- прийма╓ лише `guix-system`; команди NixOS ╕з цього модуля недосяжн╕;
- перев╕ря╓ кожне значення вибору користувача за allow-list, тому текст користувача не ста╓ н╕ shell-командою, н╕ Scheme-синтаксисом;
- генеру╓ `operating-system` декларац╕ю, яка волод╕╓ файловими системами, обл╕ковими записами, службами та bootloader;
- в╕дмовля╓ться працювати, якщо хтось дода╓ другий bootloader job: в одн╕╓╖ системи один власник;
- поверта╓ argv як тип╕зований список, а не рядок для shell;
- анулю╓ п╕дтвердження, якщо п╕сля нього зм╕нився план або виб╕р ц╕л╕.

**Реал╕зовано** - standalone CLI `wsm_install/guix_deploy.py`: 

- `python3 -m wsm_install.guix_deploy --plan PLAN.json --selection TARGET.json --show-confirmation` перев╕ря╓ обидва входи й показу╓ точн╕ SHA-256 плану та вибору ц╕л╕; файл конф╕гурац╕╖ не створю╓ться;
- другий виклик вимага╓ обидва digest-и через `--confirm-plan-sha256` ╕ `--confirm-target-digest`, п╕сля чого створю╓ новий абсолютний `.scm` файл з режимом `0600` як **оглядову коп╕ю**;
- CLI друку╓ JSON ╕з allow-listed `argv`, але н╕коли не викону╓ його. `argv` завжди м╕стить ф╕ксован╕ `/run/wsm/system.scm` ╕ `/mnt`, нав╕ть коли оглядова коп╕я лежить в ╕ншому абсолютному шляху: це в╕дображення майбутньо╖ команди ╕нсталятора, а не дозв╕л на дов╕льн╕ шляхи. Окрем╕ `--mountpoint` нема╓;
- CLI в╕дхиля╓ symlink/не regular input, duplicate JSON keys, зм╕нен╕ чи diagnostic-only plans, неузгоджен╕ п╕дтвердження, перезапис наявного output ╕ будь-яку оглядову коп╕ю всередин╕ ц╕льового `/mnt`;
- `make check-installer` запуска╓ окрем╕ backend ╕ CLI safety tests.

**Обмеження поточного стану:** `wsm_install/cli.py` поки форму╓ лише diagnostic-only plan ╕з `confirmable=false`; отже, поточний frontend ще не вида╓ plan, який може пройти Guix handoff. Реал╕зований CLI прийма╓ вже п╕дтверджений plan ╕ окремий target selection; тести використовують синтетичний confirmed fixture. Це не п╕дм╕ня╓ UI-п╕дтвердження ╕ не доводить readiness ф╕зичного диска.

**Не реал╕зовано** - кроки `REALIZE` та `APPLY`: адаптер не викону╓ `guix system init`, не монту╓ ц╕льовий диск ╕ не перев╕ря╓ його ╕дентичн╕сть перед записом. Це наступний крок ╕ в╕н потребу╓ середовища з Guix.

Тести: `tests/test_backend_guix.py` (20 тест╕в) перев╕ряють backend guardrails; `tests/test_guix_deploy_cli.py` (13 тест╕в) - standalone CLI, файлову безпеку та двофазне п╕дтвердження. Вони не потребують Guix ╕ не торкаються диск╕в.