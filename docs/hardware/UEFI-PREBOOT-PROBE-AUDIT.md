# Аудит безпечного UEFI pre-boot provider

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Статус: досл╕дницький протокол, не реал╕зац╕я EFI application ╕ не дозв╕л зм╕нювати report schema.
Критичний шлях: **н╕** - досл╕дження не блоку╓ перший preview-образ.
Дата: 2026-11-25. Задача: [#92](https://github.com/juv4uk/wsm-desktop/issues/92).

## Р╕шення

Не переносити wsm-os/probe/handoff-probe.c у WSM Desktop як готовий preflight-компонент. Це корисний досл╕дницький UEFI-зразок, але в╕н збира╓ зайвий execution state, друку╓ ф╕зичн╕ адреси та викону╓ WRMSR п╕д час читання microcode revision.

Рекомендований напрям - окремий м╕н╕мальний UEFI application ╕з вузьким allowlist. В╕н доповню╓ Linux/sysfs collector, але не зам╕ню╓ докази про driver binding, runtime firmware, DRM/KMS або функц╕ональну працездатн╕сть.

Цей аудит не дода╓ EFI binary, не зм╕ню╓ hardware-report schema v1.0.0 ╕ не викону╓ firmware/host operations.

## Походження та повторне використання

У juv4uk/wsm-os знайдено:
- probe/handoff-probe.c - UEFI application, що чита╓ стан до ExitBootServices();
- probe/build.sh - Clang target x86_64-unknown-windows та lld-link, заголовки gnu-efi без runtime-б╕бл╕отеки;
- probe/README.md - меж╕ handoff, exit-boundary та physical-boot probes.

SHA у issue #92 не резолвиться: 12b36c0d17e13b8cd2bb7999f82ac2511d30ea8e поверта╓ 404 в╕д GitHub API. Фактична ╕стор╕я файла:
| Commit | Зм╕на |
| --- | --- |
| [477dad9c9dd9731a94707168f72e2271b9919fd5](https://github.com/juv4uk/wsm-os/commit/477dad9c9dd9731a94707168f72e2271b9919fd5) | Початковий live UEFI handoff probe |
| [ab194e332ddecf06ff1b28b8cb88f1c30de25ba9](https://github.com/juv4uk/wsm-os/commit/ab194e332ddecf06ff1b28b8cb88f1c30de25ba9) | Додано вим╕рювання TSC парою читань |

Джерела: [handoff-probe.c](https://github.com/juv4uk/wsm-os/blob/main/probe/handoff-probe.c), [probe README](https://github.com/juv4uk/wsm-os/blob/main/probe/README.md), [build.sh](https://github.com/juv4uk/wsm-os/blob/main/probe/build.sh).

### Л╕ценз╕йна межа

wsm-os ма╓ власну текстову л╕ценз╕ю ВОЛЬНОСТ╤. У перев╕реному handoff-probe.c нема╓ окремого SPDX-╕дентиф╕катора або file-level grant, але обидва репозитор╕╖ належать тому самому правовласнику й поширюються п╕д одн╕╓ю л╕ценз╕╓ю - [LICENSING.md](../../docs/LICENSING.md). Тому питання сум╕сност╕ л╕ценз╕й м╕ж wsm-os ╕ WSM Desktop знято; лиша╓ться техн╕чне р╕шення, чи варто взагал╕ переносити цей probe (див. висновок вище).

Цей аудит не коп╕ю╓ вих╕дний код. Для майбутньо╖ реал╕зац╕╖ потр╕бне явне уточнення/дозв╕л правовласника або незалежна clean-room реал╕зац╕я за публ╕чною UEFI Specification. Не робити висновок про несум╕сн╕сть л╕ценз╕й без окремого правового р╕шення.

### Параметри QEMU machine profile з wsm-os-lisp

Для тестового harness доречно повторно використати параметри [machine profile](https://github.com/juv4uk/wsm-os-lisp/blob/main/contracts/qemu-m0-machine-profile.lisp): x86_64, q35, OVMF, 128 MiB RAM, COM1 115200 8N1, display off, reboot disabled, timeout 30 секунд. Цей файл опису╓ конф╕гурац╕ю тестового середовища; в╕н **не м╕стить OVMF firmware image, готового disk fixture чи snapshot**. Сам firmware binary ма╓ походити з окремо визначеного та заф╕ксованого пакета/джерела harness. Ц╕ параметри не ╓ production machine profile або WSM schema. Результат такого запуску ма╓ provenance `qemu-ovmf`, не `physical-uefi`.

## Аудит наявного probe

| Наявна д╕я/поле | Межа | Р╕шення WSM |
| --- | --- | --- |
| CPUID vendor/family/model/stepping | У QEMU опису╓ емульовану CPU model | Дозволити з provenance |
| APIC ID | Зайва ╕дентиф╕кац╕йна деталь | Не збирати |
| CR0/CR3/CR4, EFER, RSP/RFLAGS, GDTR/IDTR | Внутр╕шн╕й execution state та адреси | Не збирати |
| Дов╕льн╕ MSR reads | Непотр╕бн╕ inventory; залежать в╕д CPU/platform | Не збирати |
| write_msr(0x8B, 0) перед CPUID для IA32_BIOS_SIGN_ID | Викону╓ WRMSR | Не включати у strict read-only v1 |
| TSC RDTSC до/п╕сля Stall | Тайм╕нг, не доказ сум╕сност╕ | Не збирати |
| GetMemoryMap aggregate counts | Snapshot до ExitBootServices; allocation може зм╕нити map | Лише агрегати за типами |
| ACPI RSDP / SMBIOS presence | Не доводить вал╕дн╕сть таблиць | Т╕льки boolean presence |
| GOP current mode | Firmware graphics handoff | Розд╕льн╕сть, pixel format, pixels-per-scanline |
| GOP FrameBufferBase | Ф╕зична адреса | Не виводити й не сер╕ал╕зувати |

### Microcode: точне формулювання

read_live_microcode_revision() запису╓ нуль у MSR IA32_BIOS_SIGN_ID (0x8B), виклика╓ CPUID(1), пот╕м чита╓ MSR. Intel SDM опису╓ це як арх╕тектурну процедуру отримання signature поточного microcode; це не завантаження нового microcode через IA32_BIOS_UPDT_TRIG. Водночас рег╕стр ма╓ доступ R/W ╕ helper викону╓ WRMSR. За правилом WSM "preflight не зм╕ню╓ апаратний стан" цей показник в╕дклада╓ться з першо╖ верс╕╖.

Джерела: [Intel SDM Vol. 3A, п.12.11.7](https://cdrdv2-public.intel.com/874240/325462-090-sdm-vol-1-2abcd-3abcd-4.pdf), [Intel SDM Vol. 4 - IA32_BIOS_SIGN_ID](https://cdrdv2-public.intel.com/774500/335592-sdm-vol-4.pdf).

## Рекомендований allowlist

М╕н╕мальний незалежний UEFI application може збирати:
1. Execution provenance не визнача╓ться самим EFI application. Контрольований QEMU harness може виставити `qemu-ovmf`, бо сам запуска╓ заф╕ксовану OVMF image у в╕дом╕й конф╕гурац╕╖. `physical-uefi` дозволяти лише за окремим перев╕реним записом про ф╕зичне завантаження та канал отримання виводу; не виводити його з CPUID, SMBIOS або в╕дсутност╕ hypervisor bit.
2. CPUID: vendor, normalized family/model/stepping; без APIC ID та ун╕кальних CPU identifiers.
3. UEFI protocol presence: факт запуску UEFI application, GOP, ACPI RSDP entry та SMBIOS entry; EFI variables не читати.
4. GOP current mode: horizontal/vertical resolution, PixelFormat, PixelsPerScanLine; без FrameBufferBase, PixelInformation masks ╕ framebuffer contents; не викликати SetMode().
5. Memory-map summary: counts стор╕нок/дескриптор╕в за типами; без `PhysicalStart`, `VirtualStart`, д╕апазон╕в чи повно╖ карти. **Не входить у перший M0:** `GetMemoryMap()` потребу╓ буфера, allocation якого саме зм╕ню╓ memory map; спочатку потр╕бн╕ окремий повторюваний тест ╕ п╕дтвердження, що агрегат ма╓ практичну ц╕нн╕сть.
6. Firmware table presence: т╕льки acpi_rsdp_present ╕ smbios_present; без адрес, raw bytes, OEM strings, serials, UUID чи asset tags.

Ус╕ значення - pre-boot evidence з явним provenance. Provenance дода╓ зовн╕шн╕й capture harness, а не самозв╕т EFI application. В╕дсутн╕сть протоколу/поля лиша╓ться `unknown` або `not-exposed`, а не "несум╕сний".

## Заборонен╕ операц╕╖ та дан╕

Для автоматичного preflight заборонити:
- будь-який WRMSR, включно з IA32_BIOS_SIGN_ID; дов╕льн╕ MSR writes/reads та PCI configuration-space probing;
- NVRAM, EFI variables, flash, firmware update interfaces;
- ExitBootServices() або власний OS handoff;
- GOP SetMode(), Blt у framebuffer чи зм╕ну display state;
- file writes, розм╕тку/форматування том╕в, writable-volume scanning, disk/USB writes;
- raw physical addresses, memory ranges, ACPI/SMBIOS raw tables, SMBIOS serial/UUID/asset tags, framebuffer base, raw CPU registers;
- мережу, package downloads, telemetry або hardware report upload.

Не використовувати probe/physical-boot-probe.c: в╕н запису╓ log на кожен доступний writable volume. Не використовувати probe/exit-boundary-probe.c: в╕н виклика╓ ExitBootServices() ╕ належить до ╕ншого boot-handoff експерименту. ╤нш╕ entropy/ME/CSME probes не входять у цю задачу.

## Семантичн╕ меж╕

| Observation | Можна стверджувати | Не можна стверджувати |
| --- | --- | --- |
| GOP mode доступний | Firmware надало pre-boot graphics protocol ╕ mode metadata | Linux DRM/KMS driver bound, connector active або desktop display functional |
| CPUID у QEMU | Ц╕ values пов╕домила емульована CPU model | Це ф╕зичний CPU |
| ACPI RSDP present | UEFI System Table м╕стить RSDP pointer | Ус╕ ACPI tables вал╕дн╕/повн╕ |
| SMBIOS entry present | Firmware опубл╕кувала entry point | Ус╕ SMBIOS fields правильн╕ або безпечн╕ |
| UEFI memory map summary | Firmware пов╕домило snapshot descriptors до завершення Boot Services | Linux MemAvailable, allocator capacity або runtime memory pressure |
| GOP + Linux PCI enumeration | Два окрем╕ evidence sources | Автоматичний зв'язок GOP ╕з конкретним DRM connector без окремого доказу |

### Memory map - лише pre-boot snapshot

UEFI GetMemoryMap() поверта╓ descriptors ус╕х описаних firmware memory regions, включно з вид╕леною/зарезервованою пам'яттю. До ExitBootServices() карта належить firmware; allocation буфера може зм╕нити карту, а MapKey зм╕ню╓ться при ╖╖ зм╕н╕. Збер╕гати т╕льки агрегован╕ counts з provenance; не прир╕внювати до Linux runtime memory.

Джерела: [UEFI 2.11 - GetMemoryMap](https://uefi.org/specs/UEFI/2.11/07_Services_Boot_Services.html), [ACPI 6.6 - UEFI GetMemoryMap](https://uefi.org/specs/ACPI/6.6/15_System_Address_Map_Interfaces.html).

### GOP не ╓ Linux display test

UEFI GOP - програмна абстракц╕я pre-boot graphics. Специф╕кац╕я нада╓ OS loader mode metadata ╕ framebuffer access до завантаження повноц╕нного OS graphics driver. GOP presence не доводить Linux DRM/KMS binding або роботу робочого столу.

Джерело: [UEFI 2.11, п.12.9 Graphics Output Protocol](https://uefi.org/specs/UEFI/2.11/12_Protocols_Console_Support.html).

### ACPI та SMBIOS privacy

ACPI RSDP призначений для надання ф╕зично╖ адреси RSDT/XSDT, отже raw pointer/table addresses не потрапляють у report. SMBIOS може м╕стити System Serial Number та UUID; для першого preflight достатньо presence entry point.

Джерела: [ACPI 6.6, п.5.2.5 RSDP](https://uefi.org/specs/ACPI/6.6/05_ACPI_Software_Programming_Model.html), [DMTF SMBIOS Specification 3.9.0](https://www.dmtf.org/sites/default/files/standards/documents/DSP0134_3.9.0.pdf).

## Наступний QEMU/OVMF fixture

Л╕ценз╕йну межу для власних файл╕в WSM з `wsm-os` знято: обидва репозитор╕╖ використовують `LicenseRef-VOLNOSTI`, а право на роботу з власним кодом заф╕ксоване у [LICENSING.md](../../docs/LICENSING.md). Це не створю╓ потреби коп╕ювати probe: нову програму все одно пишемо незалежно, за UEFI Specification, без перенесення небезпечних операц╕й.
- написати незалежний м╕н╕мальний EFI application за allowlist вище;
- використати q35/OVMF, 128 MiB, COM1 115200 8N1, display off, reboot disabled, timeout 30s;
- запускати QEMU TCG без host disks, NIC ╕ дов╕льного folder/device passthrough; EFI payload експонувати через virtual FAT у read-only режим╕; firmware CODE та VARS подавати read-only, якщо обраний OVMF build може виконати fallback boot без запису NVRAM;
- передавати т╕льки обмежений sanitized report через serial;
- маркувати результат qemu-ovmf, не видавати його за physical measurement;
- додати negative tests на address/serial/UUID/raw table/MSR write/SetMode/disk-write leakage та GOP->DRM conflation.

На цьому етап╕ перев╕ряти лише serializer ╕ policy. Не п╕дм╕няти hardware-report.schema.json v1.0.0: окремий pre-boot evidence envelope/versioning потребу╓ погодження з власником schema у #5.

## План та висновок

1. Source/licensing/security audit ╕ policy guardrails - **готово** в [PR #102](https://github.com/juv4uk/wsm-desktop/pull/102).
2. Погодити з власником #5 окремий versioned pre-boot envelope; до цього не зм╕нювати hardware-report schema v1.0.0.
3. Реал╕зувати незалежний м╕н╕мальний UEFI application лише як ╕зольований support/test artifact.
4. Додати sanitized QEMU/OVMF fixture, provenance `qemu-ovmf` та negative tests.
5. Лише п╕сля fixture вир╕шити, чи ма╓ provider достатню ц╕нн╕сть для installer plan, чи лиша╓ться support artifact.

Поточний висновок: л╕ценз╕йне питання м╕ж власними репозитор╕ями знято; повторно використати можна досв╕д, перел╕к facts, toolchain discovery та QEMU profile. Наявний probe як ╓ не переносити; незалежний provider ╕ sanitized QEMU fixture ще не реал╕зован╕; ф╕зичний запуск не виконувався. `physical-uefi` не можна проставляти лише на п╕дстав╕ тексту, виведеного EFI application.

## Оновлення 2026-11-26: дв╕ нов╕ проби в wsm-os/probe

Перев╕рка `wsm-os/probe` на 26.11.2026 знайшла дв╕ проби, яких нема╓ в таблиц╕ вище. Обидв╕ св╕домо поза межами WSM, ╕ причина не в смаку.

**`physical-boot-probe.c`** пише `\WSM-PROBE-LOG.TXT` на **кожен** writable FAT-том, який бачить firmware. Це прямий конфл╕кт ╕з пол╕тикою read-only preflight ([#3](https://github.com/juv4uk/wsm-desktop/issues/3)): ╕нструмент, який зм╕ню╓ чуж╕ диски, не може бути частиною перев╕рки, нав╕ть якщо пише лише текстовий лог. Другий ефект - приватн╕сть: той самий лог м╕стить адреси й execution state, а файл ляга╓ на нос╕й, який користувач пот╕м комусь переда╓. Якщо WSM колись знадобить ф╕зичний pre-boot зб╕р, в╕н ма╓ писати лише на нос╕й, з якого завантажився, ╕ лише п╕сля явно╖ згоди.

**`wsm-probe-driver.c`** - вар╕ант як `EFI_FV_FILETYPE_DRIVER`, вбудований у firmware ╕ автоматично викликаний DXE-диспетчером п╕д час boot, якщо його включено до firmware volume. Це не файловий лог, але й не read-only probe: код чита╓ попередню власну EFI variable через `GetVariable`, зб╕льшу╓ `BootCounter` ╕ виклика╓ `SetVariable` для `WsmProbeData` з `EFI_VARIABLE_NON_VOLATILE | EFI_VARIABLE_BOOTSERVICE_ACCESS | EFI_VARIABLE_RUNTIME_ACCESS`. Отже, в╕н запису╓ ст╕йкий стан у firmware NVRAM, який пережива╓ перезавантаження; повторний запуск зм╕ню╓ значення л╕чильника. Окр╕м цього, driver викону╓ `WRMSR` для `IA32_BIOS_SIGN_ID` та чита╓ `BOOTGUARD_SACM_INFO`, а також зчиту╓ TSC п╕сля `Stall`. Для WSM це поза межами за визначенням: жодних автоматичних firmware-variable writes, MSR writes або boot-time компонент╕в без явного р╕шення власника. Окремо сл╕д врахувати upstream-пастку: application ╕ driver не вза╓мозам╕нн╕ - driver мусить повернутися, ╕накше DXE-диспетчер заблоку╓ться; саме тому в wsm-os це два окрем╕ файли.

**Л╕ценз╕я.** Обидва файли п╕д т╕╓ю ж л╕ценз╕╓ю ВОЛЬНОСТ╤, тому висновок розд╕лу "Л╕ценз╕йна межа" вище не зм╕ню╓ться.

**Що з цього варто взяти.** Н╕чого з коду. Варто взяти дисципл╕ну оформлення: кожна проба в wsm-os ма╓ власний заголовок, який поясню╓, чому це окремий файл, а не редагування попереднього, ╕ як╕ реальн╕ обмеження середовища в╕н обходить. Для аудиту важливо розр╕зняти filesystem writes, persistent EFI-variable writes та MSR writes: ус╕ три типи ╓ зм╕ною стану й заборонен╕ автоматичним WSM preflight. Це та сама практика доказовост╕, яко╖ WSM вимага╓ в╕д ADR.

Джерела: [physical-boot-probe.c](https://github.com/juv4uk/wsm-os/blob/main/probe/physical-boot-probe.c), [wsm-probe-driver.c](https://github.com/juv4uk/wsm-os/blob/main/probe/wsm-probe-driver.c), [wsm-os/LICENSE](https://github.com/juv4uk/wsm-os/blob/main/LICENSE).
