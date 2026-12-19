# PCIe DOE/SPDM та CXL RAS: меж╕ безпечного preflight

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: досл╕дницький addendum; не ╓ реал╕зац╕йним контрактом
- Критичний шлях: **н╕** - досл╕дження не блоку╓ перший preview-образ
- Дата перев╕рки upstream ABI: 2026-11-25
- Зн╕мок Linux source: `torvalds/linux` commit `4dce97c6c265544342e716e62fd24bbb232590c5`
- Пов'язана задача: [#81 - PCIe DOE/SPDM authentication та CXL RAS evidence](https://github.com/juv4uk/wsm-desktop/issues/81)
- Меж╕: лише анал╕з ABI та пол╕тики доказ╕в; жодних зм╕н schema, collector або installer verdict logic

## Висновок

PCIe DOE/SPDM ╕ CXL RAS можуть дати WSM додатков╕ **св╕дчення про можливост╕ платформи та стан над╕йност╕**, але ╖х не можна зводити до одного показника "сум╕сний / несум╕сний".

Рекоменду╓ться розглядати ц╕ дан╕ як окрему необов'язкову панель `security / reliability`, ╕з суворим read-only allowlist. Виявлення DOE capability не означа╓ усп╕шно╖ автентиф╕кац╕╖; наявн╕сть TSM не означа╓, що пристр╕й уже ма╓ активну захищену сес╕ю; CXL security state чи dirty-shutdown counter не ╓ тестом драйвера або функц╕онально╖ працездатност╕.

**Preflight не повинен створювати SPDM-сес╕ю, встановлювати PCIe IDE, запускати отримання poison list, scrub, sanitize, erase, firmware update або memory repair.** Ус╕ так╕ д╕╖ залишаються поза автоматичним шляхом ╕нсталятора.

## Джерела та р╕вень стаб╕льност╕

Перев╕рено upstream Linux ABI та реал╕зац╕ю на зазначеному commit:

- [PCI sysfs ABI](https://github.com/torvalds/linux/blob/4dce97c6c265544342e716e62fd24bbb232590c5/Documentation/ABI/testing/sysfs-bus-pci)
- [TSM class ABI](https://github.com/torvalds/linux/blob/4dce97c6c265544342e716e62fd24bbb232590c5/Documentation/ABI/testing/sysfs-class-tsm)
- [CXL bus ABI](https://github.com/torvalds/linux/blob/4dce97c6c265544342e716e62fd24bbb232590c5/Documentation/ABI/testing/sysfs-bus-cxl)
- [EDAC scrub ABI](https://github.com/torvalds/linux/blob/4dce97c6c265544342e716e62fd24bbb232590c5/Documentation/ABI/testing/sysfs-edac-scrub)
- [EDAC ECS ABI](https://github.com/torvalds/linux/blob/4dce97c6c265544342e716e62fd24bbb232590c5/Documentation/ABI/testing/sysfs-edac-ecs)
- [EDAC memory-repair ABI](https://github.com/torvalds/linux/blob/4dce97c6c265544342e716e62fd24bbb232590c5/Documentation/ABI/testing/sysfs-edac-memory-repair)
- [PCI TSM implementation](https://github.com/torvalds/linux/blob/4dce97c6c265544342e716e62fd24bbb232590c5/drivers/pci/tsm.c)
- [CXL Kconfig](https://github.com/torvalds/linux/blob/4dce97c6c265544342e716e62fd24bbb232590c5/drivers/cxl/Kconfig)
- [Linux ABI testing policy](https://github.com/torvalds/linux/blob/4dce97c6c265544342e716e62fd24bbb232590c5/Documentation/admin-guide/abi-testing.rst)

Каталог `Documentation/ABI/testing` опису╓ ╕нтерфейси, достатньо сформован╕ для використання, але ще не позначен╕ як стаб╕льн╕. Вони можуть розширюватися або зм╕нюватися до переходу в `stable`. Тому WSM ма╓ ф╕ксувати `uname -r`, верс╕ю/конф╕гурац╕ю ядра та факт наявност╕ конкретних атрибут╕в у кожному зв╕т╕. Наявн╕сть атрибута в поточному upstream не гаранту╓ його наявност╕ у вибраному Guix kernel чи в ядр╕ live-сес╕╖.

## PCIe DOE: discovery - це не authentication

Джерело: `/sys/bus/pci/devices/<BDF>/doe_features/`.

| Спостереження | Семантика upstream | Що це доводить | Чого не доводить |
| --- | --- | --- | --- |
| Каталог `doe_features` | Перел╕к виявлених DOE features; назва файла - feature, вм╕ст - Vendor ID ╕ Data Object Type | Як╕ DOE feature IDs пов╕домля╓ пристр╕й п╕д час discovery | Автентиф╕кац╕ю, дов╕ру до сертиф╕ката, активну SPDM-сес╕ю або IDE |
| `doe_discovery` | Базова DOE Discovery feature; типовий приклад в ABI - `0001:00` | DOE discovery доступний для читання через PCI sysfs | CMA/SPDM authentication або захищений канал |
| ╤нш╕ feature-файли | ABI наводить приклади значень для CMA/SPDM та secure CMA/SPDM | Пристр╕й рекламу╓ в╕дпов╕дн╕ об'╓кти DOE | Що платформа ма╓ TSM, прийма╓ пристр╕й чи виконала handshake |

**Правило WSM:** збирати лише назви доступних feature-файл╕в ╕ нормал╕зован╕ пари Vendor ID / Data Object Type, якщо вони потр╕бн╕ для анал╕зу. Не трактувати саме discovery як security pass. Сир╕ DOE exchanges або дов╕льн╕ DOE запити не належать до базового inventory.

## PCIe TSM, SPDM та TDISP

### Динам╕чне виявлення TSM

- Платформний TSM представля╓ться пристро╓м `/sys/class/tsm/tsmN`.
- Його `uevent` сигнал╕зу╓, що PCI layer може п╕дтримувати встановлення link encryption та ╕нших функц╕й device security через платформний TSM.
- Каталог `/sys/bus/pci/devices/<BDF>/tsm/` створю╓ться динам╕чно. PCI ABI прямо вказу╓: до появи `/sys/class/tsm/tsm0` в╕дсутн╕сть `tsm/` не можна вважати доказом в╕дсутност╕ п╕дтримки. Дерево PCI/TSM ще може не завершити enumeration.
- П╕сля завершення TSM enumeration в╕дсутн╕сть каталогу може означати, що пристр╕й не п╕дтриму╓ потр╕бну комб╕нац╕ю CMA-SPDM / TDISP або не прийнятий платформним TSM. У зв╕т╕ все одно потр╕бно розр╕зняти `not-enumerated`, `not-exposed` ╕ п╕дтверджене `unsupported`.

### Атрибути та точна семантика

| Атрибут | Доступ upstream | Рекомендац╕я WSM |
| --- | --- | --- |
| `/sys/bus/pci/devices/<BDF>/authenticated` | RO. У реал╕зац╕╖ це `DEVICE_ATTR_RO`; коли link TSM керу╓ пристро╓м, значення в╕ддзеркалю╓ стан `connect`. Без каталогу `tsm/` воно може в╕дображати native CMA-SPDM auth через kernel certificate store | Дозволити лише читання. Записувати, який саме шлях спостереження застосовний; не трактувати його як незалежний доказ attestation, TDISP binding або працездатност╕ пристрою |
| `tsm/dsm` | RO; поверта╓ PCI-пристр╕й, який викону╓ роль Device Security Manager | Необов'язковий локальний контекст; не виводити з нього сертиф╕кат чи усп╕шну перев╕рку дов╕ри |
| `tsm/bound` | RO; порожн╓ значення, якщо TDI не bound; ╕накше назва TSM. Binding запуска╓ VFIO/IOMMUFD п╕сля усп╕шного connect | Лише спостереження вже наявного стану. Не запускати bind ╕ не використовувати як preflight requirement |
| `tsm/connect` | RW. Запис назви TSM встановлю╓ зв'язок; зазвичай це SPDM session через PCIe DOE ╕ може також встановити PCIe IDE | **Заборонено записувати** в автоматичному preflight. Це активна операц╕я, а не нешк╕дливе читання |
| `tsm/disconnect` | WO. Запис розрива╓ сес╕ю | **Н╕коли не запускати** з preflight; не в╕д'╓днувати вже наявну захищену сес╕ю |

Реал╕зац╕я Linux на перев╕реному commit познача╓ `authenticated`, `bound` ╕ `dsm` як read-only; `connect` - read/write, `disconnect` - write-only. Це важливе уточнення: назва `authenticated` не означа╓, що атрибут ╓ командою для запуску автентиф╕кац╕╖.

### Окрем╕ докази, а не один "зелений" статус

У майбутн╕й модел╕ доказ╕в ц╕ поняття мають лишатися окремими:

1. **DOE capability:** пристр╕й оголосив конкретн╕ DOE feature IDs.
2. **Native authentication state:** kernel пов╕домля╓ стан CMA-SPDM, якщо такий шлях експону╓ться.
3. **Platform TSM coordination:** платформний TSM enumerated ╕ пристр╕й прийнятий для в╕дпов╕дного режиму.
4. **Established link session / IDE:** ╕сну╓ стан connect у TSM; preflight його не створю╓.
5. **TDISP binding:** окремий стан bound, який пов'язаний ╕з VFIO/IOMMUFD та житт╓вим циклом TDI.

Жоден ╕з цих пункт╕в сам по соб╕ не доводить сум╕сн╕сть в╕део, мереж╕, звуку, suspend або усп╕шн╕сть встановлення WSM.

## CXL: read-only reliability/security evidence

CXL - це окрема категор╕я для систем ╕з CXL memory devices; вона не ╓ типовою перев╕ркою звичайно╖ DDR-пам'ят╕. Нижче наведено т╕льки атрибути, як╕ потенц╕йно мають сенс для необов'язково╖ панел╕.

| Атрибут | Доступ upstream | Межа доказу |
| --- | --- | --- |
| `memX/firmware_version` | RO | Верс╕я firmware, яку пов╕домля╓ CXL memory device; не доводить, що firmware актуальна або безпечна |
| `memX/ram/size`, `memX/pmem/size` | RO | Пов╕домлена volatile / persistent capacity |
| `memX/numa_node` | RO, якщо платформа ма╓ в╕дпов╕дну affinity | NUMA affinity, опубл╕кована ядром; в╕дсутн╕сть - не автоматично помилка |
| `memX/security/state` | RO | Поточний security state, зокрема `disabled`, `sanitize`, а для persistent memory - `locked`, `unlocked`, `frozen` |
| `nmemY/cxl/dirty_shutdown` | RO, ABI познача╓ з kernel v6.15 | Л╕чильник dirty shutdown, тобто к╕льк╕сть випадк╕в, коли пристр╕й м╕г зазнати потенц╕йно╖ втрати даних; значення збер╕га╓ться п╕сля втрати живлення ╕ може переповнюватися |

`dirty_shutdown = 0` - це лише нульове поточне значення л╕чильника, не сертиф╕кац╕я справност╕. В╕дсутн╕й атрибут не можна п╕дм╕няти нулем: перев╕рити верс╕ю ядра, наявн╕сть CXL/NVDIMM bridge та завершен╕сть enumeration. Джерело ABI вказу╓, що в╕дсутн╕сть атрибута означа╓ в╕дсутн╕сть необх╕дно╖ п╕дтримки dirty tracking у в╕дпов╕дному шляху.

## Операц╕╖, заборонен╕ автоматичному preflight

Наведен╕ ╕нтерфейси мають поб╕чн╕ ефекти або можуть розкривати чутлив╕ дан╕. Вони не входять у read-only allowlist.

| ╤нтерфейс / група | Семантика upstream | Пол╕тика WSM |
| --- | --- | --- |
| `memX/trigger_poison_list` | WO; запис `true` витягу╓ з пристрою poison list з адресами та джерелами poison; за вв╕мкненого tracing формуються kernel events | Не записувати; не збирати й не експортувати адреси/под╕╖ |
| `memX/security/sanitize` | WO; запуска╓ sanitization user data ╕ metadata пристрою | Не запускати; це destructive operation |
| `memX/security/erase` | WO; secure erase через зм╕ну media encryption keys | Не запускати; це destructive operation |
| `memX/firmware/` | ╤нтерфейс firmware upload/activation | Не в╕дкривати write path ╕ не оновлювати firmware |
| EDAC `scrubX/addr`, `size` | RW; встановлення адреси/розм╕ру запуска╓ on-demand scrub | Не записувати; не ╕н╕ц╕ювати scrub |
| EDAC `scrubX/enable_background`, `current_cycle_duration` | RW; вмика╓/вимика╓ patrol scrub або зм╕ню╓ ╕нтервал | Не зм╕нювати фонову активн╕сть чи навантаження пам'ят╕ |
| EDAC ECS `mode`, `threshold`, `log_entry_type`, `reset` | RW/WO; зм╕ню╓ режим обл╕ку або скида╓ ECC counters | Не зм╕нювати параметри й не скидати counters |
| EDAC memory repair `persist_mode`, адресн╕/координатн╕ поля, `repair` | RW/WO; налаштову╓ та запуска╓ PPR / sparing / memory repair | Не запускати repair; не зм╕нювати адреси чи режими |

### Чому EDAC ╕нтерфейси можуть бути в╕дсутн╕

У перев╕реному `drivers/cxl/Kconfig`:

- `CXL_EDAC_MEM_FEATURES` залежить в╕д `EXPERT`, `CXL_MEM`, `CXL_FEATURES` та EDAC;
- `CXL_EDAC_SCRUB`, `CXL_EDAC_ECS` ╕ `CXL_EDAC_MEM_REPAIR` - окрем╕ optional options;
- Kconfig прямо опису╓ ╖х як експертн╕ можливост╕ для керування memory RAS, а не обов'язкову базову функц╕ю.

Отже, в╕дсутн╕сть EDAC scrub/repair sysfs tree сама по соб╕ не означа╓ несправн╕сть CXL device. Треба в╕др╕зняти: kernel option вимкнений, драйвер не завантажений, callbacks не заре╓строван╕, пристр╕й не п╕дтриму╓ capability або enumeration ще не завершена. WSM не повинен вмикати `EXPERT` options лише заради preflight ╕ не повинен торкатися ╖хн╕х RW/WO control attributes.

## Privacy та експорт зв╕ту

- Не читати й не експортувати `/sys/bus/pci/devices/<BDF>/serial_number` або CXL `memX/serial`: Linux ABI прямо зверта╓ увагу на чутлив╕сть serial number.
- Не збер╕гати й не надсилати raw poison addresses, HPA/DPA coordinates, device event payloads або дампи mailbox/SPDM.
- Не вважати BDF глобально стаб╕льною ╕дентичн╕стю пристрою; для зовн╕шньо╖ телеметр╕╖ ╖╖ сл╕д опускати або нормал╕зувати.
- Локальний зв╕т може м╕стити достатн╕ для сум╕сност╕ vendor/device IDs та нормал╕зован╕ capability names, але ун╕кальн╕ ╕дентиф╕катори мають бути в╕дсутн╕ за замовчуванням.
- Не запускати `lspci -vvv` або сторонн╕й зб╕рний ╕нструмент ╕з припущенням, що в╕н не чита╓ serial/extended capability data; allowlist ма╓ бути на р╕вн╕ джерел ╕ конкретних файл╕в.

## Рекомендований м╕н╕мум для WSM

**Можна розглядати як optional query-only evidence п╕сля окремого узгодження schema/collector:**

- наявн╕сть ╕ перел╕к ╕дентиф╕катор╕в `doe_features`;
- стан уже наявного `authenticated` (лише читання, з позначенням native чи TSM path);
- наявн╕сть TSM та read-only `dsm` / `bound`, якщо вони вже експонуються;
- CXL `firmware_version`, capacity, NUMA affinity та `security/state`;
- CXL `dirty_shutdown` як окремий reliability counter ╕з верс╕╓ю ядра та контекстом enumeration.

**Не включати до автоматичного preflight:** будь-як╕ записи в sysfs; створення/розрив SPDM session; TDISP bind/unbind; poison list retrieval; scrub/ECS/repair; firmware upload; sanitize/erase; raw serials, poison addresses та чутлив╕ event records.

Для в╕дсутнього або недоступного атрибута використовувати явн╕ стани на кшталт `unknown`, `not-exposed`, `not-enumerated`, `permission-denied` або `not-applicable`. Не перетворювати в╕дсутн╕сть атрибута на `unsupported`, `false` або нуль без доказу.

## Нов╕ upstream-розробки: TDX Trusted I/O

16 листопада 2026 року опубл╕ковано [RFC series "TDX: Enable PCIe link encryption for trusted I/O"](https://lists.openwall.net/linux-kernel/2026/11/16/1670). Сер╕я пропону╓ TDX-host TSM driver, що використову╓ SPDM через DOE та налаштову╓ PCIe IDE stream. Автор прямо познача╓ ╖╖ як early-review RFC, яка ще не проходила запитаний review x86 maintainers; частина SEAMCALL wrappers на момент листа ще не була опубл╕кована, а CTLV attestation flow перебував у дискус╕╖.

Це перспективний напрям для майбутн╕х платформ ╕з confidential computing, але **не базова функц╕я WSM ╕ не ознака, що конкретне обладнання вже п╕дтриму╓ться**. У ц╕й робот╕ не ╕нтегрувати RFC-патч╕, не вмикати TDX, не запускати TSM connect та не додавати security gate до ╕нсталятора. Повернутися до теми п╕сля проходження upstream review/merge та появи в╕дтворюваних platform tests.

## Наступн╕ кроки

1. Передати висновки власникам контракту report schema (#5), collector (#6/#16) ╕ topology (#18).
2. Окремо погодити назви evidence states ╕ privacy allowlist до будь-яко╖ реал╕зац╕╖.
3. Лише п╕сля погодження створювати вузьк╕ unit tests на synthetic sysfs fixtures; не потребувати ф╕зичного CXL/TDX обладнання для перев╕рки заборони запису.
4. Збер╕гати це досл╕дження як необов'язковий додаток. Воно не зм╕ню╓ installer verdict ╕ не затриму╓ базову x86_64 desktop-╕нсталяц╕ю.
