# Матриця сценар╕╖в ╕нсталяц╕╖ та достатност╕ апаратних доказ╕в

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХ╤В / LEGACY - стан 2026-12-17.** Цей документ опису╓ попередню Guix System/Linux-libre, Python та/або Calamares/CLI/TUI л╕н╕ю. Ц╕ backend-и, runtime й frontend-и не ╓ активним продуктом, build path, package manager або required CI. Увесь текст нижче, включно з╕ статусами, командами, тестами й вимогами, збережено для ╕стор╕╖ та provenance; в╕н не ╓ чинною специф╕кац╕╓ю й не повинен виконуватися чи в╕дновлюватися.
>
> **Актуальна межа:** user-facing ╕нсталятор - в╕кна FPC ~Вишн╕~; нин╕ це read-only preview без повного production lifecycle та без destructive APPLY на ф╕зичн╕ диски. Див. [INSTALLER-UI.md](INSTALLER-UI.md) та наступн╕ кроки [#1651-#1655](https://github.com/juv4uk/wsm-desktop/issues/1651). Не плутати ц╕ ╕сторичн╕ вимоги з чинною реал╕зац╕╓ю.

- Арх╕вний статус: **historical policy draft for the previous Linux/Guix live-installer model**
- Пов'язано: [#3 - hardware preflight](https://github.com/juv4uk/wsm-desktop/issues/3), [#5 - report schema](https://github.com/juv4uk/wsm-desktop/issues/5), [#6 - collector](https://github.com/juv4uk/wsm-desktop/issues/6), [#12 - handoff contract](https://github.com/juv4uk/wsm-desktop/issues/12), [#13 - read-only installer prototype](https://github.com/juv4uk/wsm-desktop/issues/13), [#14 - QEMU harness](https://github.com/juv4uk/wsm-desktop/issues/14), [#16 - driver/runtime firmware evidence](https://github.com/juv4uk/wsm-desktop/issues/16), [#18 - topology](https://github.com/juv4uk/wsm-desktop/issues/18), [#24 - this task](https://github.com/juv4uk/wsm-desktop/issues/24)
- Вх╕дна модель: Hardware Evidence Report schema v1.0.0 та inventory-only collector v0.1.0 з PR #9

## 1. Призначення

Цей документ визнача╓, коли апаратних доказ╕в достатньо для конкретного сценар╕ю ╕нсталяц╕╖. В╕н не визнача╓ загальну ~сум╕сн╕сть комп'ютера~ одним балом ╕ не дозволя╓ трактувати в╕дсутн╕сть запису як доказ в╕дсутност╕ пристрою.

Ключове правило:

> **Достатн╕сть доказ╕в завжди залежить в╕д сценар╕ю.** Нев╕домий Wi-Fi не блоку╓ offline-╕нсталяц╕ю. Нев╕домий шлях введення може блокувати локальну ╕нтерактивну ╕нсталяц╕ю, але не обов'язково в╕ддалений сценар╕й ╕з незалежно перев╕реним каналом керування.

Матриця ╓ пол╕тикою над наявною схемою. Вона не дода╓ пол╕в до schema v1.0.0 ╕ не зм╕ню╓ producer-owned код #5/#6. Якщо для безпечного р╕шення браку╓ даних, результат залиша╓ться `unknown` / `not-collected`, а необх╕дне розширення оформлю╓ться окремою верс╕╓ю схеми.

## 2. Р╕вн╕ доказ╕в - не зм╕шувати

| Р╕вень | Що можна стверджувати | Чого це не доводить |
| --- | --- | --- |
| **Discovered** | Ядро або collector побачив пристр╕й у конкретному джерел╕ | Що ╓ драйвер, firmware або працездатна функц╕я |
| **Driver-bound** | У момент спостереження пристр╕й прив'язаний до драйвера | Що драйвер усп╕шно викону╓ потр╕бну функц╕ю |
| **Firmware evidence** | ╢ конкретний runtime-стан або пов╕домлення ядра про firmware | Що firmware присутня у live image, initrd чи майбутн╕й систем╕ |
| **Functional test** | Конкретний тест функц╕╖ завершився з указаним результатом | Що вс╕ ╕нш╕ функц╕╖ пристрою працюють |
| **User-confirmed path** | Користувач п╕дтвердив практичну придатн╕сть конкретного шляху в ц╕й live-сес╕╖ | Що цей шлях гарантовано працюватиме п╕сля ╕нсталяц╕╖ або з ╕ншим ядром |

Ус╕ твердження мають збер╕гати джерело, час, метод ╕ меж╕ спостереження. `functional_tests.status = passed` дозволений лише для фактично виконаного тесту з описаним методом. Читання sysfs/DRM connector state - inventory observation, а не автоматично end-to-end test.

## 3. Семантика в╕дсутн╕х даних

Розр╕зняти чотири випадки:

1. **Пристр╕й присутн╕й ╕ виявлений** - у report ╓ device record з `discovery_status = discovered`.
2. **Пристр╕й явно не виявлений у межах задекларованого покриття** - допустиме лише тод╕, коли collector справд╕ перев╕рив в╕дпов╕дне джерело/клас пристро╖в ╕ це покриття задокументоване.
3. **Пристр╕й або функц╕я нев╕дом╕** - запис ма╓ `unknown`, або доказу недостатньо.
4. **Клас/функц╕я не збиралися** - `not-collected` на р╕вн╕ пояснення/результату сценар╕ю; не п╕дм╕няти цим `not-detected`.

У schema v1.0.0 нема╓ повного coverage manifest для кожного класу пристро╖в. Наявн╕сть collector у `collectors[]` ╕ його `scope` сама по соб╕ не доводить, що в╕н перев╕рив input events, мережеву доступн╕сть, фактичне в╕дтворення ауд╕о чи запис на диск. Тому v1 consumer не повинен виводити ~пристрою нема╓~ з порожнього або неповного списку.

Якщо потр╕бний сценар╕ю клас не покритий поточним collector-ом, результат - **unknown/not-collected**, а не ready ╕ не несум╕сний. UI ма╓ пояснити, який доказ в╕дсутн╕й ╕ як користувач може перев╕рити альтернативний шлях.

## 4. Матриця сценар╕╖в

### 4.1 Локальна ╕нтерактивна ╕нсталяц╕я

| Capability | М╕н╕мум для продовження | Якщо доказу нема╓ |
| --- | --- | --- |
| Поточний live boot | Поточна сес╕я справд╕ завантажилася; заф╕ксован╕ арх╕тектура, kernel release ╕ boot mode | Не робити висновок про п╕дтримку майбутнього bootloader |
| Display | Виявлений connected DRM connector та активний mode - початковий inventory evidence; користувач п╕дтверджу╓, що бачить ╕ може читати ╕нтерфейс | Hard-stop для локального ╕нтерактивного сценар╕ю, доки не обрано перев╕рений альтернативний display/control path |
| Input | Користувач п╕дтверджу╓ фактичну д╕ю через keyboard/mouse/touch або ╕нший input path у live-сес╕╖ | Hard-stop для локального ╕нтерактивного сценар╕ю; просте виявлення USB/HID-пристрою недостатн╓ |
| Storage target | Користувач окремо вибира╓ ц╕ль; ╖╖ identity перев╕ря╓ться безпосередньо перед будь-якою операц╕╓ю запису | Не створювати п╕дтверджуваний destructive plan без однозначно╖ ц╕л╕ |
| Runtime firmware | Для функц╕╖, обов'язково╖ цьому сценар╕ю, `missing` / `load-error` - blocker; `unknown` / `available-not-confirmed-loaded` - warning/unknown залежно в╕д альтернативи | Не робити глобального висновку про всю систему |

### 4.2 Offline-╕нсталяц╕я

| Capability | М╕н╕мум для продовження | Якщо доказу нема╓ |
| --- | --- | --- |
| Local control | Т╕ сам╕ перев╕рен╕ display та input шляхи, що й для локально╖ ╕нтерактивно╖ ╕нсталяц╕╖ | Hard-stop, якщо нема╓ альтернативного керування |
| Storage target | Окремий виб╕р ╕ повторна перев╕рка ц╕л╕ перед записом | Hard-stop для destructive phase |
| Offline software closure | Потр╕бн╕ пакети, firmware та backend inputs мають бути доступн╕ локально в live image/cache або в ╕ншому явно обраному локальному джерел╕ | Це **software/artifact readiness**, не hardware discovery; якщо closure не перев╕рена, не об╕цяти завершення offline deployment |
| Network | Не ╓ обов'язковою умовою | Нев╕домий або в╕дсутн╕й Wi-Fi/Ethernet - не blocker |

В╕дсутн╕сть мереж╕ не повинна перетворюватися на негативну оц╕нку сум╕сност╕ пристрою, якщо сценар╕й offline ╕ потр╕бн╕ артефакти вже доступн╕.

### 4.3 Network-assisted ╕нсталяц╕я

| Capability | М╕н╕мум для продовження | Якщо доказу нема╓ |
| --- | --- | --- |
| Local control | Перев╕рен╕ display та input шляхи або ╕нший явно визначений control path | Hard-stop, якщо користувач не може керувати процесом |
| Network interface | Виявлений ╕нтерфейс ╕ driver binding - лише початков╕ докази | Не вважати це п╕дтвердженням доступу до мереж╕ |
| Network connectivity | Окремий read-only connectivity test до потр╕бного endpoint/repository з timestamp та результатом | Warning або hard-stop саме для network-assisted сценар╕ю; запропонувати offline fallback, якщо в╕н справд╕ доступний |
| Repository/artifact readiness | Перев╕рена доступн╕сть потр╕бних канал╕в, п╕дпис╕в, substitute endpoints та inputs | Hardware report не може п╕дтвердити це самост╕йно; backend/software preflight ма╓ надати окремий доказ |

Link state, DHCP address або наявн╕сть драйвера не доводять доступн╕сть конкретного сервера, DNS, TLS чи substitute. Не запускати мережев╕ перев╕рки автоматично в режим╕, який заявлений як strict offline; така перев╕рка ма╓ бути явно обрана.

### 4.4 Headless / remote install

Цей сценар╕й не вважа╓ться п╕дтриманим лише тому, що у зв╕т╕ ╓ Ethernet або Wi-Fi. Потр╕бен окремо визначений ╕ перев╕рений канал керування (наприклад, serial console або remote session), його автентиф╕кац╕я та доступн╕сть у поточн╕й live-сес╕╖. До появи такого контракту headless/remote - **unsupported/unknown**, а не автоматична альтернатива в╕дсутньому display/input.

## 5. Storage: inventory не ╓ дозволом на запис

Hardware collector може ╕нвентаризувати контролери та block devices. Це не означа╓, що в╕н може вибрати target або перев╕рити безпечн╕сть знищення даних.

- Не вибирати ~перший диск~, `/dev/sda`, найб╕льший диск або попередн╕й target автоматично.
- Не трактувати наявн╕сть block device як згоду на його використання.
- Dry-run не в╕дкрива╓ block device для запису, не монту╓ його для запису, не викону╓ partition/mkfs/bootloader операц╕й.
- Виб╕р користувача ма╓ бути прив'язаний до короткоживучо╖ локально╖ target identity.
- Перед першою mutation target identity перев╕ря╓ться повторно; зм╕на або неоднозначн╕сть анулю╓ п╕дтвердження.
- Target identity не виноситься в публ╕чний report або звичайн╕ логи; збер╕гати лише необх╕дний локальний контекст ╕з privacy controls.

Поле `criticality = storage-install-target` у report не зам╕ню╓ цей окремий процес вибору та revalidation.

## 6. Firmware та package-source policy

Firmware ма╓ щонайменше три р╕зн╕ питання:

1. Чи потребу╓ конкретна функц╕я firmware ╕ чи було заф╕ксовано runtime load result у поточн╕й live-сес╕╖?
2. Чи входить потр╕бний файл/пакет у live image та initrd на момент probe?
3. Чи буде firmware доступна в ц╕льов╕й систем╕ п╕сля встановлення?

Позитивна в╕дпов╕дь на одне питання не доводить ╕нш╕. Пакет у package index або у майбутн╕й target closure не доводить, що live kernel уже мав його п╕д час ╕н╕ц╕ал╕зац╕╖ пристрою.

WSM спершу повторно використову╓ п╕дтримуван╕ upstream kernel/driver/firmware packages ╕ штатн╕ Guix sources/substitutes для першого preview; Nix/NixOS залиша╓ться досл╕дженням ╕ не ╓ доступним installer backend-ом. Не комп╕лювати драйвери вручну та не завантажувати дов╕льн╕ binaries лише для перетворення unknown на ready. Nonfree firmware, якщо вона потр╕бна, ма╓ бути явно позначена за л╕ценз╕йною пол╕тикою та окремо п╕дтверджена для live image, initrd ╕ target system.

## 7. Правила для #13: plan eligibility

Для першого CLI прототипу:

- Усп╕шна JSON Schema validation - необх╕дна, але недостатня умова для сценар╕ю.
- В╕дсутн╕й record не можна трактувати як усп╕шно перев╕рену capability.
- Наявний record з `discovery_status = unknown` або в╕дсутн╕й evidence coverage да╓ unknown, а не ready.
- Hard-stop застосову╓ться лише до capability, обов'язково╖ для явно вибраного сценар╕ю, ╕ ма╓ reason code та evidence reference.
- Якщо CLI ще не прийма╓ сценар╕й явно, в╕н повинен називати результат **diagnostic draft only** ╕ не позиц╕онувати його як п╕дтвердження готовност╕ до ╕нсталяц╕╖.
- Перший preview ма╓ лише backend ID `guix-system`; майбутн╕й backend, якщо його окремо приймуть, матиме власний ID та deployment path. Виб╕р backend не зм╕ню╓ hardware evidence.
- Draft plan не м╕стить дозволу на mutation. Fresh report не зам╕ню╓ target revalidation.

### 7.1 Рекомендован╕ reason codes

| Code | Значення |
| --- | --- |
| `SCENARIO_NOT_SELECTED` | Не визначено, як╕ capabilities обов'язков╕ |
| `CAPABILITY_NOT_COLLECTED` | Поточний collector не доводить потр╕бну capability |
| `CRITICAL_DEVICE_UNKNOWN` | Пристр╕й ╕сну╓ у зв╕т╕, але його discovery state unknown |
| `DISPLAY_PATH_UNCONFIRMED` | Не п╕дтверджено придатний display/control path |
| `INPUT_PATH_UNCONFIRMED` | Не п╕дтверджено придатний input/control path |
| `NETWORK_PATH_UNTESTED` | Для network-assisted сценар╕ю нема╓ connectivity evidence |
| `OFFLINE_CLOSURE_UNVERIFIED` | Не доведено доступн╕сть необх╕дних локальних deployment artifacts |
| `TARGET_NOT_SELECTED` | Користувач ще не вибрав ц╕льовий диск |
| `TARGET_IDENTITY_STALE` | Target identity зм╕нилася п╕сля перегляду/п╕дтвердження |
| `REQUIRED_FIRMWARE_FAILED` | Для потр╕бно╖ сценар╕ю функц╕╖ заф╕ксовано missing/load-error |

Це policy vocabulary для д╕агностики, а не вимога додати вс╕ коди до schema v1.0.0.

## 8. Синтетичн╕ acceptance cases для #13/#14

| Case | Input condition | Expected result |
| --- | --- | --- |
| A | Report вал╕дний; сценар╕й local-interactive; display та input п╕дтверджен╕; target ще не вибраний | Можна показати preflight summary, але не destructive plan |
| B | GPU та DRM connector виявлен╕, але input class не збирався | `CAPABILITY_NOT_COLLECTED` / unknown; не вигадувати input failure чи readiness |
| C | Display connector connected, active mode ╓, але користувач не п╕дтвердив читабельн╕сть UI | Display detected, usability unconfirmed; local-interactive не ready |
| D | Wi-Fi unknown; сценар╕й offline; потр╕бна local software closure п╕дтверджена | Wi-Fi не блоку╓ сценар╕й |
| E | Ethernet driver bound, але connectivity test не виконувався; сценар╕й network-assisted | `NETWORK_PATH_UNTESTED`; offline fallback може бути запропонований лише якщо closure п╕дтверджена |
| F | Storage device enumerated, але target не обраний | `TARGET_NOT_SELECTED`; не вибирати диск автоматично |
| G | Target identity зм╕нилася п╕сля review | Confirmation invalidated; нуль backend apply calls |
| H | Required runtime firmware = load-error на обов'язковому для сценар╕ю пристро╖ | Hard-stop для ц╕╓╖ capability; не оголошувати всю систему несум╕сною |
| I | Firmware package candidate ╓, runtime load evidence в╕дсутн╕й | Unknown/available-not-confirmed-loaded; не заявляти loaded |
| J | Headless сценар╕й без перев╕реного remote control channel | Unsupported/unknown; мережевий ╕нтерфейс сам по соб╕ недостатн╕й |

Ус╕ unit cases мають використовувати synthetic fixtures ╕ не потребують root, реального hardware, мереж╕ або ф╕зичного диска. QEMU harness #14 перев╕ря╓ лише disposable VM ╕з qcow2 та без host block-device passthrough.

## 9. Поточн╕ обмеження

- Schema v1.0.0 не ма╓ повного coverage manifest ╕ relationship graph.
- Collector v0.1.0 ╓ inventory-only; в╕н не доводить повну працездатн╕сть input, network connectivity, audio, suspend/resume або storage write path.
- USB parent/interface, GPU/connector/monitor та ╕нш╕ в╕дсутн╕ topology edges залишаються unknown до верс╕йованого розширення #18/#5.
- Наявн╕сть firmware file/package не доводить усп╕шне runtime завантаження або включення в live image/initrd.
- Поточна policy matrix не ╓ сертиф╕кац╕╓ю конкретного ПК ╕ не зам╕ню╓ hardware tests #8.

**Висновок:** WSM ма╓ в╕дпов╕дати не на абстрактне ~чи сум╕сний цей комп'ютер?~, а на точн╕ше питання: ~чи достатньо перев╕рених доказ╕в для цього конкретного способу ╕нсталяц╕╖, у ц╕й live-сес╕╖, з цими доступними альтернативами?~

Протоколи перев╕рки окремих клас╕в сценар╕╖в: [DISPLAY-COMPATIBILITY.md](testing/DISPLAY-COMPATIBILITY.md), [NETWORK-READINESS.md](testing/NETWORK-READINESS.md), [PCIE-LINK-HEALTH.md](testing/PCIE-LINK-HEALTH.md).
