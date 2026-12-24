# Контракт господаря: п'ять модулів FPC/WASI

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **оголошено з джерела; жоден модуль не збирався і не запускався**
- Джерело: `tools/pascal/`, конфігурація `-dWSM_WASI` кожного файлу
- Рівні: `witness` (`wsm-classify`, `wsm-partition`, `wsm-profile`,
  `wsm-install`), `collector` (`wsm-preflight`)
- Попередній документ: [WASI.md](WASI.md)
- Оголошені імпорти: [wasi-capabilities.json](../tools/pascal/wasi-capabilities.json)

## Що це за документ і чим він не є

[WASI.md](WASI.md) відповідає на питання "чи можна це зібрати під WASI і якого
рівня сягає кожен модуль". Він не відповідає на наступне питання, а без нього
зібраний модуль нікому не потрібен: **як господареві його запустити і що він
отримає назад**. Цей документ - саме та відповідь, по одному розділу на модуль.

Три застереження, без яких документ читався б як звіт про роботу:

1. **Нічого не збиралося.** `ppcrosswasm32` у проєкті не існує, жодного `.wasm`
   з цих п'яти програм не було отримано. Тому все нижче - читання джерела:
   рядки під `{$ifdef WSM_WASI}`. Це не стенограма запуску.
2. **Приклади виведені з джерела, а не записані з екрана.** JSON у прикладах
   зібраний з тих самих `Write(...)`-викликів, що його друкують; у
   `tools/pascal/expected/` лежить лише фікстура для `wsm-partition`, і вона
   теж ніколи не звірялася з реальним запуском (див. `wasi-smoke` у
   [Makefile](../tools/pascal/Makefile)).
3. **Де джерело не вирішує питання, документ каже "не визначено"** і не обирає
   за нього. Перелік таких питань - в кінці, одним списком.

Шостий модуль, `wsm-hwcheck`, сюди не входить: він `blocked`, бо перелічує
`/sys/bus/pci/devices` через `FindFirst`/`FindNext`, тобто потребує
`fd_readdir`, забороненого в `collector` і відсутнього у `witness`. Що з цього
випливає для господаря - у розділі "Що господар мусить подати".

## Три форми входу, а не одна

П'ять модулів читають stdin трьома різними способами. Це не недогляд і не
стилістична дрібниця: господареві, який пише один раннер на всі п'ять, треба
знати, що їх три, а не вигадувати спільний формат, якого не існує.

<!-- host-contract:shapes options-line key-value json-document -->

| Форма | Ідентифікатор | Хто | Граматика |
| --- | --- | --- | --- |
| рядок опцій | `options-line` | `wsm-partition` | один рядок, токени через пробіл, без лапок |
| документ `ключ значення` | `key-value` | `wsm-preflight`, `wsm-install` | рядок на факт, ключ і значення через перший пробіл |
| JSON-документ | `json-document` | `wsm-classify`, `wsm-profile` | весь stdin - один JSON-об'єкт |

Спільного між трьома формами рівно одне: вхід приходить на stdin і читається
до `EOF`. Ні argv, ні змінних середовища, ні `clock_*`, ні `random_get` жоден із
п'яти не читає - це видно з `imports` кожного модуля в маніфесті, і саме тому
всі п'ять укладаються в `witness` або `collector`.

## Модуль `wsm-classify`

<!-- host-contract:module wsm-classify -->
<!-- host-contract:shape json-document -->
<!-- host-contract:stdin-tokens -->
<!-- host-contract:exit-codes 0 4 -->
<!-- host-contract:preopen no -->

**Що робить.** Читає звіт про апаратуру і друкує діагностичний підсумок по
одинадцяти підсистемах. Нічого не запускає, нічого не відкриває.

**Вхід** (`json-document`). Весь stdin - один JSON-об'єкт. Токенів немає: граматика це сам
документ, а не рядок опцій. Джерело перевіряє рівно дві речі:

- stdin мусить розбиратися як JSON і корінь мусить бути об'єктом;
- у корені мусить бути ключ `devices`, і його значення мусить бути масивом.

Більше **нічого** не перевіряється. Поле `schema` звіту не читається взагалі,
версія звіту не звіряється, зайві ключі ігноруються. Кожен елемент `devices`,
що не є об'єктом, пропускається мовчки. З цього випливає, що модуль прийме
звіт будь-якої версії з масивом `devices` - це факт джерела, а не дозвіл.

**Відмова.** Усі чотири відмови мають той самий код і різний текст на stderr:

| Умова | stderr | Код |
| --- | --- | --- |
| stdin не розбирається як JSON | `wsm-classify: report is not valid JSON: <повідомлення>` | 4 |
| корінь не об'єкт | `wsm-classify: report is not a JSON object` | 4 |
| немає ключа `devices` | `wsm-classify: report has no devices array` | 4 |
| `devices` не масив | `wsm-classify: devices is not an array` | 4 |

Порожній stdin - це не окремий випадок: порожній текст не розбирається як JSON,
тому відмова та сама, код 4.

**Вихід.** Один рядок JSON, одинадцять підсистем у фіксованому порядку
(`cpu`, `memory`, `storage`, `graphics`, `network`, `audio`, `bluetooth`,
`input`, `usb`, `camera`, `other`). Приклад нижче скорочено до двох підсистем
із одинадцяти - `counts` у ньому відповідає показаному, а не повному набору:

```json
{"schema":"wsm-hardware-classification/2","subsystems":[{"subsystem":"cpu","level":"KNOWN","observation":"device-records-present","evidence_states":["0000:00:00.0=driver-bound-not-tested"]},{"subsystem":"memory","level":"UNKNOWN","observation":"no-device-record","evidence_states":[]}],"counts":{"CERTIFIED":0,"KNOWN":1,"UNKNOWN":1},"note":"Diagnostic summary only. Report v1 has no complete coverage manifest; functional-test results apply only to their named capability. This summary does not authorise a plan."}
```

Поля, по одному:

| Поле | Значення |
| --- | --- |
| `schema` | константа `wsm-hardware-classification/2` |
| `subsystems[].subsystem` | назва підсистеми з константи `Subsystems` |
| `subsystems[].level` | `KNOWN` або `UNKNOWN` |
| `subsystems[].observation` | `device-records-present` або `no-device-record` |
| `subsystems[].evidence_states[]` | рядки `"<device_id>=<стан>"`; порожній масив, якщо пристроїв немає |
| `counts.CERTIFIED` | завжди `0` - константа в коді, не обчислення |
| `counts.KNOWN` / `counts.UNKNOWN` | лічильники підсистем |
| `note` | фіксований текст, наведений вище |

Підсистема стає `KNOWN`, лише коли кожен її пристрій у стані
`driver-bound-not-tested` або `candidate-only` і жоден функціональний тест не
має `failed`. `CERTIFIED` не може стати ненульовим: у звіті v1 немає маніфесту
покриття.

**Коди виходу:** `0` - підсумок виведено; `4` - вхід не є прийнятним JSON-звітом.

**Preopen не потрібен.** Модуль не відкриває жодного шляху: імпорти - рівно
`fd_read`, `fd_write`, `proc_exit`.

## Модуль `wsm-partition`

<!-- host-contract:module wsm-partition -->
<!-- host-contract:shape options-line -->
<!-- host-contract:stdin-tokens --disk --size --firmware --ack --expected-size --holds-running-system -->
<!-- host-contract:exit-codes 0 2 10 -->
<!-- host-contract:preopen no -->

**Що робить.** Планує розмітку диска і друкує команди `sgdisk` як дані. Сам
`sgdisk` не запускає, блочного пристрою не відкриває, нічого не пише.

**Вхід** (`options-line`). Рівно один рядок, токени через пробіл, без лапок і без екранування.
Порожні токени (подвійні пробіли) пропускаються. Прийняті токени - шість, і
кожен або бере значення з наступного токена, або є прапорцем:

| Токен | Значення | Обов'язковий |
| --- | --- | --- |
| `--disk` | шлях цілого блочного пристрою | так |
| `--size` | розмір у байтах, ціле | так (мусить бути > 0) |
| `--firmware` | `uefi` або `bios` | так |
| `--ack` | шлях, що мусить точно збігатися з `--disk` | фактично так: без нього відмова `disk.acknowledgement` |
| `--expected-size` | очікуваний розмір у байтах | ні; `0` означає "не подано" |
| `--holds-running-system` | прапорець, без значення | ні |

Приклад входу (це той самий рядок, що `WASI_SMOKE_INPUT` у
[Makefile](../tools/pascal/Makefile)):

```
--disk /dev/nvme0n1 --size 1000204886016 --firmware uefi --ack /dev/nvme0n1
```

Значення з пробілом подати неможливо: розбір простий, і джерело каже це прямо в
коментарі - якщо колись з'явиться таке значення, "це треба буде вирішувати
явно, а не мовчки". Це питання лишається відкритим (див. кінець документа).

`--size` і `--expected-size` читаються через `StrToInt64Def(..., 0)`, тому
нечислове значення не є окремою помилкою: воно стає `0`. Для `--size` це дає
відмову "потрібен `--size`" з кодом 2; для `--expected-size` - тихе "не
подано", тобто перевірка дрейфу розміру просто не виконується.

**Відмова.** Два різні класи, і різниця між ними для господаря важлива: код 2 -
це "вхід незрозумілий", код 10 - це "вхід зрозумілий, але операцію відхилено".

| Умова | stderr | Код |
| --- | --- | --- |
| stdin порожній (немає жодного рядка) | підказка `usage: wsm-partition ...` + `(options come on one stdin line)` | 2 |
| токен-опція стоїть останнім, без значення | `wsm-partition: option <токен> needs a value` | 2 |
| токен не з шести наведених | `wsm-partition: unknown option <токен>` | 2 |
| немає `--disk`, або `--size` <= 0, або немає `--firmware` | підказка `usage: wsm-partition ...` | 2 |
| шлях не є цілим блочним пристроєм | `refused:disk.path: '<шлях>' is not a whole block device; ...` | 10 |
| `--firmware` не `uefi` і не `bios` | `refused:disk.firmware: ...` | 10 |
| подано `--holds-running-system` | `refused:disk.running-system: ...` | 10 |
| диск менший за мінімальну розмітку | `refused:disk.too-small: ...` | 10 |
| `--ack` не збігається з `--disk` | `refused:disk.acknowledgement: ...` | 10 |
| дрейф розміру понад 2 % | `refused:disk.size-drift: ...` | 10 |

Порядок відмов не випадковий і його варто зберегти в раннері: спершу
`disk.path`, далі `disk.firmware`, `disk.running-system`, `disk.too-small`,
`disk.acknowledgement`, `disk.size-drift`. Найдешевша і найнебезпечніша
перевірка стоїть першою, тому той, хто прочитав лише перший рядок stderr,
дізнається найважливіше.

**Вихід.** Один рядок JSON:

```json
{"firmware":"uefi","disk":"/dev/nvme0n1","disk_size_bytes":1000204886016,"partitions":[{"number":1,"start":"1MiB","end":"513MiB","typecode":"ef00","name":"wsm-esp","role":"esp"},{"number":2,"start":"513MiB","end":"0","typecode":"8300","name":"wsm-root","role":"root"}],"commands":[["sgdisk","--zap-all","/dev/nvme0n1"],["sgdisk","--new=1:1MiB:513MiB","--typecode=1:ef00","--change-name=1:wsm-esp","/dev/nvme0n1"],["sgdisk","--new=2:513MiB:0","--typecode=2:8300","--change-name=2:wsm-root","/dev/nvme0n1"]],"executed":false}
```

| Поле | Значення |
| --- | --- |
| `firmware` | те, що прийшло в `--firmware` |
| `disk` | те, що прийшло в `--disk` |
| `disk_size_bytes` | те, що прийшло в `--size`, як число |
| `partitions[].number` | номер розділу, з 1 |
| `partitions[].start` | рядок `"<N>MiB"` |
| `partitions[].end` | рядок `"<N>MiB"`, або `"0"` - це "до кінця диска", саме так це читає `sgdisk` |
| `partitions[].typecode` | код типу GPT: `ef00` (ESP), `ef02` (BIOS boot), `8300` (root) |
| `partitions[].name` | `wsm-esp`, `wsm-bios-boot` або `wsm-root` |
| `partitions[].role` | `esp`, `bios-grub` або `root` |
| `commands[]` | масиви argv: спершу `--zap-all`, далі по одному `--new` на розділ |
| `executed` | завжди `false` - константа в коді |

`uefi` дає два розділи (ESP 512 MiB, далі root), `bios` - два інші (BIOS boot
1 MiB, далі root). `end` - рядок, а не число, і `"0"` тут не "нуль", а маркер
"до кінця"; господар, який розбере це як число, отримає нульовий розділ.

**Коди виходу:** `0` - план виведено; `2` - вхід незрозумілий; `10` - операцію відхилено.

**Preopen не потрібен.** Модуль не відкриває жодного шляху; коментар у
[Makefile](../tools/pascal/Makefile) каже це прямо: "reads no files at all".

## Модуль `wsm-profile`

<!-- host-contract:module wsm-profile -->
<!-- host-contract:shape json-document -->
<!-- host-contract:stdin-tokens -->
<!-- host-contract:exit-codes 0 4 5 -->
<!-- host-contract:preopen no -->

**Що робить.** Вирішує, чи прийнятний пакет доказів. Виконує **семантичні**
перевірки: версія схеми, безпека шляхів, дублікати, наявність хоч одного
`pass`. Не перевіряє SHA-256 - це делегується, і вихід каже про це полем
`digest_verification`.

**Вхід** (`json-document`). Весь stdin - один JSON-об'єкт пакета. Токенів немає. Перевіряється:

| Що | Правило | Наслідок порушення |
| --- | --- | --- |
| `schema` | мусить дорівнювати `wsm-profile-evidence/2` | запис у `problems`, `ok:false`, вихід 5 |
| `profile_source.path` | відносний, без `..`, не абсолютний | запис у `problems` |
| `artifacts[].path` | відносний, без `..`, не абсолютний | запис у `problems` |
| `artifacts[].path` | кожен шлях рівно один раз | запис про дублікат |
| `verified_functions[].status` | хоч один `pass` | запис "no function passed..." |

Невідповідність схеми - єдина перевірка, яка обриває решту: після неї
повертається `False` негайно.

**Відмова.** Три різні коди:

| Умова | stderr | Код |
| --- | --- | --- |
| stdin не розбирається як JSON | `wsm-profile: evidence is not valid JSON: <повідомлення>` | 4 |
| корінь не об'єкт | `wsm-profile: evidence is not a JSON object` | 4 |
| пакет розібрано, але є `problems` | (нічого; вихід у stdout) | 5 |

Тобто код 5 - це не "не зрозумів", а "зрозумів і відхилив"; відмова
повідомляється **документом** у stdout, а не рядком на stderr.

**Вихід.** Один рядок JSON:

```json
{"ok":false,"schema":"wsm-profile-evidence/2","digest_verification":"delegated","artifact_existence":"not-checked","problems":["no function passed: a bundle with only not-assessed entries is a hypothesis, not evidence"]}
```

| Поле | Значення |
| --- | --- |
| `ok` | результат перевірок |
| `schema` | константа `wsm-profile-evidence/2` - те, що модуль підтримує, а не те, що прийшло |
| `digest_verification` | завжди `delegated` |
| `artifact_existence` | завжди `not-checked` - **лише в WASI-збиранні**; у нативному цього поля немає |
| `problems[]` | тексти знайдених проблем; порожній масив, коли все гаразд |

`artifact_existence: "not-checked"` - не прикраса. У WASI-збиранні дерева
пакета немає, `path_filestat_get` відсутній у `witness`, тому існування
оголошених артефактів **не перевіряється**. Мовчазний пропуск виглядав би як
перевірка, що пройшла, тому поле називає це вголос. Господар, якому потрібна
перевірка існування, мусить зробити її сам.

Слово про поле `ok` - те, що джерело **не** вирішує: воно друкується
`Write(Ok)`, де `Ok` - Pascal-`Boolean`, а не рядок `'true'`/`'false'`. Отже
літерал залежить від RTL, а не від цього коду, і жодного запуску, який би його
зафіксував, не було. Господар не повинен розбирати `ok` як суворий JSON-булеан,
поки хтось не збере модуль і не подивиться на байти.

**Коди виходу:** `0` - пакет прийнятний; `4` - вхід не є JSON-об'єктом; `5` - пакет розібрано і відхилено.

**Preopen не потрібен.** У WASI-збиранні не відкривається жоден файл.

## Модуль `wsm-preflight`

<!-- host-contract:module wsm-preflight -->
<!-- host-contract:shape key-value -->
<!-- host-contract:stdin-tokens path uid mount cpu-flags mount-point system-file report -->
<!-- host-contract:exit-codes 0 1 2 6 -->
<!-- host-contract:preopen yes -->

**Що робить.** Відповідає, чи можна взагалі ставити WSM на цю машину, до того
як щось торкнуто. Це єдиний із п'яти, хто сягає `collector`: він перевіряє
існування шляхів (`path_filestat_get`).

**Вхід** (`key-value`). Документ `ключ значення`: один факт на рядок, ключ і значення
розділені **першим** пробілом, значення обрізається з обох боків. Порожні
рядки і рядки, що починаються з `#`, ігноруються. На відміну від
`wsm-partition`, значення **може** містити пробіли - усе після першого пробілу
є значенням.

| Ключ | Обов'язковий | Значення |
| --- | --- | --- |
| `path` | так | каталоги пошуку програм, розділені `:`; порожні елементи пропускаються |
| `uid` | так | десяткове число >= 0; `0` означає "root" |
| `mount` | так, хоч один рядок | одна ціль монтування на рядок; ключ може повторюватися і рядки накопичуються |
| `cpu-flags` | ні | рядок `flags` з `/proc/cpuinfo` |
| `mount-point` | ні | усталене `/mnt` |
| `system-file` | ні | усталене `systems/desktop.scm` |
| `report` | ні | усталене - порожньо; порожнє значення приймається і означає "звіт не подано" |

Приклад (мінімальний: три обов'язкові ключі й нічого більше):

```
path /run/current-system/profile/bin:/usr/bin
uid 0
mount /
```

`report` - єдиний ключ, якому дозволено порожнє значення; решта шість на
порожнє значення відмовляють. Рядок, що складається лише з ключа без пробілу,
теж дає порожнє значення.

**Відмова.** Код 2 на будь-який вхід, якого не можна прийняти, і причина
називається текстом:

| Умова | stderr | Код |
| --- | --- | --- |
| ключ не з семи наведених | `wsm-preflight: unknown host fact: <ключ>` | 2 |
| порожнє значення в будь-якого ключа, крім `report` | `wsm-preflight: the host facts document gives <ключ> no value` | 2 |
| `uid` не десяткове число >= 0 | `wsm-preflight: uid is not a decimal number: <значення>` | 2 |
| немає жодного рядка `path` | `wsm-preflight: no path line; the tool search cannot be reproduced` | 2 |
| немає рядка `uid` | `wsm-preflight: no uid line; root-ness cannot be established` | 2 |
| немає жодного рядка `mount` | `wsm-preflight: no mount line; an existing mount point cannot be ruled out` | 2 |

Обов'язковість `mount` - свідоме рішення, і воно відрізняється від нативного
збирання: на нечитних `/proc/mounts` нативний модуль відповідає "звичайний
каталог", тобто мовчки вважає перевірку пройденою. У WASI-збиранні такої
поведінки не відтворено: без таблиці монтувань - відмова, а не здогад.

**Вихід.** Один рядок JSON, сім критеріїв у фіксованому порядку:

```json
{"schema":"wsm-preflight/1","overall":"fail","criteria":[{"id":"tools","status":"pass","detail":"sgdisk is available"},{"id":"guix","status":"fail","detail":"guix (guix missing) - the install cannot proceed"},{"id":"root","status":"pass","detail":"running as root"},{"id":"mount-point","status":"pass","detail":"/mnt is an ordinary directory"},{"id":"system-file","status":"fail","detail":"systems/desktop.scm does not exist; there is nothing to install"},{"id":"report","status":"not-run","detail":"no hardware report was supplied; the plan is not tied to this machine"},{"id":"isa","status":"not-run","detail":"the host reported no cpuinfo flags; the instruction set is unverified"}],"note":"incomplete is not a pass: a check that did not run proves nothing"}
```

| Поле | Значення |
| --- | --- |
| `schema` | константа `wsm-preflight/1` |
| `overall` | `fail`, `incomplete` або `pass` - правило нижче |
| `criteria[].id` | `tools`, `guix`, `root`, `mount-point`, `system-file`, `report`, `isa` - саме в цьому порядку |
| `criteria[].status` | `pass`, `fail` або `not-run` |
| `criteria[].detail` | текст, екранований для JSON |
| `note` | фіксований текст |

Правило підсумку, яке варто скопіювати точно: будь-який `fail` дає `fail`;
інакше будь-який `not-run` дає `incomplete`; інакше `pass`. `incomplete` - не
`pass`: перевірка, що не відбулася, нічого не доводить.

Що стоїть за кожним id у WASI-збиранні:

| id | `pass` | `fail` / `not-run` |
| --- | --- | --- |
| `tools` | `sgdisk is available` - файл знайдено в `path` | `sgdisk (gptfdisk missing) - the install cannot proceed` |
| `guix` | `guix is available` | `guix (guix missing) - the install cannot proceed` |
| `root` | `running as root` - тобто `uid 0` | `not running as root; formatting and mounting will fail` |
| `mount-point` | `<шлях> is an ordinary directory` | `<шлях> does not exist`, або `<шлях> is already a mount point; the new system would hide under it` |
| `system-file` | `<шлях> is present` | `<шлях> does not exist; there is nothing to install` |
| `report` | `<шлях> is present` | `not-run`: `no hardware report was supplied; ...`; `fail`: `<шлях> was supplied but does not exist` |
| `isa` | `x86_64 long mode is reported by the host cpuinfo flags` | `not-run`: `the host reported no cpuinfo flags; ...`, або `no long-mode flag was found; this reader does not decide 32-bit support` |

Два наслідки, які господар не мусить виводити сам:

- "доступність" `sgdisk` і `guix` означає **лише існування файлу**. Права на
  виконання в WASI немає чого перевіряти, тому `FpAccess` у цій конфігурації не
  викликається взагалі;
- `root` - це твердження хоста, а не вимір гостя: у гостя немає ні облікових
  даних, ні `geteuid(2)`.

**Коди виходу:** `0` - підсумок `pass`; `1` - підсумок `fail`; `2` - вхід незрозумілий; `6` - підсумок `incomplete`.

**Preopen потрібен.** `mount-point`, `system-file` і `report` перевіряються через
`DirectoryExists`/`FileExists`, тобто `path_filestat_get`, а він працює лише в
межах попередньо відкритого каталогу. Який саме каталог відкривати - джерело не
каже (див. відкриті питання). Усталені `mount-point` і `system-file` - це
відносні шляхи (`/mnt` абсолютний, `systems/desktop.scm` відносний), тож без
preopen один із двох усталених шляхів не перевіряється взагалі.

## Модуль `wsm-install`

<!-- host-contract:module wsm-install -->
<!-- host-contract:shape key-value -->
<!-- host-contract:stdin-tokens report mount-point system-file disk size firmware ack -->
<!-- host-contract:exit-codes 0 2 -->
<!-- host-contract:preopen no -->

**Що робить.** У нативному збиранні це фронтенд, що запускає читачів по черзі.
У WASI-збиранні запуску процесів немає ні в одному рівні, тому модуль **не
виконує нікого**: він виводить ту саму послідовність команд, яку нативне
збирання виконало б, і прямо каже, що не виконав жодної.

**Вхід** (`key-value`). Документ `ключ значення`, той самий синтаксис, що в
`wsm-preflight`: ключ і значення через перший пробіл, порожні рядки і рядки з
`#` ігноруються.

| Ключ | Обов'язковий | Усталене | Значення |
| --- | --- | --- | --- |
| `report` | ні | порожньо | шлях до звіту про апаратуру; порожнє значення приймається і означає "звіт не подано" |
| `mount-point` | ні | `/mnt` | каталог монтування |
| `system-file` | ні | `systems/desktop.scm` | файл системи |
| `disk` | ні | порожньо | цільовий пристрій; порожньо означає "розмітку не планувати" |
| `size` | ні | порожньо | розмір у байтах |
| `firmware` | ні | порожньо | `uefi` або `bios` |
| `ack` | ні | порожньо | підтвердження, що називає `disk` |

Приклад (звіт подано, диск - ні, тому кроку `wsm-partition` у плані не буде):

```
report /var/lib/wsm/hardware-report.json
mount-point /mnt
system-file systems/desktop.scm
```

**Відмова.** Один код, два приводи:

| Умова | stderr | Код |
| --- | --- | --- |
| ключ не з семи наведених | `wsm-install: unknown option: <ключ>` | 2 |
| порожнє значення в будь-якого ключа, крім `report` | `wsm-install: the options document gives <ключ> no value` | 2 |

Порожній stdin - не відмова: усі сім ключів мають усталені значення, тож
порожній документ дає план із двох кроків (`wsm-preflight`, `wsm-hwcheck`).

**Вихід.** Один рядок JSON:

```json
{"schema":"wsm-install-plan/1","overall":"planned","applied":false,"executed":false,"steps":[{"step":"wsm-preflight","exit":null,"output":"","status":"not-executed","runs_if":"always","command":["wsm-preflight","--mount-point","/mnt","--system-file","systems/desktop.scm","--report",""]},{"step":"wsm-hwcheck","exit":null,"output":"","status":"not-executed","runs_if":"no report was supplied and preflight exited 0","command":["wsm-hwcheck"]}],"note":"Nothing was run and nothing was applied. These are the commands the native build would execute, in order; the gate that decides each step was not evaluated."}
```

| Поле | Значення |
| --- | --- |
| `schema` | константа `wsm-install-plan/1` |
| `overall` | завжди `planned` - нативне збирання друкує `ok` або `refused`, а обидва стверджують, що читачі вже відповіли |
| `applied` | завжди `false` |
| `executed` | завжди `false` |
| `steps[].step` | ім'я програми **з префіксом** `wsm-`: `wsm-preflight`, `wsm-hwcheck`, `wsm-classify`, `wsm-partition` |
| `steps[].exit` | завжди `null` - коду виходу не існує |
| `steps[].output` | завжди порожній рядок |
| `steps[].status` | завжди `not-executed` |
| `steps[].runs_if` | умова, за якої нативне збирання виконало б крок; **не обчислена** |
| `steps[].command` | точний argv, який нативне збирання передало б у `TProcess` |
| `note` | фіксований текст |

Дві дрібниці, які господар помітить одразу і які не є помилками:

- `steps[].step` несе повне ім'я `wsm-preflight`, а нативне збирання записує
  коротке `preflight`. Розбіжність у стилі між двома конфігураціями, не в
  семантиці;
- `command` містить **порожні** аргументи, коли значення не подано:
  `--report ""`, `--size ""`. Це навмисно: нативне збирання передає їх завжди,
  і план, що їх пропустив, описував би інший виклик.

Наслідок, який варто назвати: план може містити виклик, який читач **відхилив
би**. Якщо подати `disk` без `size` і `ack`, крок `wsm-partition` усе одно буде
в плані з порожніми аргументами, а `wsm-partition` на такому вході відмовив би з
кодом 2. План нічого не обіцяє про успіх - він описує виклик.

**Код виходу 0 означає "план виведено", а не "інсталяцію зроблено".** Читати
треба `executed`, а не код.

**Коди виходу:** `0` - план виведено; `2` - вхід незрозумілий.

**Preopen не потрібен.** Модуль не відкриває жодного шляху: `FileExists` і
`ParamStr(0)`, з яких будувався `SiblingPath`, лишилися в нативному збиранні.

## Ланцюг: порядок, який виводить `wsm-install`

<!-- host-contract:chain wsm-preflight=GateAlways wsm-hwcheck=GateProbe wsm-classify=GateClassify wsm-partition=GateLayout -->

Порядок у плані - це і є правило безпеки, тому він не "приблизно такий":
`wsm-preflight` завжди перший, далі `wsm-hwcheck` **або** `wsm-classify`,
останнім `wsm-partition`.

| # | Крок | Умова (`runs_if`) | Коли з'являється | argv у плані |
| --- | --- | --- | --- | --- |
| 1 | `wsm-preflight` | `always` | завжди | `--mount-point <MP> --system-file <SF> --report <RP>` |
| 2 | `wsm-hwcheck` | `no report was supplied and preflight exited 0` | лише коли `report` порожній | (без аргументів) |
| 3 | `wsm-classify` | `a report was supplied and preflight exited 0` | лише коли `report` подано | `<RP>` |
| 4 | `wsm-partition` | `a disk was given, preflight exited 0, and hwcheck exited 0 if it ran` | лише коли `disk` подано | `--disk <D> --size <S> --firmware <F> --ack <A>` |

Чому саме так:

- **`preflight` першим і беззастережно.** Читати апаратуру на машині, на яку
  не можна встановити систему, - це згаяний час оператора, що виглядає як
  прогрес. Тому нативне збирання зупиняється на коді 1 (`fail`) і на коді 6
  (`incomplete`) ще до наступного кроку.
- **`hwcheck` лише без поданого звіту.** Поданий звіт переважає свіже
  зондування: план мусить описувати машину, яку оператор справді оглянув.
- **`classify` лише з поданим звітом.** Це діагностика, а не гейт: у нативному
  збиранні її ненульовий код записується, але план не зупиняє.
- **`partition` останнім і лише з диском.** Планувальник відмовляє без
  підтвердження, що називає пристрій, тому оператор, який нічого не написав,
  отримує відмову, а не план.

Два факти про цей ланцюг, які господар мусить тримати в голові:

1. **Умови не обчислені.** `runs_if` - це текст, а не предикат. У WASI-збиранні
   нічого не запускалося, тому кодів виходу, на які ці умови спираються, не
   існує. Господар, який хоче справжній ланцюг, мусить сам виконати
   `wsm-preflight` (з власним документом фактів), подивитися на його код і лише
   потім вирішувати про решту - тобто відтворити логіку, яку нативне збирання
   має в коді, а WASI-збирання має лише в тексті.
2. **Крок 2 і крок 3 взаємовиключні.** `hwcheck` з'являється тоді й лише тоді,
   коли `report` порожній; `classify` - коли `report` непорожній. План ніколи не
   містить обох, і господар, який хоче і свіже зондування, і класифікацію,
   мусить спершу отримати звіт від `hwcheck` - а це поза цим планом, бо
   `wsm-hwcheck` під WASI не збирається взагалі.

## Що господар мусить подати, а нативне збирання брало саме

Це головна частина контракту і найлегша для загублення. Нативне збирання дізнається про машину способами, яких у Preview 1 немає; кожен із них або перетворився на рядок у документі, або зник із названою ціною.

| Що | Нативне збирання | У WASI-збиранні | Хто подає |
| --- | --- | --- | --- |
| `PATH` | `GetEnvironmentVariable('PATH')` | рядок `path` у документі фактів | господар, твердженням |
| uid / root-ness | `FpGeteuid` | рядок `uid N` | господар, твердженням |
| таблиця монтувань | `/proc/mounts` | рядки `mount TARGET`, хоч один | господар, обов'язково |
| прапорці CPU | `/proc/cpuinfo`, рядок `flags` | рядок `cpu-flags FLAGS` | господар, необов'язково |
| право на виконання | `FpAccess(..., X_OK)` | **нічим не замінено** | ніхто; перевірки немає |
| список пристроїв | `FindFirst`/`FindNext` по `/sys/bus/pci/devices` | **недосяжний** (`fd_readdir`) | господар, готовим звітом |
| дерево пакета доказів | `FileExists` під коренем пакета | **не перевіряється** (`artifact_existence: not-checked`) | господар, якщо йому це потрібно |
| попередньо відкритий каталог | не потрібен: процес бачить усю файлову систему | потрібен `wsm-preflight` (лише йому) | господар |

Кілька з цих рядків варті окремого речення.

**Список пристроїв - те, чого `wsm-hwcheck` отримати не може.** Це єдиний
модуль, який лишився `blocked`: він перелічує каталог, а `fd_readdir`
заборонений у `collector` і відсутній у `witness`. Тому в WASI-ланцюзі немає
кроку, який би цей список **зібрав**. Господар мусить подати готовий звіт про
апаратуру і передати його `wsm-classify` на stdin - або прийняти, що кроку
`wsm-hwcheck` у плані немає сенсу виконувати. `wsm-install` при цьому планує
`wsm-hwcheck` саме тоді, коли звіту не подано, тобто планує крок, який під WASI
не існує як модуль. Це послідовно (план описує нативний виклик) і небезпечно
(господар може прочитати це як "крок доступний").

**Preopen - єдине, що потрібно від файлової системи.** Лише `wsm-preflight`
перевіряє існування шляхів, тому лише йому потрібен попередньо відкритий
каталог, і `collector` це дозволяє (`path_filestat_get`). Решта чотири не
відкривають нічого: їхні імпорти - `fd_read`, `fd_write`, `proc_exit`.
`wsm-profile` при цьому **не** перевіряє існування артефактів, хоч і має для
цього привід: у `witness` `path_filestat_get` немає.

**Право на виконання не подається нічим.** У Preview 1 немає бітів прав, тому
`FpAccess` у WASI-конфігурації не викликається. "`sgdisk` доступний" тут означає
"файл існує". Господар, якому потрібна справжня перевірка, робить її поза
модулем.

## Що джерело не вирішує

Ці питання не мають відповіді в коді, і документ їх не обирає. Кожне з них
господар зустріне на практиці.

1. **Який каталог преопенити для `wsm-preflight`.** Модуль перевіряє
   `mount-point`, `system-file` і `report`, але жодного разу не каже, від якого
   preopen ці шляхи відлічуються. Усталений `system-file` -
   `systems/desktop.scm` - відносний, і його сенс цілком залежить від
   невизначеного preopen.
2. **Точний літерал поля `ok` у `wsm-profile`.** Друкується `Write(Ok)` на
   `Boolean`; рядок залежить від RTL, а не від цього коду. Запуску, який би це
   зафіксував, не було.
3. **Межа довжини рядка на stdin.** `wsm-preflight` і `wsm-install` читають
   документ через `ReadLn`, `wsm-classify` і `wsm-profile` - теж `ReadLn` у
   циклі. Джерело не каже ні про максимальну довжину рядка, ні про те, що буде
   з довшим рядком.
4. **Перевід рядка.** Джерело не каже, чи приймається `CRLF`. Для
   `key-value`-документів `Trim` знімає `#13`, для JSON це пробільний символ,
   але в `wsm-partition` останній токен рядка з `CRLF` доніс би `#13` у
   значення. Це вивід із коду, а не рішення джерела.
5. **Значення з пробілом у `wsm-partition`.** Розбір навмисно простий, і
   коментар каже, що таке значення "треба буде вирішувати явно, а не мовчки".
   Явного рішення немає.
6. **Нечислове `--size` / `--expected-size`.** `StrToInt64Def(..., 0)`
   перетворює його на `0` без окремого повідомлення; джерело не каже, чи це
   навмисна терпимість, чи спрощення.
7. **Версія звіту про апаратуру для `wsm-classify`.** Перевіряється лише
   наявність масиву `devices`; поле `schema` не читається. Джерело не каже,
   які версії звіту прийнятні.
8. **Що робити господареві, коли `runs_if` не справдився б.** План містить
   крок і його умову, але не містить відповіді, чи має господар пропустити крок
   чи зупинити ланцюг.
9. **Крок `wsm-hwcheck` у плані під WASI.** План його містить, модуль під WASI
   не збирається. Джерело не каже, чи це "план для господаря, який має нативний
   `hwcheck`", чи недогляд, який треба прибрати.
10. **Чи дублювання ключа `path`, `uid` або `cpu-flags` є помилкою.** Код просто
    перезаписує значення (перемагає останнє), а `mount` накопичується. Джерело
    не каже, чи це правило, чи наслідок реалізації.

## Перевірка, що документ не розійшовся з джерелом

Документ, який розійшовся з кодом, гірший за відсутній: він виглядає як
контракт. Тому кожне твердження вище, яке можна перевірити механічно, має
маркер у HTML-коментарі (`<!-- host-contract:... -->`), а `tests/test_wasi_capabilities.py`
звіряє маркери з джерелом:

- кожен модуль, оголошений у маніфесті як відповідний (`witness` або
  `collector`), мусить мати тут свій розділ, і навпаки - розділ не може
  з'явитися для `blocked`-модуля;
- перелік токенів stdin мусить **точно** збігатися з тим, що розбирає
  відповідна процедура у WASI-конфігурації: `Name = '--...'` для рядка опцій,
  `Key <> '...'` для документа `ключ значення`, і порожній перелік для
  JSON-документа;
- перелік кодів виходу мусить точно збігатися з аргументами `Halt(...)` у
  WASI-конфігурації, з розв'язанням іменованих констант (`Halt(ExitUsage)` - це
  `Halt(2)`);
- форма входу кожного модуля мусить виводитися з його ж коду, а таблиця трьох
  форм мусить називати рівно ті три, що існують;
- порядок і умови ланцюга мусять збігатися з викликами `PlanStep(...)` у
  WASI-конфігурації `wsm_install.pas`, а текст кожної умови - з відповідною
  константою `Gate*` у тому ж файлі.

Кожен такий маркер мусить ще й прозвучати в тексті розділу: маркер, якого
читач не бачить, - це не документ, а примітка для тесту.
