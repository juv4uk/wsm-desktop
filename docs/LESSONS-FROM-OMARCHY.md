# Уроки Omarchy

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **анал╕з**, правила виконуються тестом `tests/test_repo_hygiene.py`
- Застосовано до: [INSTALL-SEQUENCE.md](INSTALL-SEQUENCE.md), [PARTITIONING.md](PARTITIONING.md), [HARDWARE-PROFILE-EVIDENCE.md](HARDWARE-PROFILE-EVIDENCE.md)

Omarchy - про╓кт, у якому теж працювали агенти. Корисно подивитися не на те, що
в них вийшло, а на те, що вони отримали у в╕дпов╕дь в╕д користувач╕в. Майже вся
критика там стосу╓ться не смак╕в, а ╕нженерних р╕шень.

## Що критикували

**"438 ╕з 443 команд - це bash-скрипти".** Претенз╕я не до мови, а до того, що
шар м╕ж користувачем ╕ системою вир╕с без тест╕в ╕ без ╕нтерфейс╕в. [1]

**"Клей, який встановлю╓, оновлю╓, м╕гру╓ ╕ п╕дштовху╓ зал╕зо, - це купа
крихких скрипт╕в".** [2]

**"Це AI slop wrappers".** [2] Найболюч╕ше в цьому те, що закид стосу╓ться не
якост╕ коду, а **в╕дсутност╕ перев╕рки**: н╕хто не може сказати, чи воно працю╓.

**Встановлення через завантаження й одразу виконання в оболонц╕.** Окремо ╕
повторювано: людина не бачить, що саме запуска╓. [3]

## Що вони зробили правильно

**М╕грац╕╖ як окремий шар.** Оновлення пакета не може виправити стан, який
pacman не вм╕╓ волод╕ти: перевключити службу, переписати формат налаштувань,
прибрати мертвий симл╕нк. Omarchy зробив `migrations/*.sh` з обов'язковою
╕демпотентн╕стю ╕ в╕дстеженням завершення **на користувача** - бо на ноутбуц╕ з
двома акаунтами другий теж ма╓ отримати виправлення. [1]

Це р╕шення з болю, а не з теор╕╖. ╤ воно стосу╓ться нас: у Guix покол╕ння
атомарн╕, але **дан╕ користувача ╕ формати наших власних артефакт╕в** н╕хто не
м╕гру╓.

## Що з цього беремо

| Правило | Як викону╓ться |
| --- | --- |
| Жодного завантаження з негайним виконанням в оболонц╕ - н╕ в документац╕╖, н╕ в скриптах | тест забороня╓ шаблон |
| Python не переда╓ команди на ╕нтерпретац╕ю shell | AST policy з alias-aware перев╕ркою `os.system/popen`, `subprocess(..., shell=True)` та `asyncio.create_subprocess_shell` |
| Кожен shell-скрипт мусить синтаксично розбиратися | `bash -n`; це не ╓ доказом runtime-коректност╕ |
| Повед╕нку script перев╕ря╓ focused test або CI workflow, який реально його запуска╓ | behavioral test / QEMU acceptance; згадка ╕мен╕ файла не ╓ покриттям |
| Новий шар - це модуль ╕з типами й тестами, а не ще один bash-обгортанець | рев'ю |
| Кожен артефакт ма╓ верс╕ю схеми, ╕ читач в╕дмовля╓ на нев╕дом╕й | `wsm-cpu-isa/1`, `wsm-perf-baseline/1`, `wsm-profile-evidence/1`, `wsm-release-verdict/1` |

## Що з цього вже зроблено в нас

- Ус╕ модул╕ ╕нсталятора - Python ╕з типами й тестами; bash нема╓ взагал╕.
- Артефакти верс╕йован╕, ╕ кожен вал╕датор в╕дмовля╓ на нев╕дом╕й верс╕╖.
- Докази зал╕за мають обов'язкове поле "що не перев╕рено".

## Що лиша╓ться ризиком

**М╕грац╕╖ наших власних артефакт╕в.** Коли `wsm-profile-evidence/1` стане
`/2`, стар╕ bundle перестануть проходити. Плану м╕грац╕╖ нема╓. Це та сама
проблема, яку Omarchy вир╕шив скриптами; у нас вона поки не виникла лише тому,
що реальних bundle ще нема╓.

**Спокуса рахувати файли зам╕сть перев╕рок.** К╕льк╕сть scripts ╕ tests не
доводить ╖хню як╕сть. У `tests/test_repo_hygiene.py` б╕льше нема╓ filename-only
coverage чи перев╕рки текстових маркер╕в зам╕сть виконання. AST policy виявля╓
в╕дом╕ shell-interpreting API з урахуванням alias imports, а fixtures перев╕ряють
alias bypass, `shell=True`, багаторядков╕ download-to-shell pipes ╕ безпечне
завантаження у файл. `bash -n` лиша╓ться лише syntax check; повед╕нку shell
harness п╕дтверджу╓ окремий QEMU CI job.

---

1. Shaun Li, "Omarchy 4.0: The Distro Is Mostly a Migration Runner", 2026-08-18.
2. Starry Hope, "How Omarchy Stacks DHH's Defaults on Arch, Hyprland, and Quickshell".
3. andmc.ca, "Omarchy: The Distro That Thinks It's a Revolution", 2025-10-21.

## Безпека: що саме зламалося в 4.0.0

У 4.0.1 вийшло одинадцять виправлень безпеки. Три з них стосуються нас прямо.

**PATH у прив╕лейованому хелпер╕.** DNS-хелпер запускався в╕д root з
успадкованим `PATH`, ╕ тек-каталог користувача, що стояв ран╕ше в `PATH`, м╕г
п╕дсунути файл з ╕менем стандартно╖ утил╕ти - в╕н виконувався в╕д root
(виправлено #8172).

**Рядок зам╕сть argv.** Назва в╕део з вебстор╕нки потрапляла в команду, яку
виконував bash: спершу через `printf %q` на шляху, пот╕м - г╕рше - через
D-Bus-п╕дказку, яку Quickshell виконував як `bash -lc <рядок>`. Кожен виклик
мусив сам подбати про екранування, ╕ кожен, хто забув, в╕дкривав ту саму д╕ру.
Ст╕йке виправлення (#7926) прибрало shell ╕з ланцюга взагал╕: п╕дказка стала
JSON-масивом аргумент╕в, який переда╓ться як `"$@"`.

**Трет╕й б╕к - це виконання коду.** Тема, встановлена з чужого git-репозитор╕ю,
приносила `.lua`-файли й конф╕ги терм╕нал╕в, як╕ пот╕м виконувались як
користувач (CVE-2026-108913, CVSS 7.1). Р╕зниця м╕ж "тема, яку написав ти" ╕
"тема, яку написав незнайомець" н╕де не перев╕рялась.

## Що з цього зроблено в нас

| Урок | Наше р╕шення |
| --- | --- |
| PATH-п╕дм╕на у прив╕лейованому кроц╕ | ус╕ команди в `install_steps.py` - абсолютн╕ шляхи з ф╕ксовано╖ таблиц╕; тест забороня╓ голе ╕м'я |
| Рядок зам╕сть argv | команди - списки аргумент╕в; тест забороня╓ `shell=True`, `os.system`, `os.popen` у наших модулях |
| Трет╕й б╕к як виконання коду | Nonguix винесено в окремий проф╕ль Compatibility, поза в╕льним деревом ╕ поза live-образом |

Трет╕й пункт варто сформулювати як правило: **сторонн╕й канал - це виконання
коду, тому в╕н ма╓ бути названий, заф╕ксований ╕ автентиф╕кований**. Це не
заборона Nonguix: продукт WSM навмисно постача╓ пропр╕╓тарн╕ драйвери. Це
заборона каналу, про який н╕хто не зна╓, зв╕дки в╕н ╕ на чому сто╖ть.

## Чого в нас дос╕ нема╓

**Пол╕тики в╕дпов╕дального розкриття з терм╕нами.** У Omarchy ╓ окрема стор╕нка
`/security` ╕ команда, що розбира╓ зв╕ти. У нас SECURITY.md опису╓ процес, але
не об╕ця╓ строк╕в.

**Перев╕рка channel policy вже входить у `make check`, але ╖╖ строг╕сть ще
потребу╓ посилення.** Поточний `check-channels` запуска╓ обидв╕ пол╕тики, однак
старий checker використову╓ один default lock для Free та Compatibility ╕
дозволя╓ ширш╕ host-based правила зам╕сть точних repository URL та повно╖
перев╕рки тип╕в Scheme-пол╕в. Застар╕лий PR [#263](https://github.com/juv4uk/wsm-desktop/pull/263)
закрито без merge; його в╕дкритий successor [#276](https://github.com/juv4uk/wsm-desktop/pull/276)
ще потребу╓ синхрон╕зац╕╖ з current main та exact-head CI. До його merge ц╕
вимоги не ╓ властив╕стю main. Structural PASS не ╓ криптограф╕чною
автентиф╕кац╕╓ю: ╖╖ окремо викону╓ Guix з ув╕мкненим channel authentication.


## Оновлення анал╕зу: Omarchy 4.5 (листопад 2026)

Оф╕ц╕йний анонс Omarchy 4.5 опубл╕кований 4 листопада, а GitHub познача╓
`v4.5.0` як latest stable release в╕д 5 листопада 2026 року. Команда пов╕домля╓
про понад 740 merged PR в╕д 180+ contributors за 12 тижн╕в. Це сильна швидк╕сть
розробки, але к╕льк╕сть PR не зам╕ню╓ acceptance ╕ не ╓ аргументом коп╕ювати
весь стек.

**Що варто вивчити, а не переносити буквально:**

- **Prebuilt root image зам╕сть сотень окремих package installs.** Omarchy 4.5
  опису╓ скорочення ╕нсталяц╕╖ приблизно вдв╕ч╕ п╕сля переходу в╕д встановлення
  близько 940 пакет╕в по одному до розпакування prebuilt root image з подальшою
  machine-specific конф╕гурац╕╓ю. Для WSM кандидат - в╕дтворюваний Guix system
  output або кешована derivation з точними source/lock/profile hashes, а не
  непрозорий rootfs без provenance. До acceptance потр╕бн╕ manifest, checksums,
  package closure ╕ disposable-QEMU boot саме цього artifact.
- **Под╕╖ зам╕сть зайвого polling.** Omarchy пов╕домля╓ про перех╕д частини UI
  на реакц╕ю на зм╕ни зам╕сть пер╕одичних опитувань. У WSM використовувати
  D-Bus/udev та ╕нш╕ стаб╕льн╕ под╕╖ там, де це реально зменшу╓ навантаження;
  не додавати watcher, якщо в╕н дублю╓ власника транзакц╕╖ або створю╓ гонки.
- **К╕лька режим╕в без втрати основного сценар╕ю.** Omarchy 4.5 по╓дну╓ tiling
  ╕ floating desktop modes, дода╓ 50 мов та ARM install targets. Для WSM це
  нагадування розд╕ляти desktop UX, system locale, UI language та input method,
  а арх╕тектурну п╕дтримку розширювати лише п╕сля package closure та реальних
  device acceptance. Поточний WSM vertical slice залиша╓ться x86_64/UEFI;
  KDE Plasma/Guix не треба зам╕нювати на Hyprland/Arch лише заради насл╕дування.
- **Agent features не повинн╕ обходити security model.** Omarchy 4.0.1
  зам╕нив повний permission bypass для Claude/Codex на auto-review. Це п╕дтриму╓
  правило WSM: агентська автоматизац╕я ма╓ працювати в межах явно╖ авторизац╕╖,
  журналювання та target-bound consent; "агент сказав, що все завершив" не ╓
  доказом.
- **Секрети й тимчасовий прив╕лейований state мають мати власника.** П╕зн╕ш╕
  Omarchy fixes охопили пароль у RDP argv, state у world-writable `/tmp`,
  cleanup inhibitor-╕в не тим процесом ╕ sudo expiry п╕сля suspend. Для WSM:
  секрети не передавати в argv/logs; runtime state тримати в приватному
  UID-owned каталоз╕; cleanup прив'язувати до creator/owner; privilege lease
  ма╓ мати ч╕ткий expiry та перев╕рку п╕сля suspend/resume.

**Конкретн╕ regression classes з першоджерел:**

- [#6951](https://github.com/omacom/omarchy/pull/6951) - `root=` був втрачений
  п╕д час package/kernel transaction; merged 3 жовтня 2026.
- [#14949](https://github.com/omacom/omarchy/pull/14949) - factory reset
  видаляв boot entries ╕нших ОС на shared ESP; merged 20 жовтня 2026.
- [#14874](https://github.com/omacom/omarchy/pull/14874) - resume LUKS key change
  помилково м╕г видалити slot, доданий власником як recovery key; merged.
- [#16421](https://github.com/omacom/omarchy/pull/16421) - unresolved migration
  не повинна отримувати completion marker; merged.
- [#20178](https://github.com/omacom/omarchy/issues/20178) - open issue про
  Legacy/CSM multi-disk install без перев╕реного boot-order handoff.
- [#15435](https://github.com/omacom/omarchy/issues/15435) - зв╕т про update, який завершувався без перев╕рки св╕жост╕ initramfs/UKI, п╕дпис╕в EFI та ╕дентичност╕ ESP, куди записано boot artifacts; upstream закрив issue як `not planned`.

## Ре╓стр регрес╕йних клас╕в WSM

Кожен клас вище перетворений на правило й на перев╕рку - або чесно позначений як
непокритий. Статуси закрит╕: `covered`, `partial`, `not-covered`, `out-of-scope`.
Формат доказу - `tests/<file>::<test_method>`; 
`tests/test_omarchy_regression_register.py` перев╕ря╓, що кожен заявлений
тест справд╕ ╕сну╓, а `make check-regression-register` запуска╓ цю перев╕рку
в основному gate набор╕.

**Зведення на 16.12.2026:** ╕з 18 клас╕в у ре╓стр╕ 2 закрит╕ тестом
(`covered`), 3 закрит╕ частково (`partial`), 5 не покрит╕ (`not-covered`),
8 позначен╕ `out-of-scope`. Тобто 5 ╕з 18 мають доказ у репозитор╕╖, а
9 - н╕.

Ц╕ числа не набираються руками: `tests/test_omarchy_regression_register.py`
раху╓ ╖х ╕з само╖ таблиц╕ й пада╓, якщо зведення роз╕йшлося з нею. Прив╕д
конкретний: у сус╕дньому про╓кт╕ число жило в двох м╕сцях, документ в╕дстав
на два значення, ╕ н╕хто цього не бачив, бо тест був про ╕нше.

| Клас | Prevent rule у WSM | Detect rule | Статус | Доказ |
| --- | --- | --- | --- | --- |
| PATH-п╕дм╕на у прив╕лейованому кроц╕ (Omarchy #8172) | destructive executor та прив╕лейований крок видален╕ разом ╕з Python runtime; FPC UI не викону╓ команди встановлення | в╕дпов╕дного runtime path зараз нема╓; майбутн╕й executor потребуватиме окремих тест╕в | `not-covered` | - |
| Рядок зам╕сть argv (Omarchy #7926) | команди - списки аргумент╕в; shell-API заборонен╕ в модулях | AST-policy зам╕сть пошуку рядк╕в | `covered` | `tests/test_repo_hygiene.py::test_project_modules_do_not_use_shell_interpreting_apis` |
| Нев╕льна залежн╕сть потрапля╓ до Free payload (WSM policy) | Nonguix лише в окремому Compatibility-проф╕л╕; Free channel в╕дхиля╓ його | пол╕тика канал╕в перев╕ря╓ розд╕лення проф╕л╕в | `covered` | `tests/test_check_channels.py::test_nonguix_is_refused_by_free_policy` |
| Неперев╕рена тема/плаг╕н викону╓ код (Omarchy CVE-2026-108913) | WSM поки не ма╓ механ╕зму встановлення сторонн╕х тем/плаг╕н╕в; поява такого механ╕зму вимагатиме окремого threat review, provenance та явно╖ згоди | нема╓ такого install/execution path у поточному дерев╕ | `out-of-scope` | - |
| Д╕я на застар╕лому стан╕ (partition table п╕сля запису) | нативний FPC planner лише показу╓ preview; partition writer в╕дсутн╕й | re-read п╕сля destructive write ще не реал╕зовано й не тесту╓ться | `not-covered` | - |
| USB device metadata викону╓ться як Hyprland Lua (Omarchy #8129) | WSM не реал╕зу╓ Hyprland device-toggle або генерац╕ю Lua з USB descriptors | в╕дпов╕дно╖ ╕нтеграц╕╖ в WSM нема╓ | `out-of-scope` | - |
| FIDO2 migration передчасно познача╓ться завершеною без виконання precondition (Omarchy #16421) | майбутн╕й WSM migration runner ма╓ лишати невир╕шен╕ preconditions у pending; власного FIDO2 migration runner поки нема╓ | в╕дпов╕дну migration-п╕дсистему WSM не реал╕зовано | `out-of-scope` | - |
| Видалення чужих boot entries на shared ESP (Omarchy #14949) | FPC planner поверта╓ лише layout data; нема╓ writer, який монту╓ або формату╓ ESP | в╕дсутн╕й destructive path, тож безпека multi-disk/shared ESP поки не доведена | `not-covered` | - |
| Stale або unsigned boot artifacts / запис на не-booted ESP п╕д час update (Omarchy #15435) | Власного system updater, UKI signer ╕ ESP writer у WSM поки нема╓; майбутн╕й updater мусить прив'язувати target до identity firmware-boot ESP, а не лише mount path | нема╓ update/boot-artifact lifecycle, який можна перев╕рити | `out-of-scope` | - |
| Передбачуван╕ host-side шляхи у `/tmp` (Omarchy #19965) | ф╕ксован╕ `/tmp`-╕мена лишаються т╕льки в `GUEST_INIT` одноразово╖ QEMU VM; host-side writers використовують `tempfile` | AST-тест обмежу╓ л╕терали `GUEST_INIT`; в╕н не доводить в╕дсутн╕сть динам╕чно з╕браних шлях╕в чи вс╕х filesystem TOCTOU-гонок | `partial` | `tests/test_temp_path_containment.py::test_fixed_tmp_paths_exist_only_inside_the_guest_script` |
| Нерегулярн╕ lock paths та runtime-directory validation (Omarchy #19998) | перед появою host-side lock API в╕н мусить в╕дхиляти symlink/FIFO/directory lock targets ╕ перев╕ряти ownership та mode runtime directory; окремого WSM lock-file manager поки не виявлено | в╕дпов╕дного lock lifecycle та тест╕в нараз╕ нема╓ | `out-of-scope` | - |
| `root=` втрачено п╕д час kernel/package transaction (Omarchy #6951) | bootloader-конф╕г генеру╓ Guix System; WSM не пише `root=` сам | нема╓ - WSM не ма╓ власного boot-кроку | `out-of-scope` | - |
| LUKS recovery slot видалено при зм╕н╕ ключа (Omarchy #14874) | шифрування не реал╕зоване | нема╓ коду, який ч╕па╓ slots | `out-of-scope` | - |
| Omarchy rollcall (#20107): функц╕ональна перев╕рка не дор╕вню╓ ╕нвентаризац╕╖ | Поточний FPC collector чита╓ лише PCI identity та доступну прив'язку драйвера | JSON-поле `functional_tests` лиша╓ться порожн╕м (`[]`): незалежних Wi-Fi/Bluetooth/audio/display/GPU/battery функц╕ональних тест╕в нема╓; ц╕ властивост╕ лишаються NOT_VERIFIED | `not-covered` | - |
| Перех╕д simpledrm -> апаратний DRM до запуску SDDM (Omarchy #20059) | У WSM desktop/live використову╓ться GNU Shepherd; не коп╕ювати systemd drop-in. Перед SDDM потр╕бен лише об╜рунтований bounded readiness gate для DRM/udev, без ф╕ксованого sleep ╕ глобального `udevadm settle` | тест забороня╓ ф╕ксований `sleep` ╕ глобальний `udevadm settle` у визначеннях, що постачаються (`systems/*.scm`); в╕н **не** доводить, що DRM готовий до SDDM, ╕ не зам╕ню╓ QEMU late-KMS та ф╕зичний acceptance | `partial` | `tests/test_system_definitions_have_no_sleep.py::test_no_shipped_definition_waits_with_sleep` |
| Legacy/CSM multi-disk boot-order hand-off (Omarchy #20178) | BIOS layout створю╓ `bios_grub`, але preview не доводить, що firmware п╕сля майбутнього встановлення старту╓ з ц╕льового диска | нема╓ двохдискового Legacy/CSM QEMU або physical acceptance. Уточнення: сам boot order - **не наша властив╕сть**, а властив╕сть прошивки. Специф╕кац╕я PC BIOS дозволя╓ лише один завантажувальний диск ╕ не пробу╓ ╕нш╕, якщо в╕н не завантажився; детерм╕нований `bootindex` - ручка QEMU, тож тест ╕з ним доводить нашу конф╕гурац╕ю QEMU, а не повед╕нку машини | `not-covered` | - |
| М╕грац╕я власних артефакт╕в (`wsm-profile-evidence/2` -> `/3`) | читач в╕дмовля╓ на нев╕дом╕й верс╕╖ за ╕менем; плану м╕грац╕╖ поки нема╓ | тест: кожен наявний читач в╕дмовля╓ на верс╕╖ +1 ╕ прийма╓ поточну | `partial` | `tests/test_fpc_profile.py::test_an_unknown_version_is_refused_not_upgraded` |
| Частково завантажен╕ або зм╕нен╕ release assets (Omarchy #516) | рел╕з лиша╓ться draft до read-back перев╕рки точного набору файл╕в ╕ SHA-256 (конве╓р старого ISO скасовано) | verifier в╕дхиля╓ missing/extra/corrupt/path traversal/symlink assets | `out-of-scope` | - |

`out-of-scope` не означа╓ "вир╕шено": це означа╓, що коду, який м╕г би зламатися
саме так, у WSM поки нема╓. Щойно з'явиться власний boot-крок, шифрування,
механ╕зм встановлення сторонн╕х тем/плаг╕н╕в, updater/ESP lifecycle або друга
верс╕я артефакту - в╕дпов╕дний рядок переходить у `not-covered` ╕ отриму╓ тест.
Це також стосу╓ться майбутнього FIDO2 або ╕ншого системного migration workflow.

Ц╕ upstream reports - не докази дефект╕в у WSM або на конкретному обладнанн╕.
Це джерела для regression fixtures та acceptance вимог; кожен сценар╕й ма╓
окремий prevent/detect rule ╕ статус власно╖ перев╕рки. Зв╕т Omarchy #15435
не означа╓, що WSM ма╓ такий дефект: в╕н ф╕ксу╓ вимогу до майбутнього updater-а.

Джерела: [Omarchy 4.5 announcement](https://omarchy.org/news/2026/11/omarchy-4-5/),
[official v4.5.0 release](https://github.com/omacom/omarchy/releases/tag/v4.5.0),
[update process](https://github.com/omacom/omarchy/blob/quattro/docs/update-process.md),
[migration guide](https://github.com/omacom/omarchy/blob/quattro/agents/skills/migrations.md),
[Omarchy 4.0.1 security release](https://github.com/omacom/omarchy/releases/tag/v4.0.1).


## Оновлення: Omarchy ISO pipeline, 24 листопада 2026

У merge `omacom/omarchy-iso#516` команда зберегла повне стиснення, але
розд╕лила staging root image ╕ ф╕нальне пакування: root image готу╓ться в
некомпресованому дерев╕, його коп╕ювання у compressed btrfs volume
паралел╕зу╓ться, а побудова root image перекрива╓ться в час╕ з live ISO.
Пере╕ндексац╕я offline mirror повторно використову╓ вже синхрон╕зован╕ package
databases; initramfs та image packing використовують к╕лька поток╕в, а
паралельн╕ завантаження зросли з 5 до 16.

Важлив╕ше за прискорення - два дефекти, знайден╕ review-ботом ╕ виправлен╕ до
merge: невдалий запуск потоку м╕г порушити cleanup, а шляхи з арх╕ву могли
вийти за меж╕ тимчасового каталогу. Для WSM це окрем╕ regression-вимоги:
cleanup мусить працювати п╕сля частково╖ ╕н╕ц╕ал╕зац╕╖, а розпакован╕ шляхи
мають залишатися всередин╕ приватного temp root.

**Що переносимо в WSM:** GitHub release спочатку створю╓ться як draft,
пот╕м ус╕ assets завантажуються назад ╕з release, зв╕ряються точна множина
файл╕в ╕ SHA-256, ╕ лише п╕сля усп╕шно╖ перев╕рки draft публ╕ку╓ться. Повторний
запуск може в╕дновити т╕льки draft, прив'язаний до того самого source commit;
попередн╕ assets цього draft спершу видаляються, щоб повторне завантаження не
залишило зайвих файл╕в. Вже опубл╕кований release або draft з ╕ншим commit
в╕дхиля╓ться. Так публ╕чний tag не отриму╓ часткових або неперев╕рених assets.

**Що не переносимо буквально:** Arch/btrfs staging, mkarchiso та ╖хн╕
compression flags. Guix ма╓ content-addressed store ╕ derivation graph;
паралел╕зац╕я ма╓ спиратися на Guix dependency closure ╕ вим╕рювання. До
першого усп╕шного image build не дода╓мо ще один шар конкурентного пакування:
спершу потр╕бн╕ baseline, однаков╕ inputs, точний manifest ╕ BIOS/UEFI
acceptance.

Джерела: [Omarchy upstream report, 24.11.2026](https://omarchyupstream.com/2026-11-24/iso-builds-parallelized-while-keeping-full-compression-6446f3c31fa1/),
[omarchy-iso#516](https://github.com/omacom/omarchy-iso/pull/516),
[GNU Guix time-machine manual](https://guix.gnu.org/manual/devel/en/guix.pdf).

## Оновлення: Omarchy DRM hand-off перед SDDM, 25 листопада 2026

Upstream PR [omacom/omarchy#20059](https://github.com/omacom/omarchy/pull/20059)
було злито 25 листопада. В╕н опису╓ race на системах без early KMS: SDDM
може стартувати п╕д час переходу в╕д `simpledrm` до драйвера реально╖ GPU.
Коли DRM-пристр╕й зника╓ ╕ з'явля╓ться повторно, `CanGraphical` у logind
короткочасно зм╕ню╓ться; SDDM може витратити одноразовий first-boot autologin,
завершити helper ╕ показати greeter зам╕сть автоматичного входу.

Upstream виправлення використову╓ обмежене оч╕кування з под╕ями udev:
спершу чека╓ в╕д'╓днання simple-framebuffer, пот╕м - появи й ╕н╕ц╕ал╕зац╕╖
DRM card; коли вузла ще нема╓, слуха╓ DRM udev events. Таймаути обмежують
затримку на системах, де лиша╓ться simpledrm або нема╓ робочого KMS. Це
краще за ф╕ксований sleep чи глобальний `udevadm settle`, який може чекати
на сторонн╕ coldplug-пристро╖.

**Що це означа╓ для WSM:** наш╕ desktop/live проф╕л╕ запускають SDDM, але
системний менеджер служб - GNU Shepherd, а не systemd. Тому systemd drop-in
╕ shell helper з Omarchy переносити буквально не можна. Спочатку потр╕бен
окремий acceptance-сценар╕й для late-KMS: перев╕рити, чи справд╕ наш порядок
запуску допуска╓ гонку, чи стаб╕льн╕ DRM node та seat, ╕ чи збер╕га╓ться
first-boot autologin. Якщо проблема в╕дтворю╓ться, реал╕зац╕я ма╓ бути
Shepherd-native, под╕╓вою та bounded; в╕дсутн╕сть апаратного драйвера мусить
залишати працездатний консольний fallback.

**Статус WSM - `not-covered`, не "дефект знайдено".** Поточн╕ тести не
в╕дтворюють simpledrm -> native DRM hand-off, а QEMU boot marker доводить лише
досягнення системою marker service, не готовн╕сть граф╕чного seat або SDDM.
Для зм╕ни статусу потр╕бн╕ окрем╕ behavioral/VM тести та перев╕рка на
конф╕гурац╕╖ з п╕зн╕м KMS; це не можна вивести з наявност╕ SDDM чи DRM
драйвера у package closure.

## Оновлення: Omarchy rollcall ╕ межа м╕ж inventory та функц╕ональною перев╕ркою, 25 листопада 2026

Upstream PR [omacom/omarchy#20107](https://github.com/omacom/omarchy/pull/20107)
додало команду `omarchy rollcall`: локальний read-only зв╕т для Wi-Fi, Bluetooth,
ауд╕овиходу, вбудованого м╕крофона, панел╕ й п╕дсв╕чування, touchpad, GPU
rendering, батаре╖ та невдалих системних служб. Кожна перев╕рка ма╓ окремий
результат `pass`, `fail` або `skip` ╕з причиною; в╕дсутн╓ обладнання не ╓
помилкою, а вимкнене користувачем рад╕о або в╕дсутня на цьому тип╕ машини
функц╕я не перетворю╓ться на негативний verdict.

Ключовий прийом - визначати присутн╕сть ╕з bus/device topology, а не з
╕нтерфейсу, який з'явля╓ться лише п╕сля усп╕шного завантаження драйвера.
Наприклад, Wi-Fi адаптер без мережевого ╕нтерфейсу все одно ╓ присутн╕м
пристро╓м ╕ може бути позначений як несправний, а не в╕дсутн╕й. Команда не
потребу╓ root, не зм╕ню╓ стан пристро╖в, виводить JSON ╕ редагу╓ host name,
username та MAC-адреси. У PR окремо в╕дкладен╕ повторн╕ перев╕рки п╕сля
suspend/resume та централ╕зоване збирання зв╕т╕в.

**Що WSM уже ма╓:** `wsm-hwcheck` чита╓ sysfs/procfs, перел╕чу╓ PCI/USB,
storage та display devices, окремо ф╕ксу╓ driver binding, module/alias
кандидат╕в ╕ runtime firmware facts. Зв╕т локальний; тести забороняють
мережеве вивантаження та чутлив╕ host identifiers.

**Чого WSM не ма╓:** поточний collector не викону╓ functional checks
ауд╕о, м╕крофона, Wi-Fi connectivity, Bluetooth input, touchpad,
backlight, battery discharge або GPU rendering. Для спостережених
пристро╖в `functional_tests` лиша╓ться порожн╕м. Це правильна межа
╕нвентаризац╕йного preflight, а не доказ того, що функц╕я працю╓.

**Що запозичу╓мо:** у майбутньому окремий `wsm-rollcall`/diagnostic mode
може запускати лише явно запитан╕ read-only функц╕ональн╕ checks ╕ повертати
для кожно╖ пари "функц╕я x пристр╕й" `pass/fail/skip` ╕з причиною. Наявн╕сть
треба визначати незалежно в╕д працездатного ╕нтерфейсу; в╕дсутн╓ обладнання
та user-disabled стан - це `skip`, а не `fail`. Жодного автоматичного
вмикання рад╕о, програвання тестового звуку, зм╕ни яскравост╕, запуску
suspend, мережевого upload чи privilege escalation за замовчуванням.

**Статус WSM - `partial`.** Наявний evidence inventory не можна п╕двищувати
до `certified` або називати функц╕ональною сум╕сн╕стю. Functional-test logs
мають лишатися окремим артефактом ╕ бути прив'язан╕ до конкретно╖ функц╕╖
та пристрою; сам факт driver binding або запис у `wsm-hwcheck` цього не
зам╕ню╓.

Джерело: [Omarchy rollcall upstream report, 25.11.2026](https://omarchyupstream.com/2026-11-25/omarchy-rollcall-adds-a-read-only-hardware-report-for-bug-reports-5699273a8ca8/).
