# Контракт господаря: п'ять модул╕в FPC/WASI

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **оголошено з джерела; жоден модуль не збирався ╕ не запускався**
- Джерело: `tools/pascal/`, конф╕гурац╕я `-dWSM_WASI` кожного файлу
- Р╕вн╕: `witness` (`wsm-classify`, `wsm-partition`, `wsm-profile`,
  `wsm-install`), `collector` (`wsm-preflight`)
- Попередн╕й документ: [WASI.md](WASI.md)
- Оголошен╕ ╕мпорти: [wasi-capabilities.json](../tools/pascal/wasi-capabilities.json)

## Що це за документ ╕ чим в╕н не ╓

[WASI.md](WASI.md) в╕дпов╕да╓ на питання "чи можна це з╕брати п╕д WASI ╕ якого
р╕вня сяга╓ кожен модуль". В╕н не в╕дпов╕да╓ на наступне питання, а без нього
з╕браний модуль н╕кому не потр╕бен: **як господарев╕ його запустити ╕ що в╕н
отрима╓ назад**. Цей документ - саме та в╕дпов╕дь, по одному розд╕лу на модуль.

Три застереження, без яких документ читався б як зв╕т про роботу:

1. **Н╕чого не збиралося.** `ppcrosswasm32` у про╓кт╕ не ╕сну╓, жодного `.wasm`
   з цих п'яти програм не було отримано. Тому все нижче - читання джерела:
   рядки п╕д `{$ifdef WSM_WASI}`. Це не стенограма запуску.
2. **Приклади виведен╕ з джерела, а не записан╕ з екрана.** JSON у прикладах
   з╕браний з тих самих `Write(...)`-виклик╕в, що його друкують; у
   `tools/pascal/expected/` лежить лише ф╕кстура для `wsm-partition`, ╕ вона
   теж н╕коли не зв╕рялася з реальним запуском (див. `wasi-smoke` у
   [Makefile](../tools/pascal/Makefile)).
3. **Де джерело не вир╕шу╓ питання, документ каже "не визначено"** ╕ не обира╓
   за нього. Перел╕к таких питань - в к╕нц╕, одним списком.

Шостий модуль, `wsm-hwcheck`, сюди не входить: в╕н `blocked`, бо перел╕чу╓
`/sys/bus/pci/devices` через `FindFirst`/`FindNext`, тобто потребу╓
`fd_readdir`, забороненого в `collector` ╕ в╕дсутнього у `witness`. Що з цього
виплива╓ для господаря - у розд╕л╕ "Що господар мусить подати".

## Три форми входу, а не одна

П'ять модул╕в читають stdin трьома р╕зними способами. Це не недогляд ╕ не
стил╕стична др╕бниця: господарев╕, який пише один раннер на вс╕ п'ять, треба
знати, що ╖х три, а не вигадувати сп╕льний формат, якого не ╕сну╓.

<!-- host-contract:shapes options-line key-value json-document -->

| Форма | ╤дентиф╕катор | Хто | Граматика |
| --- | --- | --- | --- |
| рядок опц╕й | `options-line` | `wsm-partition` | один рядок, токени через проб╕л, без лапок |
| документ `ключ значення` | `key-value` | `wsm-preflight`, `wsm-install` | рядок на факт, ключ ╕ значення через перший проб╕л |
| JSON-документ | `json-document` | `wsm-classify`, `wsm-profile` | весь stdin - один JSON-об'╓кт |

Сп╕льного м╕ж трьома формами р╕вно одне: вх╕д приходить на stdin ╕ чита╓ться
до `EOF`. Н╕ argv, н╕ зм╕нних середовища, н╕ `clock_*`, н╕ `random_get` жоден ╕з
п'яти не чита╓ - це видно з `imports` кожного модуля в ман╕фест╕, ╕ саме тому
вс╕ п'ять укладаються в `witness` або `collector`.

## Модуль `wsm-classify`

<!-- host-contract:module wsm-classify -->
<!-- host-contract:shape json-document -->
<!-- host-contract:stdin-tokens -->
<!-- host-contract:exit-codes 0 4 -->
<!-- host-contract:preopen no -->

**Що робить.** Чита╓ зв╕т про апаратуру ╕ друку╓ д╕агностичний п╕дсумок по
одинадцяти п╕дсистемах. Н╕чого не запуска╓, н╕чого не в╕дкрива╓.

**Вх╕д** (`json-document`). Весь stdin - один JSON-об'╓кт. Токен╕в нема╓: граматика це сам
документ, а не рядок опц╕й. Джерело перев╕ря╓ р╕вно дв╕ реч╕:

- stdin мусить розбиратися як JSON ╕ кор╕нь мусить бути об'╓ктом;
- у корен╕ мусить бути ключ `devices`, ╕ його значення мусить бути масивом.

Б╕льше **н╕чого** не перев╕ря╓ться. Поле `schema` зв╕ту не чита╓ться взагал╕,
верс╕я зв╕ту не зв╕ря╓ться, зайв╕ ключ╕ ╕гноруються. Кожен елемент `devices`,
що не ╓ об'╓ктом, пропуска╓ться мовчки. З цього виплива╓, що модуль прийме
зв╕т будь-яко╖ верс╕╖ з масивом `devices` - це факт джерела, а не дозв╕л.

**В╕дмова.** Ус╕ чотири в╕дмови мають той самий код ╕ р╕зний текст на stderr:

| Умова | stderr | Код |
| --- | --- | --- |
| stdin не розбира╓ться як JSON | `wsm-classify: report is not valid JSON: <пов╕домлення>` | 4 |
| кор╕нь не об'╓кт | `wsm-classify: report is not a JSON object` | 4 |
| нема╓ ключа `devices` | `wsm-classify: report has no devices array` | 4 |
| `devices` не масив | `wsm-classify: devices is not an array` | 4 |

Порожн╕й stdin - це не окремий випадок: порожн╕й текст не розбира╓ться як JSON,
тому в╕дмова та сама, код 4.

**Вих╕д.** Один рядок JSON, одинадцять п╕дсистем у ф╕ксованому порядку
(`cpu`, `memory`, `storage`, `graphics`, `network`, `audio`, `bluetooth`,
`input`, `usb`, `camera`, `other`). Приклад нижче скорочено до двох п╕дсистем
╕з одинадцяти - `counts` у ньому в╕дпов╕да╓ показаному, а не повному набору:

```json
{"schema":"wsm-hardware-classification/2","subsystems":[{"subsystem":"cpu","level":"KNOWN","observation":"device-records-present","evidence_states":["0000:00:00.0=driver-bound-not-tested"]},{"subsystem":"memory","level":"UNKNOWN","observation":"no-device-record","evidence_states":[]}],"counts":{"CERTIFIED":0,"KNOWN":1,"UNKNOWN":1},"note":"Diagnostic summary only. Report v1 has no complete coverage manifest; functional-test results apply only to their named capability. This summary does not authorise a plan."}
```

Поля, по одному:

| Поле | Значення |
| --- | --- |
| `schema` | константа `wsm-hardware-classification/2` |
| `subsystems[].subsystem` | назва п╕дсистеми з константи `Subsystems` |
| `subsystems[].level` | `KNOWN` або `UNKNOWN` |
| `subsystems[].observation` | `device-records-present` або `no-device-record` |
| `subsystems[].evidence_states[]` | рядки `"<device_id>=<стан>"`; порожн╕й масив, якщо пристро╖в нема╓ |
| `counts.CERTIFIED` | завжди `0` - константа в код╕, не обчислення |
| `counts.KNOWN` / `counts.UNKNOWN` | л╕чильники п╕дсистем |
| `note` | ф╕ксований текст, наведений вище |

П╕дсистема ста╓ `KNOWN`, лише коли кожен ╖╖ пристр╕й у стан╕
`driver-bound-not-tested` або `candidate-only` ╕ жоден функц╕ональний тест не
ма╓ `failed`. `CERTIFIED` не може стати ненульовим: у зв╕т╕ v1 нема╓ ман╕фесту
покриття.

**Коди виходу:** `0` - п╕дсумок виведено; `4` - вх╕д не ╓ прийнятним JSON-зв╕том.

**Preopen не потр╕бен.** Модуль не в╕дкрива╓ жодного шляху: ╕мпорти - р╕вно
`fd_read`, `fd_write`, `proc_exit`.

## Модуль `wsm-partition`

<!-- host-contract:module wsm-partition -->
<!-- host-contract:shape options-line -->
<!-- host-contract:stdin-tokens --disk --size --firmware --ack --expected-size --holds-running-system -->
<!-- host-contract:exit-codes 0 2 10 -->
<!-- host-contract:preopen no -->

**Що робить.** Плану╓ розм╕тку диска ╕ друку╓ команди `sgdisk` як дан╕. Сам
`sgdisk` не запуска╓, блочного пристрою не в╕дкрива╓, н╕чого не пише.

**Вх╕д** (`options-line`). Р╕вно один рядок, токени через проб╕л, без лапок ╕ без екранування.
Порожн╕ токени (подв╕йн╕ проб╕ли) пропускаються. Прийнят╕ токени - ш╕сть, ╕
кожен або бере значення з наступного токена, або ╓ прапорцем:

| Токен | Значення | Обов'язковий |
| --- | --- | --- |
| `--disk` | шлях ц╕лого блочного пристрою | так |
| `--size` | розм╕р у байтах, ц╕ле | так (мусить бути > 0) |
| `--firmware` | `uefi` або `bios` | так |
| `--ack` | шлях, що мусить точно зб╕гатися з `--disk` | фактично так: без нього в╕дмова `disk.acknowledgement` |
| `--expected-size` | оч╕куваний розм╕р у байтах | н╕; `0` означа╓ "не подано" |
| `--holds-running-system` | прапорець, без значення | н╕ |

Приклад входу (це той самий рядок, що `WASI_SMOKE_INPUT` у
[Makefile](../tools/pascal/Makefile)):

```
--disk /dev/nvme0n1 --size 1000204886016 --firmware uefi --ack /dev/nvme0n1
```

Значення з проб╕лом подати неможливо: розб╕р простий, ╕ джерело каже це прямо в
коментар╕ - якщо колись з'явиться таке значення, "це треба буде вир╕шувати
явно, а не мовчки". Це питання лиша╓ться в╕дкритим (див. к╕нець документа).

`--size` ╕ `--expected-size` читаються через `StrToInt64Def(..., 0)`, тому
нечислове значення не ╓ окремою помилкою: воно ста╓ `0`. Для `--size` це да╓
в╕дмову "потр╕бен `--size`" з кодом 2; для `--expected-size` - тихе "не
подано", тобто перев╕рка дрейфу розм╕ру просто не викону╓ться.

**В╕дмова.** Два р╕зн╕ класи, ╕ р╕зниця м╕ж ними для господаря важлива: код 2 -
це "вх╕д незрозум╕лий", код 10 - це "вх╕д зрозум╕лий, але операц╕ю в╕дхилено".

| Умова | stderr | Код |
| --- | --- | --- |
| stdin порожн╕й (нема╓ жодного рядка) | п╕дказка `usage: wsm-partition ...` + `(options come on one stdin line)` | 2 |
| токен-опц╕я сто╖ть останн╕м, без значення | `wsm-partition: option <токен> needs a value` | 2 |
| токен не з шести наведених | `wsm-partition: unknown option <токен>` | 2 |
| нема╓ `--disk`, або `--size` <= 0, або нема╓ `--firmware` | п╕дказка `usage: wsm-partition ...` | 2 |
| шлях не ╓ ц╕лим блочним пристро╓м | `refused:disk.path: '<шлях>' is not a whole block device; ...` | 10 |
| `--firmware` не `uefi` ╕ не `bios` | `refused:disk.firmware: ...` | 10 |
| подано `--holds-running-system` | `refused:disk.running-system: ...` | 10 |
| диск менший за м╕н╕мальну розм╕тку | `refused:disk.too-small: ...` | 10 |
| `--ack` не зб╕га╓ться з `--disk` | `refused:disk.acknowledgement: ...` | 10 |
| дрейф розм╕ру понад 2 % | `refused:disk.size-drift: ...` | 10 |

Порядок в╕дмов не випадковий ╕ його варто зберегти в раннер╕: спершу
`disk.path`, дал╕ `disk.firmware`, `disk.running-system`, `disk.too-small`,
`disk.acknowledgement`, `disk.size-drift`. Найдешевша ╕ найнебезпечн╕ша
перев╕рка сто╖ть першою, тому той, хто прочитав лише перший рядок stderr,
д╕зна╓ться найважлив╕ше.

**Вих╕д.** Один рядок JSON:

```json
{"firmware":"uefi","disk":"/dev/nvme0n1","disk_size_bytes":1000204886016,"partitions":[{"number":1,"start":"1MiB","end":"513MiB","typecode":"ef00","name":"wsm-esp","role":"esp"},{"number":2,"start":"513MiB","end":"0","typecode":"8300","name":"wsm-root","role":"root"}],"commands":[["sgdisk","--zap-all","/dev/nvme0n1"],["sgdisk","--new=1:1MiB:513MiB","--typecode=1:ef00","--change-name=1:wsm-esp","/dev/nvme0n1"],["sgdisk","--new=2:513MiB:0","--typecode=2:8300","--change-name=2:wsm-root","/dev/nvme0n1"]],"executed":false}
```

| Поле | Значення |
| --- | --- |
| `firmware` | те, що прийшло в `--firmware` |
| `disk` | те, що прийшло в `--disk` |
| `disk_size_bytes` | те, що прийшло в `--size`, як число |
| `partitions[].number` | номер розд╕лу, з 1 |
| `partitions[].start` | рядок `"<N>MiB"` |
| `partitions[].end` | рядок `"<N>MiB"`, або `"0"` - це "до к╕нця диска", саме так це чита╓ `sgdisk` |
| `partitions[].typecode` | код типу GPT: `ef00` (ESP), `ef02` (BIOS boot), `8300` (root) |
| `partitions[].name` | `wsm-esp`, `wsm-bios-boot` або `wsm-root` |
| `partitions[].role` | `esp`, `bios-grub` або `root` |
| `commands[]` | масиви argv: спершу `--zap-all`, дал╕ по одному `--new` на розд╕л |
| `executed` | завжди `false` - константа в код╕ |

`uefi` да╓ два розд╕ли (ESP 512 MiB, дал╕ root), `bios` - два ╕нш╕ (BIOS boot
1 MiB, дал╕ root). `end` - рядок, а не число, ╕ `"0"` тут не "нуль", а маркер
"до к╕нця"; господар, який розбере це як число, отрима╓ нульовий розд╕л.

**Коди виходу:** `0` - план виведено; `2` - вх╕д незрозум╕лий; `10` - операц╕ю в╕дхилено.

**Preopen не потр╕бен.** Модуль не в╕дкрива╓ жодного шляху; коментар у
[Makefile](../tools/pascal/Makefile) каже це прямо: "reads no files at all".

## Модуль `wsm-profile`

<!-- host-contract:module wsm-profile -->
<!-- host-contract:shape json-document -->
<!-- host-contract:stdin-tokens -->
<!-- host-contract:exit-codes 0 4 5 -->
<!-- host-contract:preopen no -->

**Що робить.** Вир╕шу╓, чи прийнятний пакет доказ╕в. Викону╓ **семантичн╕**
перев╕рки: верс╕я схеми, безпека шлях╕в, дубл╕кати, наявн╕сть хоч одного
`pass`. Не перев╕ря╓ SHA-256 - це делегу╓ться, ╕ вих╕д каже про це полем
`digest_verification`.

**Вх╕д** (`json-document`). Весь stdin - один JSON-об'╓кт пакета. Токен╕в нема╓. Перев╕ря╓ться:

| Що | Правило | Насл╕док порушення |
| --- | --- | --- |
| `schema` | мусить дор╕внювати `wsm-profile-evidence/2` | запис у `problems`, `ok:false`, вих╕д 5 |
| `profile_source.path` | в╕дносний, без `..`, не абсолютний | запис у `problems` |
| `artifacts[].path` | в╕дносний, без `..`, не абсолютний | запис у `problems` |
| `artifacts[].path` | кожен шлях р╕вно один раз | запис про дубл╕кат |
| `verified_functions[].status` | хоч один `pass` | запис "no function passed..." |

Нев╕дпов╕дн╕сть схеми - ╓дина перев╕рка, яка обрива╓ решту: п╕сля не╖
поверта╓ться `False` негайно.

**В╕дмова.** Три р╕зн╕ коди:

| Умова | stderr | Код |
| --- | --- | --- |
| stdin не розбира╓ться як JSON | `wsm-profile: evidence is not valid JSON: <пов╕домлення>` | 4 |
| кор╕нь не об'╓кт | `wsm-profile: evidence is not a JSON object` | 4 |
| пакет роз╕брано, але ╓ `problems` | (н╕чого; вих╕д у stdout) | 5 |

Тобто код 5 - це не "не зрозум╕в", а "зрозум╕в ╕ в╕дхилив"; в╕дмова
пов╕домля╓ться **документом** у stdout, а не рядком на stderr.

**Вих╕д.** Один рядок JSON:

```json
{"ok":false,"schema":"wsm-profile-evidence/2","digest_verification":"delegated","artifact_existence":"not-checked","problems":["no function passed: a bundle with only not-assessed entries is a hypothesis, not evidence"]}
```

| Поле | Значення |
| --- | --- |
| `ok` | результат перев╕рок |
| `schema` | константа `wsm-profile-evidence/2` - те, що модуль п╕дтриму╓, а не те, що прийшло |
| `digest_verification` | завжди `delegated` |
| `artifact_existence` | завжди `not-checked` - **лише в WASI-збиранн╕**; у нативному цього поля нема╓ |
| `problems[]` | тексти знайдених проблем; порожн╕й масив, коли все гаразд |

`artifact_existence: "not-checked"` - не прикраса. У WASI-збиранн╕ дерева
пакета нема╓, `path_filestat_get` в╕дсутн╕й у `witness`, тому ╕снування
оголошених артефакт╕в **не перев╕ря╓ться**. Мовчазний пропуск виглядав би як
перев╕рка, що пройшла, тому поле назива╓ це вголос. Господар, якому потр╕бна
перев╕рка ╕снування, мусить зробити ╖╖ сам.

Слово про поле `ok` - те, що джерело **не** вир╕шу╓: воно друку╓ться
`Write(Ok)`, де `Ok` - Pascal-`Boolean`, а не рядок `'true'`/`'false'`. Отже
л╕терал залежить в╕д RTL, а не в╕д цього коду, ╕ жодного запуску, який би його
заф╕ксував, не було. Господар не повинен розбирати `ok` як суворий JSON-булеан,
поки хтось не збере модуль ╕ не подивиться на байти.

**Коди виходу:** `0` - пакет прийнятний; `4` - вх╕д не ╓ JSON-об'╓ктом; `5` - пакет роз╕брано ╕ в╕дхилено.

**Preopen не потр╕бен.** У WASI-збиранн╕ не в╕дкрива╓ться жоден файл.

## Модуль `wsm-preflight`

<!-- host-contract:module wsm-preflight -->
<!-- host-contract:shape key-value -->
<!-- host-contract:stdin-tokens path uid mount cpu-flags mount-point system-file report -->
<!-- host-contract:exit-codes 0 1 2 6 -->
<!-- host-contract:preopen yes -->

**Що робить.** В╕дпов╕да╓, чи можна взагал╕ ставити WSM на цю машину, до того
як щось торкнуто. Це ╓диний ╕з п'яти, хто сяга╓ `collector`: в╕н перев╕ря╓
╕снування шлях╕в (`path_filestat_get`).

**Вх╕д** (`key-value`). Документ `ключ значення`: один факт на рядок, ключ ╕ значення
розд╕лен╕ **першим** проб╕лом, значення обр╕за╓ться з обох бок╕в. Порожн╕
рядки ╕ рядки, що починаються з `#`, ╕гноруються. На в╕дм╕ну в╕д
`wsm-partition`, значення **може** м╕стити проб╕ли - усе п╕сля першого проб╕лу
╓ значенням.

| Ключ | Обов'язковий | Значення |
| --- | --- | --- |
| `path` | так | каталоги пошуку програм, розд╕лен╕ `:`; порожн╕ елементи пропускаються |
| `uid` | так | десяткове число >= 0; `0` означа╓ "root" |
| `mount` | так, хоч один рядок | одна ц╕ль монтування на рядок; ключ може повторюватися ╕ рядки накопичуються |
| `cpu-flags` | н╕ | рядок `flags` з `/proc/cpuinfo` |
| `mount-point` | н╕ | усталене `/mnt` |
| `system-file` | н╕ | усталене `systems/desktop.scm` |
| `report` | н╕ | усталене - порожньо; порожн╓ значення прийма╓ться ╕ означа╓ "зв╕т не подано" |

Приклад (м╕н╕мальний: три обов'язков╕ ключ╕ й н╕чого б╕льше):

```
path /run/current-system/profile/bin:/usr/bin
uid 0
mount /
```

`report` - ╓диний ключ, якому дозволено порожн╓ значення; решта ш╕сть на
порожн╓ значення в╕дмовляють. Рядок, що склада╓ться лише з ключа без проб╕лу,
теж да╓ порожн╓ значення.

**В╕дмова.** Код 2 на будь-який вх╕д, якого не можна прийняти, ╕ причина
назива╓ться текстом:

| Умова | stderr | Код |
| --- | --- | --- |
| ключ не з семи наведених | `wsm-preflight: unknown host fact: <ключ>` | 2 |
| порожн╓ значення в будь-якого ключа, кр╕м `report` | `wsm-preflight: the host facts document gives <ключ> no value` | 2 |
| `uid` не десяткове число >= 0 | `wsm-preflight: uid is not a decimal number: <значення>` | 2 |
| нема╓ жодного рядка `path` | `wsm-preflight: no path line; the tool search cannot be reproduced` | 2 |
| нема╓ рядка `uid` | `wsm-preflight: no uid line; root-ness cannot be established` | 2 |
| нема╓ жодного рядка `mount` | `wsm-preflight: no mount line; an existing mount point cannot be ruled out` | 2 |

Обов'язков╕сть `mount` - св╕доме р╕шення, ╕ воно в╕др╕зня╓ться в╕д нативного
збирання: на нечитних `/proc/mounts` нативний модуль в╕дпов╕да╓ "звичайний
каталог", тобто мовчки вважа╓ перев╕рку пройденою. У WASI-збиранн╕ тако╖
повед╕нки не в╕дтворено: без таблиц╕ монтувань - в╕дмова, а не здогад.

**Вих╕д.** Один рядок JSON, с╕м критер╕╖в у ф╕ксованому порядку:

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
| `note` | ф╕ксований текст |

Правило п╕дсумку, яке варто скоп╕ювати точно: будь-який `fail` да╓ `fail`;
╕накше будь-який `not-run` да╓ `incomplete`; ╕накше `pass`. `incomplete` - не
`pass`: перев╕рка, що не в╕дбулася, н╕чого не доводить.

Що сто╖ть за кожним id у WASI-збиранн╕:

| id | `pass` | `fail` / `not-run` |
| --- | --- | --- |
| `tools` | `sgdisk is available` - файл знайдено в `path` | `sgdisk (gptfdisk missing) - the install cannot proceed` |
| `guix` | `guix is available` | `guix (guix missing) - the install cannot proceed` |
| `root` | `running as root` - тобто `uid 0` | `not running as root; formatting and mounting will fail` |
| `mount-point` | `<шлях> is an ordinary directory` | `<шлях> does not exist`, або `<шлях> is already a mount point; the new system would hide under it` |
| `system-file` | `<шлях> is present` | `<шлях> does not exist; there is nothing to install` |
| `report` | `<шлях> is present` | `not-run`: `no hardware report was supplied; ...`; `fail`: `<шлях> was supplied but does not exist` |
| `isa` | `x86_64 long mode is reported by the host cpuinfo flags` | `not-run`: `the host reported no cpuinfo flags; ...`, або `no long-mode flag was found; this reader does not decide 32-bit support` |

Два насл╕дки, як╕ господар не мусить виводити сам:

- "доступн╕сть" `sgdisk` ╕ `guix` означа╓ **лише ╕снування файлу**. Права на
  виконання в WASI нема╓ чого перев╕ряти, тому `FpAccess` у ц╕й конф╕гурац╕╖ не
  виклика╓ться взагал╕;
- `root` - це твердження хоста, а не вим╕р гостя: у гостя нема╓ н╕ обл╕кових
  даних, н╕ `geteuid(2)`.

**Коди виходу:** `0` - п╕дсумок `pass`; `1` - п╕дсумок `fail`; `2` - вх╕д незрозум╕лий; `6` - п╕дсумок `incomplete`.

**Preopen потр╕бен.** `mount-point`, `system-file` ╕ `report` перев╕ряються через
`DirectoryExists`/`FileExists`, тобто `path_filestat_get`, а в╕н працю╓ лише в
межах попередньо в╕дкритого каталогу. Який саме каталог в╕дкривати - джерело не
каже (див. в╕дкрит╕ питання). Устален╕ `mount-point` ╕ `system-file` - це
в╕дносн╕ шляхи (`/mnt` абсолютний, `systems/desktop.scm` в╕дносний), тож без
preopen один ╕з двох усталених шлях╕в не перев╕ря╓ться взагал╕.

## Модуль `wsm-install`

<!-- host-contract:module wsm-install -->
<!-- host-contract:shape key-value -->
<!-- host-contract:stdin-tokens report mount-point system-file disk size firmware ack -->
<!-- host-contract:exit-codes 0 2 -->
<!-- host-contract:preopen no -->

**Що робить.** У нативному збиранн╕ це фронтенд, що запуска╓ читач╕в по черз╕.
У WASI-збиранн╕ запуску процес╕в нема╓ н╕ в одному р╕вн╕, тому модуль **не
викону╓ н╕кого**: в╕н виводить ту саму посл╕довн╕сть команд, яку нативне
збирання виконало б, ╕ прямо каже, що не виконав жодно╖.

**Вх╕д** (`key-value`). Документ `ключ значення`, той самий синтаксис, що в
`wsm-preflight`: ключ ╕ значення через перший проб╕л, порожн╕ рядки ╕ рядки з
`#` ╕гноруються.

| Ключ | Обов'язковий | Усталене | Значення |
| --- | --- | --- | --- |
| `report` | н╕ | порожньо | шлях до зв╕ту про апаратуру; порожн╓ значення прийма╓ться ╕ означа╓ "зв╕т не подано" |
| `mount-point` | н╕ | `/mnt` | каталог монтування |
| `system-file` | н╕ | `systems/desktop.scm` | файл системи |
| `disk` | н╕ | порожньо | ц╕льовий пристр╕й; порожньо означа╓ "розм╕тку не планувати" |
| `size` | н╕ | порожньо | розм╕р у байтах |
| `firmware` | н╕ | порожньо | `uefi` або `bios` |
| `ack` | н╕ | порожньо | п╕дтвердження, що назива╓ `disk` |

Приклад (зв╕т подано, диск - н╕, тому кроку `wsm-partition` у план╕ не буде):

```
report /var/lib/wsm/hardware-report.json
mount-point /mnt
system-file systems/desktop.scm
```

**В╕дмова.** Один код, два приводи:

| Умова | stderr | Код |
| --- | --- | --- |
| ключ не з семи наведених | `wsm-install: unknown option: <ключ>` | 2 |
| порожн╓ значення в будь-якого ключа, кр╕м `report` | `wsm-install: the options document gives <ключ> no value` | 2 |

Порожн╕й stdin - не в╕дмова: ус╕ с╕м ключ╕в мають устален╕ значення, тож
порожн╕й документ да╓ план ╕з двох крок╕в (`wsm-preflight`, `wsm-hwcheck`).

**Вих╕д.** Один рядок JSON:

```json
{"schema":"wsm-install-plan/1","overall":"planned","applied":false,"executed":false,"steps":[{"step":"wsm-preflight","exit":null,"output":"","status":"not-executed","runs_if":"always","command":["wsm-preflight","--mount-point","/mnt","--system-file","systems/desktop.scm","--report",""]},{"step":"wsm-hwcheck","exit":null,"output":"","status":"not-executed","runs_if":"no report was supplied and preflight exited 0","command":["wsm-hwcheck"]}],"note":"Nothing was run and nothing was applied. These are the commands the native build would execute, in order; the gate that decides each step was not evaluated."}
```

| Поле | Значення |
| --- | --- |
| `schema` | константа `wsm-install-plan/1` |
| `overall` | завжди `planned` - нативне збирання друку╓ `ok` або `refused`, а обидва стверджують, що читач╕ вже в╕дпов╕ли |
| `applied` | завжди `false` |
| `executed` | завжди `false` |
| `steps[].step` | ╕м'я програми **з преф╕ксом** `wsm-`: `wsm-preflight`, `wsm-hwcheck`, `wsm-classify`, `wsm-partition` |
| `steps[].exit` | завжди `null` - коду виходу не ╕сну╓ |
| `steps[].output` | завжди порожн╕й рядок |
| `steps[].status` | завжди `not-executed` |
| `steps[].runs_if` | умова, за яко╖ нативне збирання виконало б крок; **не обчислена** |
| `steps[].command` | точний argv, який нативне збирання передало б у `TProcess` |
| `note` | ф╕ксований текст |

Дв╕ др╕бниц╕, як╕ господар пом╕тить одразу ╕ як╕ не ╓ помилками:

- `steps[].step` несе повне ╕м'я `wsm-preflight`, а нативне збирання запису╓
  коротке `preflight`. Розб╕жн╕сть у стил╕ м╕ж двома конф╕гурац╕ями, не в
  семантиц╕;
- `command` м╕стить **порожн╕** аргументи, коли значення не подано:
  `--report ""`, `--size ""`. Це навмисно: нативне збирання переда╓ ╖х завжди,
  ╕ план, що ╖х пропустив, описував би ╕нший виклик.

Насл╕док, який варто назвати: план може м╕стити виклик, який читач **в╕дхилив
би**. Якщо подати `disk` без `size` ╕ `ack`, крок `wsm-partition` усе одно буде
в план╕ з порожн╕ми аргументами, а `wsm-partition` на такому вход╕ в╕дмовив би з
кодом 2. План н╕чого не об╕ця╓ про усп╕х - в╕н опису╓ виклик.

**Код виходу 0 означа╓ "план виведено", а не "╕нсталяц╕ю зроблено".** Читати
треба `executed`, а не код.

**Коди виходу:** `0` - план виведено; `2` - вх╕д незрозум╕лий.

**Preopen не потр╕бен.** Модуль не в╕дкрива╓ жодного шляху: `FileExists` ╕
`ParamStr(0)`, з яких будувався `SiblingPath`, лишилися в нативному збиранн╕.

## Ланцюг: порядок, який виводить `wsm-install`

<!-- host-contract:chain wsm-preflight=GateAlways wsm-hwcheck=GateProbe wsm-classify=GateClassify wsm-partition=GateLayout -->

Порядок у план╕ - це ╕ ╓ правило безпеки, тому в╕н не "приблизно такий":
`wsm-preflight` завжди перший, дал╕ `wsm-hwcheck` **або** `wsm-classify`,
останн╕м `wsm-partition`.

| # | Крок | Умова (`runs_if`) | Коли з'явля╓ться | argv у план╕ |
| --- | --- | --- | --- | --- |
| 1 | `wsm-preflight` | `always` | завжди | `--mount-point <MP> --system-file <SF> --report <RP>` |
| 2 | `wsm-hwcheck` | `no report was supplied and preflight exited 0` | лише коли `report` порожн╕й | (без аргумент╕в) |
| 3 | `wsm-classify` | `a report was supplied and preflight exited 0` | лише коли `report` подано | `<RP>` |
| 4 | `wsm-partition` | `a disk was given, preflight exited 0, and hwcheck exited 0 if it ran` | лише коли `disk` подано | `--disk <D> --size <S> --firmware <F> --ack <A>` |

Чому саме так:

- **`preflight` першим ╕ беззастережно.** Читати апаратуру на машин╕, на яку
  не можна встановити систему, - це згаяний час оператора, що вигляда╓ як
  прогрес. Тому нативне збирання зупиня╓ться на код╕ 1 (`fail`) ╕ на код╕ 6
  (`incomplete`) ще до наступного кроку.
- **`hwcheck` лише без поданого зв╕ту.** Поданий зв╕т переважа╓ св╕же
  зондування: план мусить описувати машину, яку оператор справд╕ оглянув.
- **`classify` лише з поданим зв╕том.** Це д╕агностика, а не гейт: у нативному
  збиранн╕ ╖╖ ненульовий код запису╓ться, але план не зупиня╓.
- **`partition` останн╕м ╕ лише з диском.** Планувальник в╕дмовля╓ без
  п╕дтвердження, що назива╓ пристр╕й, тому оператор, який н╕чого не написав,
  отриму╓ в╕дмову, а не план.

Два факти про цей ланцюг, як╕ господар мусить тримати в голов╕:

1. **Умови не обчислен╕.** `runs_if` - це текст, а не предикат. У WASI-збиранн╕
   н╕чого не запускалося, тому код╕в виходу, на як╕ ц╕ умови спираються, не
   ╕сну╓. Господар, який хоче справжн╕й ланцюг, мусить сам виконати
   `wsm-preflight` (з власним документом факт╕в), подивитися на його код ╕ лише
   пот╕м вир╕шувати про решту - тобто в╕дтворити лог╕ку, яку нативне збирання
   ма╓ в код╕, а WASI-збирання ма╓ лише в текст╕.
2. **Крок 2 ╕ крок 3 вза╓мовиключн╕.** `hwcheck` з'явля╓ться тод╕ й лише тод╕,
   коли `report` порожн╕й; `classify` - коли `report` непорожн╕й. План н╕коли не
   м╕стить обох, ╕ господар, який хоче ╕ св╕же зондування, ╕ класиф╕кац╕ю,
   мусить спершу отримати зв╕т в╕д `hwcheck` - а це поза цим планом, бо
   `wsm-hwcheck` п╕д WASI не збира╓ться взагал╕.

## Що господар мусить подати, а нативне збирання брало саме

Це головна частина контракту ╕ найлегша для загублення. Нативне збирання д╕зна╓ться про машину способами, яких у Preview 1 нема╓; кожен ╕з них або перетворився на рядок у документ╕, або зник ╕з названою ц╕ною.

| Що | Нативне збирання | У WASI-збиранн╕ | Хто пода╓ |
| --- | --- | --- | --- |
| `PATH` | `GetEnvironmentVariable('PATH')` | рядок `path` у документ╕ факт╕в | господар, твердженням |
| uid / root-ness | `FpGeteuid` | рядок `uid N` | господар, твердженням |
| таблиця монтувань | `/proc/mounts` | рядки `mount TARGET`, хоч один | господар, обов'язково |
| прапорц╕ CPU | `/proc/cpuinfo`, рядок `flags` | рядок `cpu-flags FLAGS` | господар, необов'язково |
| право на виконання | `FpAccess(..., X_OK)` | **н╕чим не зам╕нено** | н╕хто; перев╕рки нема╓ |
| список пристро╖в | `FindFirst`/`FindNext` по `/sys/bus/pci/devices` | **недосяжний** (`fd_readdir`) | господар, готовим зв╕том |
| дерево пакета доказ╕в | `FileExists` п╕д коренем пакета | **не перев╕ря╓ться** (`artifact_existence: not-checked`) | господар, якщо йому це потр╕бно |
| попередньо в╕дкритий каталог | не потр╕бен: процес бачить усю файлову систему | потр╕бен `wsm-preflight` (лише йому) | господар |

К╕лька з цих рядк╕в варт╕ окремого речення.

**Список пристро╖в - те, чого `wsm-hwcheck` отримати не може.** Це ╓диний
модуль, який лишився `blocked`: в╕н перел╕чу╓ каталог, а `fd_readdir`
заборонений у `collector` ╕ в╕дсутн╕й у `witness`. Тому в WASI-ланцюз╕ нема╓
кроку, який би цей список **з╕брав**. Господар мусить подати готовий зв╕т про
апаратуру ╕ передати його `wsm-classify` на stdin - або прийняти, що кроку
`wsm-hwcheck` у план╕ нема╓ сенсу виконувати. `wsm-install` при цьому плану╓
`wsm-hwcheck` саме тод╕, коли зв╕ту не подано, тобто плану╓ крок, який п╕д WASI
не ╕сну╓ як модуль. Це посл╕довно (план опису╓ нативний виклик) ╕ небезпечно
(господар може прочитати це як "крок доступний").

**Preopen - ╓дине, що потр╕бно в╕д файлово╖ системи.** Лише `wsm-preflight`
перев╕ря╓ ╕снування шлях╕в, тому лише йому потр╕бен попередньо в╕дкритий
каталог, ╕ `collector` це дозволя╓ (`path_filestat_get`). Решта чотири не
в╕дкривають н╕чого: ╖хн╕ ╕мпорти - `fd_read`, `fd_write`, `proc_exit`.
`wsm-profile` при цьому **не** перев╕ря╓ ╕снування артефакт╕в, хоч ╕ ма╓ для
цього прив╕д: у `witness` `path_filestat_get` нема╓.

**Право на виконання не пода╓ться н╕чим.** У Preview 1 нема╓ б╕т╕в прав, тому
`FpAccess` у WASI-конф╕гурац╕╖ не виклика╓ться. "`sgdisk` доступний" тут означа╓
"файл ╕сну╓". Господар, якому потр╕бна справжня перев╕рка, робить ╖╖ поза
модулем.

## Що джерело не вир╕шу╓

Ц╕ питання не мають в╕дпов╕д╕ в код╕, ╕ документ ╖х не обира╓. Кожне з них
господар зустр╕не на практиц╕.

1. **Який каталог преопенити для `wsm-preflight`.** Модуль перев╕ря╓
   `mount-point`, `system-file` ╕ `report`, але жодного разу не каже, в╕д якого
   preopen ц╕ шляхи в╕дл╕чуються. Усталений `system-file` -
   `systems/desktop.scm` - в╕дносний, ╕ його сенс ц╕лком залежить в╕д
   невизначеного preopen.
2. **Точний л╕терал поля `ok` у `wsm-profile`.** Друку╓ться `Write(Ok)` на
   `Boolean`; рядок залежить в╕д RTL, а не в╕д цього коду. Запуску, який би це
   заф╕ксував, не було.
3. **Межа довжини рядка на stdin.** `wsm-preflight` ╕ `wsm-install` читають
   документ через `ReadLn`, `wsm-classify` ╕ `wsm-profile` - теж `ReadLn` у
   цикл╕. Джерело не каже н╕ про максимальну довжину рядка, н╕ про те, що буде
   з довшим рядком.
4. **Перев╕д рядка.** Джерело не каже, чи прийма╓ться `CRLF`. Для
   `key-value`-документ╕в `Trim` зн╕ма╓ `#13`, для JSON це проб╕льний символ,
   але в `wsm-partition` останн╕й токен рядка з `CRLF` дон╕с би `#13` у
   значення. Це вив╕д ╕з коду, а не р╕шення джерела.
5. **Значення з проб╕лом у `wsm-partition`.** Розб╕р навмисно простий, ╕
   коментар каже, що таке значення "треба буде вир╕шувати явно, а не мовчки".
   Явного р╕шення нема╓.
6. **Нечислове `--size` / `--expected-size`.** `StrToInt64Def(..., 0)`
   перетворю╓ його на `0` без окремого пов╕домлення; джерело не каже, чи це
   навмисна терпим╕сть, чи спрощення.
7. **Верс╕я зв╕ту про апаратуру для `wsm-classify`.** Перев╕ря╓ться лише
   наявн╕сть масиву `devices`; поле `schema` не чита╓ться. Джерело не каже,
   як╕ верс╕╖ зв╕ту прийнятн╕.
8. **Що робити господарев╕, коли `runs_if` не справдився б.** План м╕стить
   крок ╕ його умову, але не м╕стить в╕дпов╕д╕, чи ма╓ господар пропустити крок
   чи зупинити ланцюг.
9. **Крок `wsm-hwcheck` у план╕ п╕д WASI.** План його м╕стить, модуль п╕д WASI
   не збира╓ться. Джерело не каже, чи це "план для господаря, який ма╓ нативний
   `hwcheck`", чи недогляд, який треба прибрати.
10. **Чи дублювання ключа `path`, `uid` або `cpu-flags` ╓ помилкою.** Код просто
    перезапису╓ значення (перемага╓ останн╓), а `mount` накопичу╓ться. Джерело
    не каже, чи це правило, чи насл╕док реал╕зац╕╖.

## Перев╕рка, що документ не роз╕йшовся з джерелом

Документ, який роз╕йшовся з кодом, г╕рший за в╕дсутн╕й: в╕н вигляда╓ як
контракт. Тому кожне твердження вище, яке можна перев╕рити механ╕чно, ма╓
маркер у HTML-коментар╕ (`<!-- host-contract:... -->`), а `tests/test_wasi_capabilities.py`
зв╕ря╓ маркери з джерелом:

- кожен модуль, оголошений у ман╕фест╕ як в╕дпов╕дний (`witness` або
  `collector`), мусить мати тут св╕й розд╕л, ╕ навпаки - розд╕л не може
  з'явитися для `blocked`-модуля;
- перел╕к токен╕в stdin мусить **точно** зб╕гатися з тим, що розбира╓
  в╕дпов╕дна процедура у WASI-конф╕гурац╕╖: `Name = '--...'` для рядка опц╕й,
  `Key <> '...'` для документа `ключ значення`, ╕ порожн╕й перел╕к для
  JSON-документа;
- перел╕к код╕в виходу мусить точно зб╕гатися з аргументами `Halt(...)` у
  WASI-конф╕гурац╕╖, з розв'язанням ╕менованих констант (`Halt(ExitUsage)` - це
  `Halt(2)`);
- форма входу кожного модуля мусить виводитися з його ж коду, а таблиця трьох
  форм мусить називати р╕вно т╕ три, що ╕снують;
- порядок ╕ умови ланцюга мусять зб╕гатися з викликами `PlanStep(...)` у
  WASI-конф╕гурац╕╖ `wsm_install.pas`, а текст кожно╖ умови - з в╕дпов╕дною
  константою `Gate*` у тому ж файл╕.

Кожен такий маркер мусить ще й прозвучати в текст╕ розд╕лу: маркер, якого
читач не бачить, - це не документ, а прим╕тка для тесту.
