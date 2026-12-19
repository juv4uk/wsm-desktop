# Оц╕нка можливост╕ ╕нтеграц╕╖ Calamares у GNU Guix

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХ╤В / SUPERSEDED - стан 2026-12-17.** Calamares не ╓ активним чи альтернативним frontend-ом. Р╕шення власника: Calamares не потр╕бен; поточний user-facing ╕нсталятор - FPC-в╕кна "Вишн╕", поки що read-only preview без destructive APPLY. Техн╕чний анал╕з нижче збережено лише для provenance; не в╕дновлювати Calamares/Qt/Python jobmodule. Див. [INSTALLER-UI.md](INSTALLER-UI.md) та [ADR 0017](decisions/0017-installer-as-system-module.md).


## Поточна позиц╕я WSM - 2026-11-26

- Calamares не ╓ обраним frontend для поточного WSM minimal-live RC3. Канон╕чний напрямок першого preview - **read-only CLI/TUI** поверх preflight -> plan -> typed Guix handoff; Calamares залиша╓ться deprioritized/reference-only до окремого р╕шення.
- Детальний CMake/Qt/KF6/KPMcore розб╕р нижче стосу╓ться **лише тегу v3.4.2**. Його не можна переносити на v3.4.3 без diff review та повторно╖ перев╕рки конкретного source tag.
- Calamares 3.4.3 Stable - нов╕ший upstream-кандидат, але не п╕дтверджений Guix build target. Опубл╕кований upstream SHA, Debian repack SHA та hash власного завантаження - р╕зн╕ типи даних; WSM ма╓ перев╕рити саме отриман╕ upstream bytes ╕ п╕дпис.
- Нема╓ доказу, що Calamares 3.4.2 або 3.4.3 з╕браний у Guix, що partition module реально встановлено, що Python job API працю╓ в live image або що сценар╕й пройшов QEMU. Package index ╕ release notes не ╓ build/acceptance evidence.
- Будь-яке повернення до packaging spike потребу╓ окремого перегляду issue #10 та ADR 0008; воно не може непом╕тно зм╕нити поточний frontend direction або створити другий owner для partitioning, bootloader чи system activation.


- Дата перев╕рки: 2026-11-26
- ╤сторична верс╕я детального CMake-анал╕зу: Calamares 3.4.2
- Поточний upstream-кандидат: Calamares 3.4.3 Stable
- Статус: досл╕дження джерел; локальна Guix-зб╕рка та runtime acceptance не виконувалися
- Р╕шення: Calamares **deprioritized**, лише умовний reference; не ╓ обраним frontend або release target

## Висновок

Calamares можна розглядати як граф╕чний UI та workflow engine WSM Desktop, але в╕н не нада╓ готово╖ ╕нтеграц╕╖ для Guix System. WSM повинен забезпечити власну конф╕гурац╕ю Calamares, live-середовище та backend, що генеру╓ Guix System declaration ╕ запуска╓ штатне розгортання Guix.

Верс╕я 3.4.2 використову╓ Qt 6 за замовчуванням ╕ ма╓ окрему п╕дтримку Python job modules. Ключова вимога до нашого ╕нсталятора - не просто з╕брати Calamares, а отримати робочий модуль `partition` з KPMcore та Python API для майбутнього WSM deployment adapter.

**Нараз╕ не п╕дтверджено**, що повний dependency closure Calamares 3.4.2 збира╓ться у поточному GNU Guix. До появи CMake configure log, усп╕шно╖ зб╕рки та перев╕рки модул╕в не познача╓мо пакет як готовий.

## Першоджерела

Основн╕ техн╕чн╕ висновки зроблено за файлами рел╕зного тегу `v3.4.2`:

- [Calamares 3.4.2 CMakeLists.txt](https://codeberg.org/Calamares/calamares/src/tag/v3.4.2/CMakeLists.txt)
- [Calamares 3.4.2 CONTRIBUTING.md](https://codeberg.org/Calamares/calamares/src/tag/v3.4.2/CONTRIBUTING.md)
- [Partition module CMakeLists.txt](https://codeberg.org/Calamares/calamares/src/tag/v3.4.2/src/modules/partition/CMakeLists.txt)
- [KPMcore helper](https://codeberg.org/Calamares/calamares/src/tag/v3.4.2/CMakeModules/KPMcoreHelper.cmake)
- [Calamares developer guide](https://calamares.codeberg.page/docs/develop-code/)
- [Calamares deploy guide](https://calamares.codeberg.page/docs/deploy-configuration)

CMakeLists та модульн╕ CMake-файли ╓ точн╕шим джерелом для тегу 3.4.2, н╕ж застар╕ла загальна таблиця залежностей у CONTRIBUTING.md, яка там позначена як ╕нформац╕я для сер╕╖ 3.3 / вересня 2023 року.

## Вимоги базово╖ Qt 6 зб╕рки

Рел╕зний CMake-файл Calamares 3.4.2 встановлю╓ так╕ параметри:

| Компонент | Вимога в CMake 3.4.2 |
| --- | --- |
| CMake | м╕н╕мум 3.16 |
| Мова | C++17 |
| Qt | Qt 6, м╕н╕мум 6.5.0 |
| Qt components | Concurrent, Core, DBus, Gui, LinguistTools, Network, Svg, Widgets |
| Qt Quick | Quick та QuickWidgets, коли вв╕мкнено QML |
| ECM | пошук ECM в╕д 6.5 |
| KDE Frameworks | KF6 CoreAddons в╕д 6.5 - required |
| YAML | YAMLCPP в╕д 0.5.1 - required |
| Polkit Qt | PolkitQt6-1; required, якщо INSTALL_POLKIT ув╕мкнено |
| Python | Interpreter ╕ Development; за в╕дсутност╕ development headers Python job modules вимикаються |
| Python binding | bundled pybind11 за замовчуванням; Boost.Python потр╕бен лише при вимкненому WITH_PYBIND11 |
| KCrash | optional; crash reporting можна вимкнути, якщо KDE Crash недоступний |

Qt 5 шлях ╕сну╓, але в╕н не ╓ початковим вибором WSM: Qt 5.15 ╕ KF5 5.78 - legacy alternative, який ма╓ сенс лише за конкретно╖ доведено╖ потреби.

### Python job modules

CMake 3.4.2 ма╓ параметри:

- `WITH_PYTHON` - ув╕мкнення Python modules API;
- `WITH_PYBIND11` - Python binding через bundled pybind11, за замовчуванням ON;
- `WITH_QML` - п╕дтримка QML view modules, за замовчуванням ON.

Для WSM deployment adapter потр╕бн╕ ╕ `Python Development`, ╕ активний Python modules API. Усп╕шна зб╕рка без цих компонент╕в не в╕дпов╕да╓ вимогам про╓кту.

### Типи модул╕в ╕ межа виконання

Upstream Calamares опису╓ три interfaces: `qtplugin` для C++/Qt view- ╕ job-модул╕в, `python` для job-модул╕в та `process` для зовн╕шн╕х команд. Сам upstream познача╓ process interface як такий, що не рекоменду╓ться для звичайно╖ ╕нтеграц╕╖: команда проходить через shell, а автор модуля в╕дпов╕да╓ за quoting, host/target chroot semantics ╕ прив╕ле╖. Python job-модул╕ мають окрем╕ host/target process helpers ╕з timeout.

Тому, **якщо Calamares буде повторно розглянуто**, WSM preflight ма╓ залишатися окремою read-only фазою, а Guix handoff - тип╕зованим Python job або нативним модулем. Не передавати користувацьк╕ значення в shell command string ╕ не дозволяти Calamares generic bootloader/user jobs дублювати власн╕сть Guix. Це умова безпечно╖ умовно╖ ╕нтеграц╕╖, а не повернення Calamares до статусу основного frontend-а.

Джерело: [Calamares module interfaces and job-module guidance](https://github.com/calamares/calamares/blob/calamares/src/modules/README.md).

### Partition support - обов'язкова функц╕я WSM

У рел╕зному `KPMcoreHelper.cmake` для Qt 6 Calamares шука╓ KPMcore м╕н╕мум **24.01.75**. Додатково потр╕бн╕:

- KF6 Config;
- KF6 I18n;
- KF6 WidgetsAddons;
- Qt 6 DBus.

Якщо KPMcore в╕дсутн╕й або неприйнятно╖ верс╕╖, Calamares пропуска╓ модуль `partition`. Сам Calamares при цьому може продовжити зб╕рку. Для WSM це означа╓, що простий усп╕шний build не ╓ достатн╕м: CI ма╓ перев╕ряти, що partition module справд╕ з╕браний ╕ встановлений.

FS resizer також використову╓ KPMcore; його доступн╕сть потр╕бно ф╕ксувати окремо.

## Попередня зв╕рка з GNU Guix

Поточний пакетний ╕ндекс Guix показу╓ наявн╕сть основних компонент╕в Qt/KDE, потр╕бних для Qt 6 маршруту. У перев╕рених записах були, зокрема:

- QtBase 6.12.0;
- Extra CMake Modules 6.24.0;
- yaml-cpp 0.9.0;
- KCoreAddons, KCrash, KParts, KPackage та KService сер╕╖ KDE Frameworks 6;
- KPMcore 26.04.1;
- Parted 3.7;
- Polkit-qt ма╓ окремий пакетний запис, але його Qt 6 сум╕сн╕сть у потр╕бн╕й конф╕гурац╕╖ ще не п╕дтверджена.

Це ╕нвентаризац╕я за пакетним ╕ндексом ╕ поточними package definitions, а не перев╕рка derivation closure. Вона **не доводить**, що вс╕ CMake package configs, outputs, variant-и та транзитивн╕ залежност╕ доступн╕ у вибраному канал╕ Guix ╕ можуть бути з╕бран╕ разом.

Попередня зв╕рка показу╓, що потр╕бн╕ Qt 6 / KF6 package records ╓ в поточному ╕ндекс╕, включно з `polkit-qt6`. Це зн╕ма╓ початкове припущення про явну в╕дсутн╕сть Qt 6 Polkit-пакета, але ще не доводить, що CMake знаходить ус╕ targets в одн╕й узгоджен╕й build environment.

Найважлив╕ш╕ питання для першого Guix packaging spike:

1. Чи збира╓ться KPMcore 26.04.1 разом ╕з Qt 6 та потр╕бними KF6 компонентами у вибран╕й рев╕з╕╖ Guix?
2. Чи експорту╓ `polkit-qt6` CMake config package як `PolkitQt6-1` у форм╕, яку оч╕ку╓ Calamares?
3. Чи доступн╕ KF6 Config, I18n, WidgetsAddons як потр╕бн╕ CMake targets?
4. Чи можна вв╕мкнути Python Development та bundled pybind11 у Guix derivation?
5. Чи знаходяться runtime-команди та дан╕ для keyboard, timezone, partitioning ╕ probing у контрольованих store paths?
6. Чи встановлю╓ться та запуска╓ться Calamares ╕з потр╕бними plugin paths, QML imports, translations ╕ Qt platform plugins?

## Ор╕╓нтир для першого пакета

Початковий пакет WSM ма╓ ц╕литися в:

- Calamares v3.4.2 ╕з перев╕реним source hash;
- Qt 6 route;
- C++17;
- Python job modules ON;
- bundled pybind11 ON;
- QML ON, якщо вс╕ Qt Quick компоненти доступн╕;
- KPMcore ON - без тихого пропуску partition;
- Polkit integration ON для повноц╕нного ╕нсталяц╕йного сценар╕ю, поки не прийнято й не протестовано ╕нше безпечне р╕шення.

Не коп╕ювати NixOS-специф╕чн╕ патч╕ без перев╕рки. Патч╕, як╕ прибирають створення користувач╕в або зм╕нюють LUKS behavior, в╕дображають особливост╕ NixOS installer ╕ не ╓ автоматично правильними для Guix.

## Перев╕рки приймання пакета

- [ ] Source tag ╕ hash п╕дтверджен╕.
- [ ] CMake configure завершу╓ться без missing required dependencies.
- [ ] Build завершу╓ться.
- [ ] Python modules API ув╕мкнено.
- [ ] QML modules доступн╕, якщо ╖х залишено ув╕мкненими.
- [ ] `partition` module реально побудований та ╕нстальований.
- [ ] KPMcore integration п╕дтверджена у CMake log.
- [ ] Polkit policy та фактична модель запуску перев╕рен╕.
- [ ] Calamares старту╓ з WSM configuration у disposable VM.
- [ ] Результат тесту заф╕ксований разом ╕з Guix channel revision та повним build manifest.

## ╤сторична рекомендац╕я (зам╕нена 2026-11-26)

Цей текст в╕добража╓ попередню оц╕нку п╕сля анал╕зу Calamares 3.4.2. В╕н **не ╓ поточним завданням або р╕шенням**: packaging spike для 3.4.2 не схвалений ╕ не запускався. Поточна позиц╕я WSM наведена на початку документа; Calamares deprioritized, а minimal-live RC3 використову╓ read-only CLI/TUI поверх сп╕льного handoff contract.

Цей документ не засв╕дчу╓ фактично╖ зб╕рки, запуску або сум╕сност╕ на ф╕зичному обладнанн╕.

---

## Оновлення upstream provenance - 2026-11-26

Попередн╕й GitHub upstream URL б╕льше не ╓ canonical source: репозитор╕й
[calamares/calamares на GitHub](https://github.com/calamares/calamares)
арх╕вовано 2025-08-18. Про╓кт продовжу╓ розробку на
[Codeberg](https://codeberg.org/Calamares/calamares); оф╕ц╕йний портал ╕
developer documentation перенесен╕ на
[calamares.codeberg.page](https://calamares.codeberg.page/).

Це **не** означа╓, що Calamares покинуто. Водночас старий GitHub repository
не можна дал╕ використовувати як джерело для оновлень, issues або нових tags.

### Верс╕╖ та provenance

- Оф╕ц╕йний сайт опису╓ **3.4.2** як перший реально tagged release п╕сля
  пере╖зду на Codeberg. CMake-анал╕з у цьому документ╕ зроблено саме для
  `v3.4.2`; його не сл╕д автоматично приписувати 3.4.3.
- Debian source package **3.4.3-1** (26.10.2026) познача╓ це як новий upstream
  release. Debian пов╕домля╓ upstream tarball
  `calamares_3.4.3.orig.tar.xz`, SHA-256
  `b62832265be9e1b80ab4a0851f28cae28ef6808ae6c4969c5ac0369f748f0c29`,
  ╕ Git-Tag-Info `24d7a168167e7023914c0b4f5507c73380bb35df`,
  fingerprint `c7203c0a920670bf94f00bb1b01d1a72ac8dc9a1`.
  Це метадан╕, опубл╕кован╕ Debian у п╕дписаному source-package notice; перед
  використанням у Guix треба незалежно отримати Codeberg tag/tarball, перев╕рити
  п╕дпис ╕ перерахувати SHA-256 саме з отриманих байт╕в.
- Стор╕нка рел╕з╕в Codeberg показу╓ **v3.4.3 Stable** з датою 2026-09-10, п╕дпис
  `adridg` (GPG key ID `14B6CC381BC256D6`), tarball `calamares-3.4.3.tar.gz`,
  SHA-256 `144cbbf6bdcebfb21685950db4f0777218519df095f62f4aa392f28348110d18`.
  Release notes називають дв╕ зм╕ни, що стосуються нас прямо: наб╕р bugfixes ╕
  др╕бних покращень у `partition` module та виправлення введення з клав╕атури
  для QML-модул╕в п╕д Wayland. Перше - наш обов'язковий модуль, друге - наш
  GUI-шлях; обидва ╓ причиною переоц╕нити 3.4.2 як baseline.
- SHA-256 upstream tarball (`144cbbf6...`) ╕ Debian `orig.tar.xz` (`b6283226...`)
  **р╕зн╕**, бо Debian перепакову╓ джерело. Тому хеш для Guix-рецепта береться
  лише з артефакту, який ми сам╕ завантажили й перев╕рили, а не з чужого
  package metadata.
- Nixpkgs snapshot, перев╕рений 17-20.11.2026, ще пакував 3.4.2; bump до 3.4.3
  перебував у черз╕. Це корисна ознака package-maintenance lag, але не доказ
  про Guix ╕ не причина коп╕ювати Nix patches.

Джерела:
- [Оф╕ц╕йний Calamares portal ╕ Codeberg migration](https://calamares.codeberg.page/)
- [Codeberg releases: v3.4.3 Stable, 2026-09-10](https://codeberg.org/Calamares/calamares/releases/)
- [Debian #1148139: archive/migration notice та 3.4.3-1 source checksums](https://bugs.debian.org/cgi-bin/bugreport.cgi?bug=1148139)
- [Debian sid package 3.4.3-1](https://packages.debian.org/unstable/utils/calamares)
- [Nixpkgs Calamares package status](https://maintainermode.org/p/calamares)
- [Legacy GitHub repository - archived](https://github.com/calamares/calamares)

### Що зм╕ню╓ться для WSM

1. **Canonical source - Codeberg.** У новому packaging spike ф╕ксувати Codeberg
   repository, tag/commit, signed source provenance ╕ SHA-256. Не додавати
   GitHub archive як updater remote.
2. **3.4.3 - новий кандидат, не доведений build target.** Поточний CMake/Qt/KF6/
   KPMcore анал╕з залиша╓ться перев╕реним лише для 3.4.2, доки не виконано diff
   review та повторну перев╕рку CMake options/targets для 3.4.3.
3. **Не переносити NixOS-specific patches.** Debian/Nix package metadata
   допомага╓ знайти верс╕ю й залежност╕, але Guix повинен мати власний
   derivation ╕ reproducible closure.
4. **ADR 0008 лиша╓ться proposed.** До ратиф╕кац╕╖ потр╕бн╕ Guix package build,
   Python Development + pybind11 API, фактично встановлений `partition`
   module/KPMcore, `loadmodule` tests, privileged job isolation ╕ disposable
   QEMU acceptance. Наявн╕сть upstream release або NixOS integration не ╓
   доказом жодного з цих WSM gates.

Це оновлення зм╕ню╓ джерело та верс╕йний baseline досл╕дження, але не
ратиф╕ку╓ Calamares ╕ не зм╕ню╓ обраний для поточного minimal-live RC3
read-only CLI/TUI шлях.
