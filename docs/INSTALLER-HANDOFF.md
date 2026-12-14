# Контракт передавання: апаратний preflight → план → системний backend

<!-- SPDX-License-Identifier: LicenseRef-Volnist -->

- Статус: **proposed / design-only** — backend-адаптер Guix v0.1 реалізовано read-only
- Дата: 2026-11-25
- Основне завдання: [#12](https://github.com/juv4uk/wsm-desktop/issues/12)
- Батьківський напрям: [#10 — hardware-first installer](https://github.com/juv4uk/wsm-desktop/issues/10)
- Вхідні контракти: [#5 — hardware evidence report](https://github.com/juv4uk/wsm-desktop/issues/5), [#6 — wsm-hwcheck](https://github.com/juv4uk/wsm-desktop/issues/6)
- Межі інтеграції: [#7 — preflight integration](https://github.com/juv4uk/wsm-desktop/issues/7), [#13 — read-only installer prototype](https://github.com/juv4uk/wsm-desktop/issues/13)
- Архітектурне правило: [ADR 0004](decisions/0004-nix-guix-backend-strategy.md)

## 1. Призначення та межі

Цей документ визначає контракт між трьома незалежними частинами WSM:

1. **Hardware collector** спостерігає обладнання та формує версійований звіт.
2. **Installer frontend** перевіряє звіт, пояснює користувачеві стан пристроїв і формує план інсталяції.
3. **Рівно один native backend** перевіряє та виконує підтверджений план відповідно до власної моделі системи.

Контракт не обирає installer frontend (Calamares, власний GUI або TUI): це окреме рішення #10. Системний backend першого preview уже визначений ADR 0004 — GNU Guix System; Nix/NixOS відкладено. Документ не є кодом інсталятора й не дозволяє запис на диск. Прототип #13 має залишатися read-only та завершуватися створенням diagnostic-only draft plan.

**Базовий принцип:** WSM не переписує системні пакетні менеджери, драйверні бази або механізми розгортання. Він повторно використовує upstream-інструменти, нормалізує докази й передає підтриманий намір користувача штатному backend-у.

### Загальний Live image та окремий target profile

Поняття hardware-first означає **спершу виявити й описати фактичне обладнання**, а не зібрати інсталятор під одну відому машину. Інсталяційний Live image має бути максимально загальним для сумісних x86-64 систем: стандартне upstream-ядро, загальний initrd, базові драйвери й інструменти preflight. Він не повинен залежати від H170, конкретного GPU/CPU, owner hardware manifest, model-specific kernel config чи nonfree Compatibility profile.

Після завантаження collector створює звіт саме тієї машини, де запущений інсталятор. Лише потім можуть розглядатися окремі system/driver profiles, які збігаються з цим report, мають достатні evidence та ліцензійний статус і явно обрані користувачем. Відсутність такого профілю не повинна заважати boot і загальному preflight; вона обмежує тільки конкретні можливості або явно обраний сценарій цільової системи.

## 1.1 Взаємодія зі штатним інсталятором GNU Guix

WSM не повинен плутати три різні речі:

- **GNU Guix System guided installer** — інсталяційне середовище Guix із діалоговим текстовим інтерфейсом. У довіднику Guix його історично названо *graphical installer*, але опис прямо визначає його як text-based UI. Він веде користувача через мережу, розмітку, облікові записи та генерацію конфігурації.
- **`guix system init`** — штатна операція розгортання конфігурації Guix System на підготовлену ціль. Вона належить єдиному Guix backend-у, а не QML frontend-у.
- **`guix-install.sh`** — окремий shell-інсталятор Guix як пакетного менеджера на вже встановленій GNU/Linux системі. Це не механізм створення WSM System ISO і не точка інтеграції нашого desktop installer-а.

### Поточне рішення WSM

**Не форкати `gnu/installer` і не замінювати upstream Newt UI у першому WSM milestone.** Документований інтерфейс Guix є діалоговим TUI; офіційний user-facing контракт не описує вбудовуваний Qt/QML plugin API. Підтримка власного довготривалого fork-а створила б зайву відповідальність за partitioning, filesystem, account provisioning і bootloader flow — саме ті операції, якими має володіти один Guix backend.

WSM зберігає власний hardware-first frontend та межу `preflight → typed plan → Guix backend`:

1. WSM збирає й перевіряє hardware evidence до показу плану.
2. Frontend створює typed, reviewable plan і декларацію `operating-system`; текстові поля ніколи не стають shell-командами.
3. Guix залишається єдиним власником system configuration, filesystem deployment, users/services та bootloader.
4. Будь-який майбутній запуск системної операції має окремо пройти security gate, QEMU integration та явне підтвердження; поточний GUI preview не викликає `guix system init` і не змінює диски.

### Коли виправлення upstream Guix справді потрібне

Патчити Guix можна лише після відтворюваного дефекту або відсутнього нейтрального extension point, який неможливо реалізувати в WSM adapter-і. Такий патч повинен бути мінімальним, прив'язаним до точного pinned Guix commit, мати upstream-тести та бути поданий upstream; WSM не повинен тихо підтримувати приватний diverged fork. Потенційна upstream-робота — generic machine-readable hardware/evidence handoff або чіткий installer integration hook, але це **дослідницька гіпотеза, не наявний API і не дозвіл змінювати диски**.

Поточні reference-и: [GNU Guix — Guided Graphical Installation](https://guix.gnu.org/manual/en/html_node/Guided-Graphical-Installation.html), [Invoking `guix system`](https://guix.gnu.org/manual/en/html_node/Invoking-guix-system.html) і [GNU Guix — Installation](https://guix.gnu.org/manual/en/html_node/Installation.html).

## 1.2 Перевірена поверхня Guix 1.5.0: installer command не є embedding API

У Guix 1.5.0 є штатний guided installer action:

```sh
guix system installer --dry-run
```

Reference manual прямо наводить цей виклик для тестування installer із уже запущеного Guix System. Без `--dry-run` installer потрібно запускати від root; manual окремо попереджає про ризик втрати даних або непрацездатної системи. Тому для WSM це лише QEMU/throwaway-environment дослідження, не команда з frontend і не локальний preflight на H170.

У Guix 1.5.0 також додано `guix-system-installer` executable до installation system profile, щоб користувачі headless console могли запустити upstream guided UI. Це launcher того самого upstream installer, а не machine-readable API для передавання зовнішнього typed plan.

Джерела:

- [GNU Guix 1.5.0 — Invoking `guix system`](https://guix.gnu.org/manual/1.5.0/en/html_node/Invoking-guix-system.html)
- [GNU Guix 1.5.0 — stable release announcement and installer ISO](https://lists.gnu.org/archive/html/info-gnu/2026-01/msg00004.html)
- [Upstream change adding `guix-system-installer` to the installation profile](https://www.mail-archive.com/guix-commits%40gnu.org/msg321617.html)

**Що це означає для WSM:**

1. Не форкати `gnu/installer` лише заради власного Qt/QML frontend. Upstream installer має власний діалоговий UX, але перевірені матеріали не описують стабільний API для injection нашого hardware evidence та typed plan.
2. Зберегти WSM frontend як owner hardware preflight і typed, reviewable plan. Guix лишається єдиним власником системної конфігурації та deployment.
3. Порівнювати два підтримувані шляхи лише в ізольованому QEMU dry-run: upstream `guix system installer --dry-run` як окремий guided UX та WSM-generated `operating-system` + `guix system init` як backend handoff. Не запускати жоден із них на реальному диску.
4. До upstream patch повертатися лише тоді, коли QEMU-прототип покаже конкретну відсутню нейтральну точку інтеграції, яку неможливо реалізувати у WSM adapter. Будь-який патч має бути мінімальним, pinned до exact Guix commit, протестованим і поданим upstream; приватний diverged fork не підтримувати.

Цей розділ уточнює рішення 1.1 для Guix 1.5.0. Він не змінює backend execution policy, не додає spawn до installer frontend, не вмикає APPLY і не є дозволом запускати реальну інсталяцію.

## 2. Вхідний контракт: hardware evidence report

Джерело — версійований JSON-звіт із #5, який створює collector із #6.

Поточний прототип #6 має такий CLI-контракт:

- `python3 -m wsm_hwcheck` — JSON у stdout;
- `python3 -m wsm_hwcheck --output PATH` — локальний JSON-файл;
- `--version` — версія collector;
- за відсутності параметрів тестових коренів читаються лише системні `/sys` та `/proc`.

Інсталятор може приймати готовий звіт через `--report PATH` або запускати collector як окремий процес і захопити stdout. У першому прототипі бажано використовувати явний файл у тимчасовому каталозі live-сесії: це дає змогу перевірити, показати й повторно прочитати той самий snapshot. Сам факт створення локального тимчасового звіту не є дозволом змінювати цільовий диск.

### 2.1 Перевірки звіту

Перед використанням installer повинен:

1. Переконатися, що JSON читається повністю й відповідає очікуваному типу даних.
2. Перевірити `schema_version` та валідовувати документ відповідною локальною версією JSON Schema.
3. Переконатися, що `report_id`, `collected_at`, `environment`, `collectors`, `devices` і `privacy` присутні.
4. Відхилити непідтримувану major-версію з повідомленням, що саме несумісне. Не намагатися «вгадати» семантику нової схеми.
5. Перевірити architecture, kernel release, boot mode та `collected_at` проти поточного середовища. Для schema v1.0.0 це лише перевірка узгодженості середовища й грубої часової давності: схема не містить boot-session identity або monotonic collection time, тому ці поля **не доводять**, що звіт створено в поточному boot session.
6. Якщо сценарій або політика підтвердження вимагає доказу тієї самої live-сесії, а такий доказ відсутній у вибраній версії схеми, позначити freshness як `unverifiable`, запросити новий збір або окрему версіоновану freshness envelope. Не перетворювати `collected_at` чи збіг kernel/architecture/boot mode на доказ поточної boot-сесії.
7. Зберегти provenance кожного використаного факту: джерело, версію інструмента, час, confidence та evidence kind.

Невідоме значення залишається `unknown`; відсутність optional-інструмента не перетворюється на `failed` чи `unsupported`. Відсутність пристрою у звіті не завжди означає, що фізичного пристрою немає.

### 2.2 Заборонені припущення

- `discovered` не означає, що пристрій працездатний.
- `driver.status = bound` не доводить функціональну працездатність.
- Наявний файл firmware не доводить, що ядро завантажило саме його.
- Наявність пакета в індексі не доводить, що він доступний у вибраній ревізії каналу або вже присутній у live image.
- Зовнішній запис для схожої моделі не є підтвердженням для конкретної ревізії плати, ядра та шляху підключення.
- Відсутність запису в зовнішній базі не є доказом несумісності.

### 2.3 Не згортати фізичну топологію пристроїв

Frontend зберігає різницю між фізичним пристроєм, його функціональними інтерфейсами та підключеними до нього шляхами:

- USB composite device може мати кілька інтерфейсів із різними class/subclass/protocol та різними driver bindings. Не класифікувати весь пристрій за одним `bDeviceClass`, якщо функції описані на interface nodes.
- GPU, DRM connector і фізичний monitor — різні сутності. Один GPU може мати кілька connector-ів; монітор не можна визначати лише за назвою connector-а.
- Коли report/schema надає явні relationship IDs, installer показує ці зв'язки. Коли зв'язок не зібраний або не представлений поточною версією схеми, він залишається unknown; frontend не виводить його лише з подібних назв чи порядку пристроїв.
- Inventory observation (наприклад, `connector status = connected`) не є успішним functional test. `functional_tests.status = passed` зарезервований для конкретної функції з описаним методом та результатом; сам факт читання sysfs належить до inventory/evidence.

Це правило має діяти навіть тоді, коли початкова схема ще не підтримує повну топологію. Відсутність relationship field означає, що зв'язок невідомий, а не що пристрої не пов'язані. Будь-яке додавання полів для device/interface/connector relationships робиться в межах #5 із версіонуванням схеми, а не локальним розширенням installer-а.

### 2.4 Межі поточного collector-а

Поточний `wsm-hwcheck` v0.1.0 із #6 є **inventory-only** реалізацією: він читає локальні `/sys` і `/proc`, але не виконує функціональних тестів і ще не збирає повні driver/runtime-firmware докази. Тому installer не має підвищувати відсутні дані до позитивних або негативних висновків:

- Якщо поле драйвера присутнє у звіті як безпосереднє sysfs binding, показати саме binding observation; якщо collector його не зібрав, показати `unknown` або `not-collected`.
- Runtime firmware `loaded`, `missing` чи `load-error` не можна виводити лише з наявності файлу firmware або з PCI/USB enumeration. До появи перевіреного kernel-log/runtime collector-а цей стан залишається `unknown`.
- Функціональний статус `passed` не можна генерувати на основі inventory. Installer показує `not-run` для тестів, які фактично не запускалися.
- USB interface-level driver binding, GPU→DRM connector, connector→monitor та інші зв'язки, яких немає у v1 report, залишаються unknown до версійованого розширення в #18/#5.

Ці обмеження — властивість поточного джерела даних, а не недолік, який frontend може «виправити» евристикою.

## 3. Оцінка готовності: результат по пристроях, не загальний бал

Installer формує похідну оцінку для кожного критичного пристрою, зберігаючи оригінальний evidence report незмінним.

Рекомендовані стани інтерфейсу:

| Стан | Значення | Типова поведінка |
| --- | --- | --- |
| `ready-tested` | потрібна функція пройшла прямо задокументований тест | показати тест, дату та джерело |
| `ready-detected` | пристрій виявлений, шлях/драйвер видимий, але повний тест не виконаний | попередження без твердження про повну підтримку |
| `warning` | є відомий дефект, firmware issue або обмеження, але безпечний альтернативний шлях можливий | пояснити наслідок і альтернативу |
| `unknown` | доказів недостатньо або джерело недоступне | не прирівнювати до помилки; дати ручний шлях перевірки |
| `blocked` | підтверджено умову, за якої продовження небезпечне або технічно неможливе | не дозволяти перейти до плану без усунення причини |

Рішення приймається окремо для фактичних вимог обраного сценарію. Наприклад, Wi-Fi, що не перевірений, не повинен автоматично блокувати встановлення, якщо є перевірений Ethernet або offline path. Невідомий стан audio або Bluetooth не повинен блокувати інсталяцію системи. Натомість відсутність доступного цільового диска, ненадійний storage path або відсутній працездатний input/display path можуть зробити безпечне встановлення неможливим.

**Критичні невідомі — сценарій-залежні.** Невідомий стан не блокує інсталяцію сам по собі, але якщо невідомість стосується обов'язкової передумови саме обраного сценарію, installer не створює executable disk plan, доки користувач не вибере перевірену альтернативу або не з'явиться потрібний доказ. Наприклад, інтерактивний сценарій потребує принаймні одного придатного шляху введення та відображення; мережевий сценарій потребує підтвердженого мережевого шляху; offline-сценарій може продовжитися без Wi-Fi. Для storage target неоднозначна ідентифікація завжди є hard stop. Draft diagnostic summary дозволений, але не повинен виглядати як план, готовий до підтвердження.

Hard-stop має містити стабільний reason code, конкретний пристрій/факт, evidence reference та зрозуміле пояснення. Заборонено створювати один сумарний «compatibility score», який приховує причину рішення.

## 4. План інсталяції: поточний CLI v0.1 та цільовий handoff-контракт

Installer не змінює та не дописує hardware report. Він створює окремий reviewable install plan, який описує **намір користувача**, обраний backend і майбутні дії.

**Важливо розрізняти реалізований JSON v0.1 та майбутню логічну модель.** Поточний CLI з #19 формує тільки diagnostic-only dry-run plan. Таблиця цільових полів нижче описує напрям подальшого контракту; вона **не** є JSON shape, який уже повертає CLI v0.1. Реалізована структура наведена окремо в §4.1.

| Поле | Вимога |
| --- | --- |
| `plan_version` | Версія контракту install plan |
| `plan_id` | Випадковий ідентифікатор цього плану, не host ID |
| `created_at` | Час формування плану |
| `source_report` | `schema_version`, `report_id`, SHA-256 точних байтів звіту |
| `backend.id` | Для першого preview — лише `guix-system`; майбутнє розширення потребуватиме окремої версії контракту й рішення за ADR 0004 |
| `backend.revision` | Точна ревізія каналів/inputs або явне `unlocked` для суто експериментального dry-run |
| `user_intent` | Підтримані locale, timezone, keyboard, profile та інші вибрані користувачем параметри |
| `storage` | Явно обраний диск, mount plan, filesystem plan та boot target |
| `hardware_decisions` | Рішення користувача щодо попереджень і дозволених альтернатив, прив'язані до evidence refs |
| `software_policy` | Free/Compatibility policy, package sources та політика firmware |
| `execution.mode` | `dry-run` або `confirmed` |
| `execution.mutations_authorized` | За замовчуванням `false`; стає `true` тільки після окремого підтвердження незмінного плану |

### 4.1 Реалізований CLI/plan v0.1 (#19)

Поточна read-only реалізація приймає вже створений hardware report і не запускає collector самостійно:

```sh
python3 -m wsm_install --preflight \
  --report /path/to/report.json \
  --backend guix --dry-run
```

CLI contract v0.1:

- `--preflight` і `--dry-run` обов'язкові.
- `--report PATH` обов'язковий; CLI не викликає `wsm_hwcheck` і не читає collector stdout напряму.
- `--backend` приймає лише alias `guix`, що відображається на plan ID `guix-system`. Alias `nix` у v0.1 не підтримується; можливе майбутнє розширення не належить до першого preview.
- JSON plan надходить у stdout за замовчуванням; optional file output задається як `--plan-output PATH`. Опції `--output` немає.
- `--quiet` приглушує human-readable summary у stderr і не змінює JSON plan.
- `--version` виводить `wsm-install 0.1.0`.
- Exit codes: `0` — звіт валідований і план видано; `2` — CLI/input/JSON/schema/output-path error; `3` — critical evidence unresolved, plan не видається.
- CLI не має apply/confirm option. Кожен план v0.1 має `plan_status=diagnostic-only` та `plan_readiness.confirmable=false`; це не executable deployment plan.

Реалізований JSON v0.1 містить:

- `plan_version=0.1.0`, `plan_mode=dry-run`, `plan_status=diagnostic-only`;
- `plan_readiness`, зокрема `confirmable=false`, `missing_required_roles`, `role_coverage` та `required_user_actions`;
- `backend.id`;
- `source_report` з schema version, report ID і SHA-256 точних raw bytes;
- `environment`, `device_summary`, `warnings` та `blockers`;
- `execution` booleans: `dry_run`, `plan_confirmable`, `mutations_authorized`, `backend_invoked`, `disk_access_performed`.

Усі v0.1 плани залишаються diagnostic-only, навіть коли blocker list порожній: це не означає, що вже реалізовано user confirmation, storage/partition plan або backend apply. Поточний CLI не реалізує повний target model з §4: зокрема storage partition plan, selected/pinned backend revision, повний user intent, confirmation token і apply phases ще не існують у його JSON output.

**Окремий acceptance gate Guix adapter-а (майбутній контракт, не CLI v0.1):** щоб CLI handoff міг перейти до фази підтвердження, майбутній frontend має сформувати узгоджений snapshot з `plan_mode=dry-run`, `plan_status=confirmation-ready`, `plan_readiness.confirmable=true`, порожніми `missing_required_roles` і `required_user_actions` та `execution.plan_confirmable=true`. Одночасно `execution.dry_run=true`, `mutations_authorized=false`, `backend_invoked=false` і `disk_access_performed=false`; blockers мають бути порожніми. Backend відхиляє будь-яку суперечність між цими маркерами. `confirmation-ready` означає лише «можна показати користувачеві точні digest-и для окремого підтвердження»; це **не** означає, що користувач уже підтвердив план або дозволив мутації. Наявний CLI v0.1 такого snapshot не створює, тому його diagnostic-only JSON завжди відхиляється Guix handoff-ом.

**Coverage marker і verdict — різні поняття.** Якщо report не містить запису потрібної capability, CLI може відобразити це в `plan_readiness.role_coverage` як `not-collected` і додати warning. Похідний compatibility verdict цієї capability має залишатися `unknown` із збереженням причини, coverage boundary та provenance; `not-collected` не є verdict, не означає `not-detected` або `not-tested` і не задовольняє critical evidence gate. Такий missing-role план залишається diagnostic-only.

**Freshness у CLI v0.1 не реалізована.** CLI перевіряє schema і записує report timestamp/environment, але не доводить same-boot identity, monotonic collection age або незмінність topology у поточній boot-сесії. Тому збіг `collected_at`, architecture та kernel не можна називати перевіркою поточної сесії. PR #41 — окремий consumer-side freshness policy prototype; він не інтегрований у CLI та залишається pending producer/schema approval від #5/#6. До появи узгоджених versioned report fields same-session freshness для confirmation є `unverifiable`.

### 4.2 Канонічні digest-и та точні байти

Щоб незалежні frontend/backend реалізації обчислювали однакові значення:

- `source_report.sha256` — SHA-256 **точних raw bytes** файлу звіту до JSON parsing або будь-якого re-serialization. Не хешувати нормалізований JSON замість початкових байтів.
- Для `plan_sha256` спочатку створити весь об'єкт плану **без поля `plan_sha256`**, серіалізувати його як UTF-8 JSON із `ensure_ascii=false`, сортуванням ключів (`sort_keys=true`) і роздільниками `(",", ":")` без пробілів/pretty-print, а потім обчислити SHA-256 цих байтів. Лише після цього додати `plan_sha256` до об'єкта.
- Кінцевий newline для файлу/STDOUT не входить до hashed canonical bytes. Порядок полів у вхідному report не змінює його raw-byte digest; будь-яка зміна байтів report створює інший digest.

Це відповідає реалізації прототипу #13: canonical JSON UTF-8, sorted keys, compact separators, digest додається після хешування об'єкта. Не вводити інший canonicalization profile без зміни versioned contract.

Ця таблиця визначає семантику, а не остаточний JSON Schema. Точний versioned plan schema має бути окремою реалізаційною зміною після затвердження контракту.

### 4.3 Посилання на цільовий диск

Цільовий диск не можна обирати за індексом на кшталт «перший диск» або за раніше збереженим `/dev/sda` без повторної перевірки. UI повинен показати користувачеві модель, місткість, тип підключення та фактичний target path, доступні у поточній сесії.

План може тримати короткоживучий target reference, але перед першим записом backend зобов'язаний повторно розв'язати його в поточну block-device identity та перевірити, що це той самий пристрій і що всі partition/mount assumptions залишаються чинними. Якщо відповідність змінилася — підтвердження плану анулюється.

**Актуальність hardware report ніколи не замінює повторну ідентифікацію target device.** Безпосередньо перед першою destructive дією backend має незалежно перечитати поточну block-device identity, порівняти її з тим target, який користувач явно вибрав і підтвердив, а також повторно перевірити partition/mount assumptions. Будь-яка невідповідність або неоднозначність анулює confirmation і зупиняє apply.

Raw serial, WWN, UUID та інші чутливі ідентифікатори не додаються до hardware report або загальних логів. Якщо системний backend технічно потребує такого ідентифікатора для локальної операції, він зберігається лише в мінімальному локальному контексті, не експортується й не потрапляє до звітів за замовчуванням.

### 4.4 Незмінність після підтвердження

Після підтвердження плану будь-яка зміна backend, target disk, partition map, boot mode, profile, firmware choice або іншого параметра, який впливає на наслідки інсталяції, створює нову версію плану та вимагає нового підтвердження. Підтвердження старої версії не переноситься автоматично.

## 5. Backend handoff: один власник однієї системи

Backend є єдиним компонентом, який знає, як конкретна система будується, активується та встановлюється. Frontend не генерує shell-команди з довільного тексту користувача.

Підтримуване значення в контракті v0.1 для першого preview:

- `guix-system` — єдиний backend першого preview: Guix-native declaration і Guix deployment path.

`nixos` не є допустимим значенням plan v0.1 і не підтримується поточним installer runtime. Можливий майбутній Nix/NixOS backend потребуватиме окремого рішення за ADR 0004, власного deployment implementation і сумісного оновлення версії handoff contract.

Для однієї інсталяції дозволено вибрати **лише один** backend. Перший preview приймає тільки `guix-system`. Не можна об'єднувати `/gnu/store` і `/nix/store`, передавати один і той самий root filesystem двом системним менеджерам, запускати обидва механізми активації або дозволяти обом встановлювати bootloader.

Backend contract має реалізувати окремі кроки:

1. **Validate** — read-only перевірка плану, сумісності backend-а, mount plan, target references, policy та потрібних даних.
2. **Realize/build** — побудова або отримання потрібного системного closure у межах обраного backend-а, без запису на цільовий диск.
3. **Prepare** — повторна перевірка target devices та підготовка точного набору операцій. Жодних прихованих side effects.
4. **Apply** — єдина контрольована точка, де після підтвердження починаються операції з цільовим диском.
5. **Verify** — перевірка результату та формування звіту про те, що фактично відбулося.

Цей контракт не вимагає вручну компілювати драйвери, kernel або пакети. Backend використовує свої штатні package definitions, довірені канали/inputs і доступні перевірені substitutes. Власна збірка пакета — звичайний механізм backend-а, а не ручна процедура для кожного пристрою. WSM не додає невідомі binary caches, signing keys, сторонні репозиторії чи nonfree компоненти автоматично. Якщо потрібного пакета немає в обраних джерелах, результатом є зрозуміле обмеження/unknown, а не імпровізоване завантаження драйвера з випадкового сайту.

### 5.1 Власність над системними компонентами

У межах конкретного backend-а тільки він керує:

- root filesystem deployment;
- системними обліковими записами та системними службами;
- bootloader і boot entries у межах його штатної моделі;
- активацією конфігурації та системними поколіннями;
- встановленням package/firmware closure.

Frontend передає параметри й показує план. Він не запускає stock bootloader job паралельно з backend-ом і не вважає generic user-creation module заміною декларативних user accounts.

## 6. Порядок виконання та точки безпеки

Стандартна послідовність:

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

До переходу в `BACKEND_APPLY` заборонені:
- створення/видалення partition table або filesystem на цільовому диску;
- зміна mount state цільової системи, яка не є read-only inspection;
- запис у EFI variables або boot entries;
- встановлення bootloader;
- виклик `guix system init`, `nixos-install` або еквівалентної команди розгортання;
- firmware update, довільне завантаження модулів або package installation у host environment.

Temporary files у live environment дозволені лише для звіту, плану та журналу без секретів. Ці файли не можуть непомітно зберігатися на цільовому диску.

### 6.1 Помилки

- Помилка до `USER_CONFIRMATION` залишає план у draft/invalid стані.
- Помилка у `BACKEND_VALIDATE` або `BACKEND_REALIZE` не повинна запускати disk mutation.
- Перед `BACKEND_APPLY` backend повторно перевіряє target identity та незмінність підтвердженого плану.
- Помилка після першого запису не приховується й не запускає сліпий «rollback». Backend зберігає стан операції, повідомляє, що вже було змінено, і надає безпечну процедуру продовження або відновлення.

## 7. Приватність та аудит

- Default mode — offline; hardware report не надсилається мережею.
- Network lookup або probe upload, якщо колись з'являться, є окремою опційною дією з окремою згодою.
- Не передавати serial numbers, MAC, UUID, hostname, username, IP чи storage WWN за замовчуванням.
- Логи фіксують версії collector/schema/installer/backend, hash report та plan, команди як масив аргументів (не shell string), exit code і фазу операції.
- Секрети, паролі, токени та приватні ідентифікатори не потрапляють у логи.
- Усі backend inputs мають мати точні ревізії або явний статус незакріпленого експерименту; невідомі ключі довіри не додаються автоматично.

## 8. Мінімальні acceptance assertions

Цей контракт вважається реалізованим лише тоді, коли автоматичні тести доводять таке:

1. Невалідний JSON, відсутній report або непідтримуваний major version не дають створити install plan.
2. Валідний звіт із невідомими не-критичними пристроями не блокує draft plan.
3. Відсутність зовнішньої бази або мережі не перетворюється на негативний висновок.
4. Немає вибраного backend-а або обрано більше одного backend-а — handoff неможливий.
5. План містить точні посилання на report ID/version/hash та evidence refs для кожного прийнятого hardware decision.
6. Зміна target disk identity або будь-якого критичного параметра після підтвердження анулює confirmation.
7. `--dry-run` закінчується до будь-якого доступу на запис до target disk та до backend apply command.
8. У тестах Guix path не запускається NixOS deployment і навпаки.
9. Передача довільного тексту користувача не створює shell command injection; backend отримує типізовані поля й allow-listed argv.
10. Журнал не містить секретів та чутливих апаратних ідентифікаторів за замовчуванням.
11. Помилка build/realize не запускає жодної операції з цільовим диском.
12. Усі невідомі/неперевірені функції залишаються позначеними як unknown/not-tested.

## 9. Розподіл реалізації

| Issue | Власник відповідальності | Що передає далі |
| --- | --- | --- |
| #5 | Hardware report contract | Версійований evidence JSON та правила його семантики |
| #6 | Hardware collector | Локальний report, stdout/файл, read-only гарантії |
| #7 | Installer integration | Час запуску preflight і порядок до будь-якого disk write |
| #12 | Цей документ | Узгоджений handoff contract, acceptance assertions |
| #13 | Installer prototype | Draft plan та dry-run UI/CLI без виклику backend apply |
| #14 | QEMU integration harness | Доказ порядку фаз у disposable VM |
| #2 | Backend strategy | GNU Guix — backend першого preview; Nix/NixOS відкладено за ADR 0004 |

Frontend реалізація може змінюватися (Calamares, інший GUI або TUI), але ці межі залишаються стабільними. Backend-specific конфігурація, команди й політики залишаються в окремому adapter-і.

## 10. Що не входить у цей контракт

- Повторний вибір backend-а першого preview. Можливий другий backend розглядається окремо за умовами ADR 0004.
- Остаточний вибір installer frontend.
- Підтримка фізичного обладнання або сертифікація пристроїв.
- Автоматична установка proprietary firmware чи drivers.
- Реалізація partitioner, filesystem tools або bootloader.
- Мережеве надсилання hardware probe.
- Дозвіл на запуск інсталяції на фізичній машині.

Це дизайн-контракт для review. Реальне встановлення на фізичний диск залишається поза межами #12 і #13.

## 11. Стан реалізації

Контракт описано повністю. Реалізовано backend adapter і окремий plan-only CLI; frontend/Calamares та фактичне застосування конфігурації ще не реалізовані.

**Обмеження поточного adapter prototype:**

- disk input наразі обмежено простим вузлом `/dev/<name>`; `/dev/.`, `/dev/..`, підрядки з newline та додаткові path segments відхиляються. Це синтаксична allowlist, а не доказ ідентичності block device.
- configuration staging path фіксований: `/run/wsm/system.scm`; install target mount root фіксований: `/mnt`. Довільні абсолютні шляхи, `/`, `..` та вкладені target mountpoints не приймаються.
- перед першою операцією запису майбутній `APPLY` все одно мусить повторно розв'язати явно обраний `/dev/...` у поточну block-device identity й порівняти її з підтвердженим target; adapter поки не реалізує цю операцію.
- поля тексту, що потрапляють у Scheme, відхиляють Unicode control/format/line-separator characters; regex-поля перевіряються повним збігом, не префіксом.

Ці обмеження не замінюють повторної перевірки target перед `APPLY`; вони лише звужують поверхню prototype handoff.

**Реалізовано** — `wsm_install/backend_guix.py`, адаптер для обраного backend-а:

- відмовляє будь-якому плану, який не підтверджений, має блокери, не є `dry-run` або вже заявляє про доступ до диска;
- приймає лише `guix-system`; команди NixOS із цього модуля недосяжні;
- перевіряє кожне значення вибору користувача за allow-list, тому текст користувача не стає ні shell-командою, ні Scheme-синтаксисом;
- генерує `operating-system` декларацію, яка володіє файловими системами, обліковими записами, службами та bootloader;
- відмовляється працювати, якщо хтось додає другий bootloader job: в однієї системи один власник;
- повертає argv як типізований список, а не рядок для shell;
- анулює підтвердження, якщо після нього змінився план або вибір цілі.

**Реалізовано** — standalone CLI `wsm_install/guix_deploy.py`: 

- `python3 -m wsm_install.guix_deploy --plan PLAN.json --selection TARGET.json --show-confirmation` перевіряє обидва входи й показує точні SHA-256 плану та вибору цілі; файл конфігурації не створюється;
- другий виклик вимагає обидва digest-и через `--confirm-plan-sha256` і `--confirm-target-digest`, після чого створює новий абсолютний `.scm` файл з режимом `0600` як **оглядову копію**;
- CLI друкує JSON із allow-listed `argv`, але ніколи не виконує його. `argv` завжди містить фіксовані `/run/wsm/system.scm` і `/mnt`, навіть коли оглядова копія лежить в іншому абсолютному шляху: це відображення майбутньої команди інсталятора, а не дозвіл на довільні шляхи. Окремі `--mountpoint` немає;
- CLI відхиляє symlink/не regular input, duplicate JSON keys, змінені чи diagnostic-only plans, неузгоджені підтвердження, перезапис наявного output і будь-яку оглядову копію всередині цільового `/mnt`;
- `make check-installer` запускає окремі backend і CLI safety tests.

**Обмеження поточного стану:** `wsm_install/cli.py` поки формує лише diagnostic-only plan із `confirmable=false`; отже, поточний frontend ще не видає plan, який може пройти Guix handoff. Реалізований CLI приймає вже підтверджений plan і окремий target selection; тести використовують синтетичний confirmed fixture. Це не підміняє UI-підтвердження і не доводить readiness фізичного диска.

**Не реалізовано** — кроки `REALIZE` та `APPLY`: адаптер не виконує `guix system init`, не монтує цільовий диск і не перевіряє його ідентичність перед записом. Це наступний крок і він потребує середовища з Guix.

Тести: `tests/test_backend_guix.py` (20 тестів) перевіряють backend guardrails; `tests/test_guix_deploy_cli.py` (13 тестів) — standalone CLI, файлову безпеку та двофазне підтвердження. Вони не потребують Guix і не торкаються дисків.