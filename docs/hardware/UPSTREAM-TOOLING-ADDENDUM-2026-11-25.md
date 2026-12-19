# Доповнення до аудиту upstream-╕нструмент╕в WSM - 25.11.2026

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **досл╕дницьке доповнення; не ╓ затвердженим ман╕фестом**
- Критичний шлях: **н╕** - досл╕дження не блоку╓ перший preview-образ
- Батьк╕вська задача: [#4 - аудит апаратних ╕нструмент╕в ╕ джерел](https://github.com/juv4uk/wsm-desktop/issues/4)
- Пов'язан╕ контракти: [#16 - driver/runtime firmware evidence](https://github.com/juv4uk/wsm-desktop/issues/16), [#18 - device topology](https://github.com/juv4uk/wsm-desktop/pull/42), [#20 - display compatibility](https://github.com/juv4uk/wsm-desktop/pull/20), [#25 - network readiness](https://github.com/juv4uk/wsm-desktop/pull/25)
- Це досл╕дження upstream-можливостей, а не затверджений пакетний ман╕фест WSM.

## Короткий висновок

WSM варто будувати не навколо одного "детектора сум╕сност╕", а навколо к╕лькох незалежних read-only джерел, кожне з яких ма╓ вузьку семантику та власне походження доказу. Жоден з ╕нструмент╕в нижче сам по соб╕ не може видати глобальний verdict "комп'ютер сум╕сний".

## Нов╕ кандидати

| Джерело | Що може додати WSM | Межа доказу | Рекомендована роль |
| --- | --- | --- | --- |
| [hwloc 2.16.0](https://www.open-mpi.org/software/hwloc/v2.16/) | ╤╓рарх╕я CPU/cache/NUMA/CXL та locality PCI/I/O-пристро╖в, включно з окремими accelerator providers; XML topology export | I/O discovery вимкнено за замовчуванням у звичайному API та потребу╓ п╕дтримки ОС; для повного PCI discovery може знадобитися libpciaccess. Не опису╓ USB interface binding або GPU->DRM connector->monitor | Опц╕йний provider для CPU<->NUMA<->PCI locality, не зам╕на зв'язк╕в #18 |
| [libdisplay-info 0.4.0](https://gitlab.freedesktop.org/emersion/libdisplay-info) | EDID/DisplayID decode; рел╕з додав DisplayID v1 Type IV timings та DisplayID v2 CTA-861 blocks | Advertised timing не ╓ KMS-exposed mode, active mode або functional pass. High-level API краще ╕золю╓ споживача в╕д зм╕н low-level API | Опц╕йний parser у display lane поруч ╕з kernel DRM/KMS observations |
| [drm_info 2.10.0](https://gitlab.freedesktop.org/emersion/drm_info) | Локальний DRM device/property inventory, JSON output через `drm_info -j` | JSON може м╕стити GPU/monitor identifiers; output/version contract треба pin-ити. Не доводить, що режим реально працю╓ або що мон╕тор ф╕зично п╕дключений до конкретного GPU без явного topology edge | Опц╕йний локальний DRM provider; без upload у DRM database |
| [systemd hwdb 262](https://www.freedesktop.org/software/systemd/man/262/hwdb.html) | Локальне з╕ставлення modalias-под╕бних ключ╕в ╕з udev property/value metadata; п╕дтриму╓ окремий query шлях | Нормал╕зац╕я назви/властивостей не доводить driver binding, runtime firmware load чи роботу пристрою | Допом╕жний шар назв ╕ quirks, не compatibility oracle |
| [PCIe AER sysfs counters](https://github.com/torvalds/linux/blob/master/Documentation/ABI/testing/sysfs-bus-pci-devices-aer) | Correctable, non-fatal та fatal PCIe error counters для AER-capable пристро╖в: `aer_dev_correctable`, `aer_dev_nonfatal`, `aer_dev_fatal` ╕ root-port totals | Л╕чильники означають помилки "as seen/reported" в╕дпов╕дним компонентом. Endpoint-проблема може ╕нкрементувати link partner/root port, а endpoint - показувати нуль. В╕дсутн╕сть файла не означа╓ нуль | Додаткове read-only спостереження про PCIe link/error history з BDF джерела та timestamp |
| [devlink health](https://docs.kernel.org/6.19/networking/devlink/devlink-health.html) | `devlink health show` може показати status/config заре╓строваних драйвером health reporters для NIC/switch/accelerator | Покриття залежить в╕д драйвера. `diagnose` виклика╓ driver callback ╕ ма╓ admin-only netlink permission; `dump show` може згенерувати новий dump; `recover`, `test`, `set`, `dump clear` не ╓ пасивними | Лише опц╕йний status query через `show`; ╕нш╕ команди - окремий consent-based support mode |
| [VKMS](https://docs.kernel.org/gpu/vkms.html) + [IGT GPU Tools](https://gitlab.freedesktop.org/drm/igt-gpu-tools) | В╕ртуальний DRM/KMS display для headless CI/VM перев╕рок | Для VKMS потр╕бно завантажити модуль/налаштувати configfs; IGT може вимагати окремо╖ сес╕╖ без compositor-а. Це зм╕ню╓ стан тестового kernel ╕ не ╓ live preflight | ╤зольована CI/VM lane, не probe на ф╕зичному ПК |
| [fwupd HSI](https://fwupd.github.io/hsi.html) | Окрем╕ показники firmware/platform security posture | Security posture не доводить наявн╕сть runtime firmware blob, усп╕шне виконання `request_firmware()` чи ╕н╕ц╕ал╕зац╕ю пристрою | Окремий security report; не зм╕шувати з #16 compatibility evidence |

## Додатков╕ hardware providers: AMD SMI та CXL sysfs

### AMD SMI - окремий accelerator provider

AMD SMI ╓ наступником ROCm SMI та нада╓ API для GPU/device management, telemetry ╕ topology. Оф╕ц╕йна документац╕я 27.2.0 п╕дтверджу╓ п╕дтримку Linux bare metal та Linux VM guests; WSL2 позначено як experimental. Для побудови WSM adapter-а:

- В╕ддати перевагу Python або C++ API. AMD прямо познача╓ CLI як приклад для розробки telemetry tools ╕ рекоменду╓ б╕бл╕отечний API як над╕йн╕ше джерело даних.
- За наявност╕ AMD GPU та завантаженого `amdgpu` драйвера optional topology provider може пов╕домляти GPU<->GPU access, abstracted hop/weight, link type, NUMA bandwidth та P2P capabilities (coherency, atomics, DMA, bidirectional).
- JSON output CLI може бути зручним для експеримент╕в, але не ╓ стаб╕льним WSM report schema. Adapter ма╓ бути version-pinned ╕ тримати окремо vendor-native observations та report-local device IDs.
- AMD SMI - telemetry/topology evidence, не доказ сум╕сност╕ для boot або display path. В╕дсутн╕сть AMD SMI/ROCm не означа╓ несум╕сн╕сть AMD GPU; цей provider не повинен бути обов'язковим preflight dependency.
- Не викликати mutating CLI commands на етап╕ inventory: документац╕я CLI також м╕стить `set` та `reset`. Використовувати т╕льки окремо reviewed read-only queries; telemetry values можуть зм╕нюватися в час╕ й не ╓ статичними hardware identity.
- У ROCm 10.2.0 (2026-11-18) AMD SMI 27.2.0 додав ╓диний `amdsmi_get_link_topology()` API для bare metal: link weight/status/type, hop count ╕ framebuffer-sharing data; в╕н ма╓ Python та Rust bindings. У т╕й сам╕й верс╕╖ опубл╕ковано Python library `amdsmi` 27.2.0 на PyPI без вимоги встановлювати весь ROCm SDK, але залишаються вимоги Linux x86_64, glibc >= 2.27, драйвера `amdgpu` та `libdrm`. Це потенц╕йний спос╕б окремо пакувати optional provider, а не п╕дстава для `pip install` або мережевого встановлення п╕д час preflight.

Для `amdsmi_get_link_topology()` не перетворювати поля на прост╕ verdict-и:
- `num_hops` - абстрактн╕ кроки тополог╕╖ (обмежен╕ 255), а не к╕льк╕сть ф╕зичних xGMI links;
- `link_status` опису╓ API status enum, але AMD окремо застер╕га╓, що це **не link-health ╕ не P2P-access status**; усп╕шн╕ bare-metal виклики нараз╕ можуть повертати `ENABLED` нав╕ть коли CLI перев╕рка доступност╕ P2P да╓ ╕нший результат;
- `fb_sharing = 0` означа╓ "недоступний або запит не вдався", тому не можна записувати це як доведене `P2P=false` без додаткового статусу/причини;
- API викону╓ посл╕довн╕ запити, тому результати р╕зних пар можуть належати до трохи р╕зних момент╕в часу; збер╕гати timestamp кожного спостереження або сп╕льний короткий collection window;
- `amdsmi_init()` за замовчуванням ╕н╕ц╕ал╕зу╓ GPU. CPU initialization - окрема опц╕я й потребу╓ `amd_hsmp` та HSMP, ув╕мкненого в BIOS; за в╕дсутност╕ цього шляху не позначати AMD GPU provider як failed ╕ не робити CPU telemetry обов'язковою.

Джерело точних пол╕в та обмежень: [AMD SMI 27.2.0 Python API reference](https://rocm.docs.amd.com/projects/amdsmi/en/docs-10.2.0/reference/amdsmi-py-api.html), функц╕я `amdsmi_get_link_topology` ╕ розд╕л `amdsmi_init`.

Джерела: [AMD SMI 27.2.0, документац╕я ROCm 10.2.0](https://rocm.docs.amd.com/projects/amdsmi/en/docs-10.2.0/), [AMD SMI CLI guidance 27.2.0](https://rocm.docs.amd.com/projects/amdsmi/en/docs-10.2.0/how-to/amdsmi-cli-tool.html), [AMD SMI topology output 27.2.0](https://rocm.docs.amd.com/projects/amdsmi/en/docs-10.2.0/how-to/amdsmi-cli-tool.html#amd-smi-topology).

### CXL sysfs - тип╕зована fabric topology та memory locality

Linux kernel експону╓ CXL fabric у `/sys/bus/cxl/devices/`: root/port/endpoint objects, decoders, memory devices (`memX`), regions ╕ DAX regions. Це важливий майбутн╕й source для workstation/server-class memory topology, яку плоский PCI inventory не опису╓.

Корисн╕ read-only observations, якщо CXL subsystem присутн╕й:
- `devtype`, `uport`, `parent_dport`, downstream port links ╕ декодери для в╕дтворення root->host bridge/switch->endpoint path;
- decoder `start`, `size`, `target_list`, `interleave_ways`, `interleave_granularity`, `mode` (лише читання значення; не писати в атрибут);
- `memX/numa_node`, `ram/size`, `pmem/size`, `firmware_version`, `security/state` там, де вони наявн╕;
- endpoint `CDAT` як read-only capability/latency-bandwidth metadata source, якщо DOE mailbox та CDAT read доступн╕.

**Критична межа relationship inference:** kernel CXL driver documentation прямо зазнача╓, що endpoint ╓ лог╕чним port object ╕ один physical memory device може представляти к╕лька endpoints; в╕дпов╕дн╕сть endpoint<->memdev не гаранту╓ться окремим sysfs relationship. Якщо нема╓ прямого kernel-provided link, WSM ма╓ лишати ребро unknown, не з'╓днувати за близьк╕стю, однаковою назвою чи порядком enumeration.

Не торкатися writable/side-effecting CXL controls п╕д час preflight: зокрема `/sys/bus/cxl/flush`, decoder mode/target configuration, unbind/reset, `cxl create`, `cxl set` або под╕бних операц╕й. Для v1 це read-only snapshot ╕з provenance, не memory reconfiguration чи security attestation.

Джерела: [Linux CXL Driver Operation](https://www.kernel.org/doc/html/latest/driver-api/cxl/linux/cxl-driver.html), [Linux CXL Driver Theory of Operation](https://origin.kernel.org/doc/html/latest/driver-api/cxl/theory-of-operation.html), [Linux 6.19 CXL sysfs ABI](https://www.kernel.org/doc/html/v6.19/admin-guide/abi-testing.html).

## Детальн╕ меж╕ hwloc I/O locality

Оф╕ц╕йна документац╕я hwloc 2.16.0 уточню╓ к╕лька важливих умов, як╕ мають бути явними в WSM adapter-╕:

- **I/O discovery не активу╓ться типовим API за замовчуванням.** Його потр╕бно явно вмикати до завантаження topology, наприклад через `HWLOC_TYPE_FILTER_KEEP_IMPORTANT` або точковий filter для потр╕бних тип╕в. Не вмикати `KEEP_ALL` автоматично в preflight лише заради "повн╕шого" зв╕ту.
- **Фактична locality I/O зараз визнача╓ться т╕льки на Linux.** На ╕нших ОС hwloc пом╕ща╓ I/O devices п╕д кореневий topology object, що не ╓ реальною NUMA locality.
- **Повн╕ше PCI/bridge discovery залежить в╕д libpciaccess.** Без нього Linux може побачити частину PCI topology, але втратити назви пристро╖в/bridge-╕в; частина платформ може вимагати прив╕ле╖в для певних probing-операц╕й. WSM не ма╓ п╕двищувати прив╕ле╖ лише для hwloc.
- **I/O object не несе власних CPU/node sets.** ╥хн╕ CPU/node sets ╓ NULL; locality потр╕бно отримувати проходом до найближчого non-I/O ancestor у topology tree. Не трактувати CPU set самого PCI/OS node як в╕домий.
- **PCI function ╕ software handle не обов'язково в╕дображаються 1:1.** Один PCI device може породити к╕лька OS-device handles (наприклад, HCA та к╕лька ╕нтерфейс╕в), а PCI graphics device може не мати доступного software handle; DRM `card0`/ `renderD128` у Linux component за замовчуванням filtered out як non-important.
- **Vendor accelerator backends - окремий optional layer.** NVML/RSMI/OpenCL/Level Zero можуть надати додатков╕ GPU/software device handles, але ╖хня доступн╕сть залежить в╕д build flags ╕ runtime libraries. Не запускати `lstopo` з широким default probing як безумовний preflight: документован╕ компоненти можуть пробуджувати GPU, ╕н╕ц╕ал╕зувати vendor runtime або виконувати додатков╕ звернення. Використовувати м╕н╕мальний explicit filter, ф╕ксувати backend/version ╕ пропускати provider, якщо його безпечн╕сть не п╕дтверджена.

Практичний висновок: WSM спершу збира╓ основн╕ report-local identity/relationship факти через sysfs/DRM/udev; hwloc може доповнити т╕льки п╕дтверджену CPU<->NUMA<->PCI locality. Його object tree не зам╕ню╓ schema #18 ╕ не може самост╕йно встановити GPU->connector->display, USB composite interface binding або реальне ф╕зичне п╕дключення.

Джерело: [hwloc 2.16.0 I/O Devices documentation](https://www.open-mpi.org/projects/hwloc/doc/v2.16.0/iodevices.html), зокрема розд╕ли *Enabling and requirements*, *OS devices*, *Consulting I/O devices and binding*; [hwloc 2.16.0 FAQ](https://www.open-mpi.org/projects/hwloc/doc/v2.16.0/faq.html) - особливост╕ lstopo та optional GPU runtimes.

## Додаткове оновлення: PCIe DOE/SPDM та CXL RAS

### PCIe DOE, CMA-SPDM, TDISP та IDE

Linux PCI sysfs тепер може експонувати directory `doe_features` для пристро╖в ╕з PCIe Data Object Exchange (DOE). Обов'язковий `doe_discovery` feature ма╓ значення `0001:00`; якщо пристр╕й п╕дтриму╓ CMA/SPDM та secure CMA/SPDM, документац╕я наводить додатков╕ feature IDs `0001:01` ╕ `0001:02`. Це **capability discovery**, не доказ усп╕шно╖ автентиф╕кац╕╖.

Окремий security state може з'являтися в `/sys/bus/pci/devices/<BDF>/tsm/` лише якщо ф╕зична function п╕дтриму╓ CMA-SPDM authentication ╕ TDISP та прийнята platform TSM driver-ом. Directory з'явля╓ться динам╕чно п╕сля завантаження TSM driver; до появи `/sys/class/tsm/tsm0` в╕дсутн╕сть `tsm/` не можна трактувати як unsupported.

Ключов╕ attributes мають р╕зн╕ семантики:

| Attribute | Семантика | Межа / preflight rule |
| --- | --- | --- |
| `doe_features/*` | Список DOE feature IDs, як╕ device пов╕домля╓ як п╕дтримуван╕ | Capability only; не означа╓, що SPDM session встановлено |
| `tsm/connect` | RW: створю╓ TSM connection; зазвичай встановлю╓ SPDM over PCIe DOE ╕ може встановити PCIe IDE | **Н╕коли не писати** в автоматичному preflight |
| `tsm/disconnect` | WO: розрива╓ TSM connection | Не викликати в preflight |
| `tsm/dsm` | RO: назва Device Security Manager; у connected state св╕дчить про secure-session connection | Можна читати лише як уже наявне state, без connect/disconnect |
| `tsm/bound` | RO: TSM binding для TDISP operational states LOCKED/RUN/ERROR | Це security/virtualization state, не функц╕ональна перев╕рка пристрою |
| `authenticated` | Native CMA-SPDM authentication status, або alias до TSM connect state, коли `tsm/` присутня | Вм╕ст залежить в╕д режиму TSM; reauthentication через запис не запускати |

Не зм╕шувати DOE feature IDs, authentication outcome, TDISP binding, IDE link encryption, driver binding та звичайну runtime functionality. Якщо TSM ще не завантажився або sysfs status недоступний - `unknown/not-collected`, не `unauthenticated`.

PCIe SPDM authentication належить до окремо╖ security pane. Вона не доводить, що Linux драйвер завантажено, runtime firmware blob присутн╕й/застосований, пристр╕й ╕н╕ц╕ал╕зовано або його функц╕я сум╕сна з installer-ом. Невдала authentication також не повинна непом╕тно зм╕нювати драйвер binding чи запускати автоматичний unbind/remove policy у WSM.

### CXL memory device RAS та security

Linux CXL sysfs нада╓ к╕лька потенц╕йних read-only спостережень для CXL memory devices/regions. Це не загальна функц╕я звичайного ПК без CXL hardware; provider ма╓ бути optional ╕ працювати лише коли kernel експону╓ в╕дпов╕дн╕ об'╓кти.

| Attribute | ABI semantics | WSM interpretation |
| --- | --- | --- |
| `memX/firmware_version` | RO: firmware revision ╕з Identify Memory Device output | Верс╕я, заявлена CXL device; не доказ оновлення або усп╕шно╖ runtime driver firmware request |
| `memX/ram/size`, `memX/pmem/size` | RO: volatile та persistent capacity | Capacity evidence, не compatibility verdict |
| `memX/numa_node` | RO: CPU NUMA affinity, коли платформа ╖╖ визначила | Допом╕жний topology/locality факт, якщо в╕н доступний |
| `memX/security/state` | RO: CXL security state (`disabled`, `sanitize`, а для persistent memory також `locked`/`unlocked`/`frozen`) | Security state; `sanitize` - спостереження процесу, не дозв╕л його запускати |
| `memX/trigger_poison_list` | WO: write `true` просить driver зчитати poison list з пристрою | **Не запускати** автоматично; це operation-triggering retrieval, не пасивний read |
| `nvdimm-bridge0/ndbusX/nmemY/cxl/dirty_shutdown` | RO: persistent count можливих data-loss dirty shutdown events; counter збер╕га╓ться через power loss та може wrap | ╤сторичний risk signal ╕з provenance; ненульове значення не локал╕зу╓ причину, нуль/в╕дсутн╕сть не гаранту╓ ц╕л╕сн╕сть |
| EDAC scrub controls | Unified sysfs controls абстрагують CXL patrol scrub, CXL ECS, ACPI RAS2/ARS та ╕нш╕ scrubbers | Для preflight не зм╕нювати scrub rates ╕ не запускати on-demand scrub; capability queries потребують окремого exact-ABI review |

Особливо важливо: `trigger_poison_list` ╓ write-only, отже його не можна сприймати як read-only спос╕б д╕знатися, чи ╓ poison. Не використовувати `sanitize`, `region/commit`, scrub-rate settings, on-demand scrub або repair controls у hardware preflight. Якщо poison/error records уже наявн╕ в kernel event stream, ╖х можна анал╕зувати за окремим privacy/redaction policy; не створювати новий device query автоматично.

### Категор╕╖ evidence

- **Capability**: пристр╕й пов╕домля╓, що ма╓ DOE feature або CXL capability.
- **Security state**: kernel/TSM зв╕ту╓ про authentication, secure-session або TDISP state.
- **Reliability history**: dirty-shutdown/poison/error record уже був заф╕ксований.
- **Runtime driver evidence**: окремо п╕дтверджу╓ driver binding та firmware request semantics.
- **Functional evidence**: доводить роботу конкретно╖ функц╕╖ в тестовому сценар╕╖.

Жодна з цих категор╕й не п╕дм╕ня╓ ╕ншу. Збер╕гати source BDF/report-local ID, точний attribute, час/boot session ╕ versioned provider; не експортувати PCI/CXL serials або raw memory addresses за замовчуванням.

Джерела:
- [Linux PCI sysfs ABI: DOE features, TSM, SPDM and TDISP](https://github.com/torvalds/linux/blob/master/Documentation/ABI/testing/sysfs-bus-pci) - у поточному upstream описан╕ `doe_features`, `tsm/connect`, `tsm/dsm`, `tsm/bound` та `authenticated` semantics.
- [Linux CXL sysfs ABI](https://gbmc.googlesource.com/linux/+/e003ef2cb1de41edda508ea1fdb21974f9f18dfb/Documentation/ABI/testing/sysfs-bus-cxl) - firmware_version, capacity, NUMA, security state, poison-list trigger, QoS, dirty-shutdown count.
- [Linux EDAC scrub control](https://docs.kernel.org/edac/scrub.html) - CXL patrol scrub/ECS та ╕нш╕ scrub capabilities; частина operations зм╕ню╓ scrub policy або запуска╓ роботу.
- [PCI CMA/SPDM sysfs RFC history](https://lkml.iu.edu/hypermail/linux/kernel/2602.1/03817.html) - authentication state та повторна автентиф╕кац╕я через write; WSM preflight не повинен запускати reauthentication.

## FWCTL - device firmware RPC, не ╕нвентаризац╕я сум╕сност╕

Linux **FWCTL (Firmware Control)** - upstream userspace API для обмежених RPC до firmware конкретно╖ device function. Це сп╕льний механ╕зм транспорту й enforcement scope; payload та операц╕╖ залишаються device- ╕ driver-specific. FWCTL ор╕╓нтований на debugging, management ╕ provisioning, а не лише на пасивний hardware inventory.

### Виявлення та прив'язка до пристрою

- Kernel експону╓ клас \`/sys/class/fwctl/fwctlNN/\` ╕ character device \`/dev/fwctl/fwctlNN\`.
- \`FWCTL_INFO\` поверта╓ device type та driver-defined metadata/capabilities. Це опис FW interface, а не verdict "пристр╕й сум╕сний" чи "працю╓".
- FWCTL instance можна пов'язати з ╕ншим subsystem object через sysfs ancestry/links (наприклад, PCI function або InfiniBand device). WSM ма╓ створювати report relationship лише за реальною sysfs relation, а не за номером \`fwctlNN\`, назвою ╕нтерфейсу чи порядком enumeration.
- Не кожна платформа або device function ма╓ FWCTL driver. В╕дсутн╕сть \`/sys/class/fwctl\` або node означа╓ \`not-collected/not-supported-by-current-kernel\`, а не несум╕сн╕сть пристрою.

### Kernel-enforced RPC scopes

| Scope | Семантика upstream | WSM policy |
| --- | --- | --- |
| \`FWCTL_RPC_CONFIGURATION\` | Read/write device configuration; kernel contract says writes in this scope leave the device fully supported. Exact effect, persistence and reset requirements remain driver/device-specific | Не викликати RPC у preflight; нав╕ть query дозволяти лише через reviewed provider-specific allowlist |
| \`FWCTL_RPC_DEBUG_READ_ONLY\` | Read-only debug information; сум╕сний ╕з kernel lockdown, без розкриття секрет╕в за контрактом FWCTL | Кандидат лише для окремого reviewed allowlist. Scope сам по соб╕ не встановлю╓, що конкретна в╕дпов╕дь корисна, стаб╕льна чи придатна до публ╕кац╕╖ |
| \`FWCTL_RPC_DEBUG_WRITE\` | Write до debug data; може вивести пристр╕й ╕з fully-supported state та taint-ить kernel | Заборонити в автоматичному preflight |
| \`FWCTL_RPC_DEBUG_WRITE_FULL\` | Full debug access; потребу╓ \`CAP_SYS_RAWIO\` ╕ taint-ить kernel | Заборонити в автоматичному preflight ╕ не обходити lockdown |

### Практичне значення для WSM

- **Не в╕дкривати \`/dev/fwctl/*\` ╕ не надсилати RPC у звичайному hardware preflight.** Нав╕ть якщо API сп╕льний, формат ╕ семантика команд визначаються конкретним driver/device type; FWCTL дозволя╓ не лише читання, а й configuration, flash, debugging та provisioning.
- Якщо в майбутньому буде потр╕бен opt-in support mode, в╕н повинен мати versioned allowlist за driver/device type, RPC opcode та scope; описувати точний effect кожно╖ операц╕╖; мати верхн╕ меж╕ request/response bytes ╕ timeout; вимагати явно╖ згоди до в╕дкриття device node; записувати provider/kernel/firmware version ╕ provenance, але не збер╕гати raw RPC payload без окремо╖ потреби.
- Не приймати дов╕льн╕ RPC id/payload ╕з CLI, report або зовн╕шнього profile. Не використовувати \`DEBUG_WRITE\`, \`DEBUG_WRITE_FULL\`, \`CONFIGURATION\` у preflight. Нав╕ть read-only RPC не ╓ функц╕ональним тестом ╕ не да╓ загального health verdict.
- Не п╕дм╕няти FWCTL ╕нструментами прямого доступу до PCI config space, \`/dev/mem\`, raw CR-space або старими privileged helper-модулями. Мета FWCTL - обмежений, kernel-mediated device RPC, не ще один raw hardware interface.
- FWCTL не ╓ зам╕ною \`fwupd\`/LVFS: в╕н забезпечу╓ device-native RPC transport, тод╕ як fwupd/LVFS - окрема система firmware update metadata/distribution.

NVIDIA MFT 4.38.0 документу╓ fwctl transport для п╕дтримуваних mlx5 NIC functions через \`/dev/fwctl/*\`; для деяких команд read ╕ write використовують р╕зн╕ scope. Наприклад, register GET позначений як \`DEBUG_READ_ONLY\`, register SET - як \`DEBUG_WRITE_FULL\`, а HCA capability query/set - як \`CONFIGURATION\`. Тому **не можна вважати весь MFT CLI read-only** лише тому, що в╕н використову╓ FWCTL. Це приклад одного vendor provider-а, не гарант╕я п╕дтримки вс╕х NVIDIA пристро╖в чи WSM kernels. [Kernel API contract](https://docs.kernel.org/userspace-api/fwctl/fwctl.html) defines the scopes; [NVIDIA MFT 4.38.0 over-FWCTL documentation](https://networking-docs.nvidia.com/mftswum/4.38.0/mft-over-fwctl) documents the mlx5 implementation (updated November 8, 2026). Its register GET/SET and HCA capability examples demonstrate that scope is selected per RPC, not per utility.

**Рекомендована роль:** optional expert/service integration п╕сля окремого threat model та package/kernel compatibility review; не core preflight dependency ╕ не джерело загального compatibility verdict.

## Правила ╕нтеграц╕╖

### PCIe AER

- Читати т╕льки наявн╕ AER sysfs attributes; н╕чого не записувати до ratelimit/config файл╕в.
- Збер╕гати BDF того об'╓кта, на якому фактично прочитано counter. Не переносити його на endpoint/link partner за здогадом.
- Розд╕ляти correctable, non-fatal ╕ fatal counters; вони мають р╕зний вплив на link/function.
- В╕дсутн╕й attribute або недоступний sysfs - `unknown/not-collected`, не нуль.
- Значення - накопичен╕ counters у контекст╕ поточного драйвера/boot. Сам╕ по соб╕ вони не доводять поточну несправн╕сть ╕ не зам╕нюють функц╕ональний тест.

Оф╕ц╕йний [PCIe AER guide](https://www.kernel.org/doc/html/latest/PCI/pcieaer-howto.html) поясню╓, що correctable errors можуть бути автоматично виправлен╕ апаратурою, тод╕ як uncorrectable fatal errors можуть зробити link ненад╕йним ╕ запускати recovery. Для installer-а це ма╓ бути обережний diagnostic signal, а не негайна загальна заборона ╕нсталяц╕╖.

### devlink health

- `devlink health show` - лише запит статусу/конф╕гурац╕╖ reporter-╕в, якщо команда та driver support доступн╕.
- Не запускати `recover`, `test`, `set` або `dump clear` у preflight.
- Не запускати `diagnose` чи `dump show` автоматично: драйвер callback може виконувати додатковий зб╕р даних, а dump може створюватися за в╕дсутност╕ збереженого.
- В╕дсутн╕сть reporter-а означа╓ `not-collected/unsupported-by-provider`, а не "пристр╕й здоровий".

### Display stack

#### Безпека DisplayID parser-а

EDID/DisplayID надходить в╕д зовн╕шнього пристрою або з локального файла й ма╓ трактуватися як недов╕рений вх╕д. Для `libdisplay-info` оприлюднено два дефекти читання за межами buffer у DisplayID parser-ах:

- [CVE-2026-112271](https://access.redhat.com/security/cve/cve-2026-112271) - DisplayID v1 parser може читати за межами секц╕╖, коли оголошена довжина data block перевищу╓ ╖╖ меж╕.
- [CVE-2026-112272](https://access.redhat.com/security/cve/cve-2026-112272) - аналог╕чна помилка у parser DisplayID v2; Red Hat зазнача╓, що його RHEL-рел╕зи не уражен╕, оск╕льки shipped packages не м╕стять уразливо╖ parser logic.

Публ╕чн╕ записи для upstream `libdisplay-info` вказують на вразливий код у верс╕ях **through 0.4.0** ([112271](https://explore.alas.aws.amazon.com/CVE-2026-112271.html), [112272](https://explore.alas.aws.amazon.com/CVE-2026-112272.html)). Це не означа╓, що кожен downstream package з рядком верс╕╖ `0.4.0` обов'язково уражений: vendor може вилучити DisplayID parser logic або backport-ити виправлення. Визначати affectedness треба за точним source/package revision та фактичним вм╕стом parser-а, а не лише за version string.

Стан конкретних vendor advisory перев╕рено **2026-11-25**:
- AWS ALAS для [CVE-2026-112271](https://explore.alas.aws.amazon.com/CVE-2026-112271.html) познача╓ `libdisplay-info` у Amazon Linux 2023 та Amazon Linux 2027 Preview як **Pending Fix**.
- AWS ALAS для [CVE-2026-112272](https://explore.alas.aws.amazon.com/CVE-2026-112272.html) познача╓ т╕ сам╕ downstream packages як **Not Affected**.
- Для CVE-2026-112272 Red Hat окремо вказу╓, що RHEL releases не уражен╕, оск╕льки shipped packages не м╕стять vulnerable DisplayID parser logic: [Red Hat advisory](https://access.redhat.com/security/cve/cve-2026-112272).

Ц╕ vendor statuses не суперечать upstream affected range: вони описують конкретн╕ downstream package contents/patches. WSM ма╓ оц╕нювати саме джерельну рев╕з╕ю та наявн╕сть vulnerable parser logic, а не переносити статус одного дистрибутива на ╕нший.

**Правило для WSM:** не додавати `libdisplay-info 0.4.0` як обов'язковий parser до privileged/live preflight. Це доповню╓ться ч╕ткою пол╕тикою **default-off**: доки для точно╖ upstream source commit або downstream package revision не п╕дтверджено виправлення/backport ╕ в╕дсутн╕сть уразливо╖ parser logic, affected DisplayID parser не включати до стандартного live image та не запускати автоматично на отриманому EDID/DisplayID п╕д час installer preflight - ан╕ з п╕двищеними, ан╕ без п╕двищених прив╕ле╖в. У цьому стан╕ provider познача╓ться `not-used/not-collected`, а parser-specific fields - `unknown/not-collected`. Kernel DRM/KMS connector properties та active state збираються незалежно в╕д parser-а й лишаються окремими доказами. Самого version string недостатньо: треба перев╕рити точний source/package revision ╕ фактичний parser code. Лише п╕сля тако╖ перев╕рки optional parsing можна окремо розглядати в reviewed path ╕з м╕н╕мальними прив╕леями. Спец╕ально сформований EDID сл╕д вважати untrusted input.


- Користуватися kernel DRM/KMS connector properties та active state як окремими джерелами.
- `drm_info -j` та libdisplay-info - додатков╕ provider-и, output яких треба прив'язувати до exact tool version.
- Не з'╓днувати GPU ╕ connector за ╕менем/порядком. Потр╕бен явний report-local relationship з provenance в╕д #18.
- Не вважати EDID/DisplayID advertised timings функц╕онально перев╕реними режимами.

## Optional GPU telemetry providers та стандартн╕ сенсорн╕ дан╕

Ц╕ provider-и розширюють локальну д╕агностику, але не зам╕нюють базовий kernel/sysfs inventory. ╥хня в╕дсутн╕сть, помилка ╕н╕ц╕ал╕зац╕╖ або обмежений доступ означають `not-collected/unknown`, а не в╕дсутн╕сть чи несум╕сн╕сть GPU. Жоден telemetry provider не може самост╕йно видати compatibility verdict.

### NVIDIA NVML

[NVML](https://docs.nvidia.com/deploy/nvml-api/latest/index.html) - C API, на якому побудований `nvidia-smi`. В╕н ма╓ запити про стан GPU (╕дентиф╕кац╕я, пам'ять, utilization, температура, clocks, PCI information та topology), але в тому самому API присутн╕ device-control commands.

Ключов╕ обмеження для WSM:

- NVIDIA вказу╓ на обмежену п╕дтримку деяких non-data-center продукт╕в, зокрема GeForce/RTX. Усп╕шний PCI/sysfs discovery залиша╓ться основним фактом, а в╕дсутн╕сть NVML, його б╕бл╕отеки чи п╕дтримки конкретно╖ GeForce не повинна бути негативним verdict.
- Порядок NVML device enumeration/index не гаранту╓ться м╕ж перезавантаженнями. Для зв'язку з report-local device використовувати PCI BDF, зв╕рений з kernel/sysfs; н╕коли не використовувати NVML index як ст╕йкий ID.
- Оф╕ц╕йний API reference зазнача╓, що `nvmlDeviceGetHandleByIndex_v2` ╕ `nvmlDeviceGetHandleByPciBusId_v2` можуть ╕н╕ц╕ал╕зувати ц╕льовий GPU. Тому NVML не ╓ буквально пасивним filesystem reader. До першо╖ ╕нтеграц╕╖ потр╕бно перев╕рити, чи допустима така ╕н╕ц╕ал╕зац╕я у live preflight; без такого погодження provider лиша╓ться в окремому opt-in diagnostics/support mode.
- `NVML_ERROR_NO_PERMISSION`, `NOT_SUPPORTED`, `GPU_IS_LOST`, `NOT_FOUND`, missing library та driver/API version mismatch потр╕бно збер╕гати як р╕зн╕ результати provider-а, а не зводити до "пристрою нема╓".
- Не викликати API ╕з груп control/configuration: set power limit, clock offsets, reset, persistence, firmware/host operations чи ╕нш╕ mutating operations. Allowlist query methods ма╓ бути явним та version-pinned.
- Не експортувати NVML UUID, board serial, GPU hostname чи process identity. Кореляц╕я викону╓ться локально за BDF; у зовн╕шн╕й sanitized report запису╓ться лише allowlisted capability/telemetry fact з timestamp, tool/driver version ╕ provenance.

Рекомендована роль: **optional NVIDIA diagnostics provider п╕сля перев╕рки side-effect boundary**. Не вимагати proprietary driver/NVML у free baseline; не п╕дм╕няти ним PCI ID, driver-binding або DRM/KMS evidence.

Джерела:
- [NVML API Reference Guide](https://docs.nvidia.com/deploy/nvml-api/latest/index.html) - призначення API та под╕л query/control methods.
- [NVML Device Queries](https://docs.nvidia.com/deploy/nvml-api/latest/api/group__nvmlDeviceQueries.html) - нестаб╕льн╕сть enumeration order, PCI BDF lookup, ╕н╕ц╕ал╕зац╕я GPU та помилки доступу.
- [NVIDIA NVML overview](https://developer.nvidia.com/management-library-nvml) - NVML як б╕бл╕отечний ╕нтерфейс п╕д `nvidia-smi`.

### Intel XPU-SMI / XPU Manager 2.0

Верс╕йна [документац╕я Intel XPU Manager 2.0](https://intel.github.io/xpumanager/2.0/) опису╓ daemon-less CLI `xpu-smi`, побудований на Level Zero. Вона документу╓ discovery, per-field `--query-gpu`, PCI BDF selection та GPU<->CPU/GPU topology output.

- У overview саме верс╕╖ 2.0 Intel визнача╓ `xpu-smi` як локальний management CLI для **Intel Arc Pro Series GPUs**. Окрем╕ release/package pages згадують Data Center GPU та конкретн╕ Ubuntu releases. Це не да╓ п╕дстав автоматично заявляти п╕дтримку вс╕х Intel iGPU/consumer Arc; перев╕ряти точний GPU, kernel driver, Level Zero runtime та package release.
- `xpu-smi discovery --device <BDF> -j` ╕ topology queries можуть давати structured output. Discovery properties включають SOC UUID, serial number, firmware names/versions, PCI BDF та ╕нш╕ поля. Сирий JSON не можна вважати privacy-safe; потр╕бен allowlist export, що в╕дс╕ка╓ serial/UUID/part number та ╕нш╕ ╕дентиф╕катори.
- `--query-gpu` ╓ single-shot або looping telemetry query; для preflight не використовувати безмежний `--loop`. Якщо його буде прийнято, задавати короткий timeout ╕ обмежену к╕льк╕сть пол╕в/╕терац╕й.
- `xpu-smi` також ма╓ mutating commands: configuration/reset ╕ firmware update. Документац╕я окремо зазнача╓, що timeout suspends п╕д час firmware write та reset. Ц╕ команди, як ╕ `dump` ╕з широким collection, заборонен╕ в automatic preflight.
- Topology matrix познача╓ PCIe/NUMA locality (PIX/PXB/PHB/NODE/SYS), але ц╕ vendor-level labels не повинн╕ зам╕нювати typed report-local edges ╕з #18 чи подаватися як ф╕зичний маршрут без provenance.
- Спочатку оц╕нити т╕льки daemon-less CLI/API ╕ його Level Zero/driver dependencies. XPUM daemon, REST API, Prometheus exporter чи Docker stack не потр╕бн╕ у live installer.

Рекомендована роль: **optional provider для п╕дтверджених Arc Pro/Data Center configurations**. Не вмикати для вс╕х Intel GPU, не встановлювати мережево п╕д час preflight ╕ не додавати до free baseline, доки package closure, license та runtime footprint не перев╕рено за #39.

Джерела:
- [XPU-SMI 2.0 overview](https://intel.github.io/xpumanager/2.0/xpu-smi/overview.html) - заявлений GPU scope, query options, timeout та mutating reset/firmware operations.
- [XPU-SMI 2.0 discovery](https://intel.github.io/xpumanager/2.0/xpu-smi/discovery.html) - JSON discovery fields, PCI BDF ╕ sensitive properties.
- [XPU-SMI 2.0 topology](https://intel.github.io/xpumanager/2.0/xpu-smi/topology.html) - GPU/CPU interconnect matrix ╕ P2P capability statuses.
- [Intel XPU Manager upstream](https://github.com/intel/xpumanager) - releases, supported OS/device matrix та runtime dependencies.

### Linux hwmon sysfs та libsensors

Linux [hwmon sysfs ABI](https://docs.kernel.org/hwmon/sysfs-interface.html) да╓ стандартизован╕ sensor attributes у `/sys/class/hwmon/hwmon*`, часто з посиланням на ф╕зичний device у sysfs. Це найкращий початковий шлях для локального читання temperature/fan/voltage/power readings, якщо в╕дпов╕дний kernel driver ╖х експону╓.

- Стандарт ч╕тко в╕др╕зня╓ RO, WO ╕ RW; атрибути, окр╕м `name`, optional. Preflight чита╓ т╕льки явно allowlisted RO fields (наприклад `temp*_input`, `fan*_input`, `in*_input`, `power*_input` та в╕дпов╕дн╕ RO labels/alarms там, де наявн╕).
- Не писати `*_enable`, `*_reset_history`, `*_samples`, `update_interval`, thresholds, limits або ╕нш╕ RW/WO attributes. Нав╕ть якщо доступн╕ поля в конкретному драйвер╕ фактично read-only, загальний collector не повинен пробувати write як метод discovery.
- Номер каналу сам по соб╕ не означа╓ CPU temperature, GPU temperature, VRM або fan конкретного пристрою. Записувати raw channel name, label (якщо наданий), driver/parent provenance ╕ units; без label залишати ф╕зичне значення сенсора невизначеним.
- Kernel documentation застер╕га╓, що motherboard wiring р╕зниться ╕ raw userspace parser ма╓ сам виконувати labeling/conversion. Оц╕нити libsensors для стандартних conversions/configuration; якщо config не да╓ над╕йного mapping, краще показати `temp2_input` як нев╕домий канал, н╕ж п╕дписувати його "CPU".
- Sensor readings ╓ моментальними observations ╕з timestamp, а не стаб╕льною hardware identity, функц╕ональним тестом чи повною оц╕нкою теплового запасу. Не запускати stress/thermal workload, не зм╕нювати fan curve ╕ не будувати compatibility verdict на одному reading.

Рекомендована роль: **optional read-only sensor observation provider** з низьким пр╕оритетом; корисний для support/thermal diagnostics, але не для первинного bootability gate.

Джерела:
- [Linux hwmon sysfs interface](https://docs.kernel.org/hwmon/sysfs-interface.html) - device links, labels, units, RO/WO/RW permissions та optional attributes.
- [Linux hwmon kernel API](https://docs.kernel.org/hwmon/hwmon-kernel-api.html) - спос╕б, у який kernel drivers експонують стандартн╕ та driver-specific attributes.

### П╕дсумок прийняття

| Provider | Початкове р╕шення | Що може довести | Чого не доводить |
| --- | --- | --- | --- |
| NVIDIA NVML | Optional; consent-/policy-gated п╕сля перев╕рки GPU initialization side effect | Vendor GPU queries, telemetry та деяк╕ topology facts | Загальну п╕дтримку GeForce, Linux driver binding без окремого доказу, DRM/display functionality або безпечн╕сть ус╕х NVML methods |
| Intel XPU-SMI | Optional т╕льки для документованого device/runtime matrix | Intel GPU discovery, driver/firmware metadata та vendor topology facts | П╕дтримку вс╕х Intel graphics devices, в╕дсутн╕сть device side effects або загальну функц╕ональн╕сть |
| hwmon/libsensors | Optional read-only sensor lane | Наявн╕ sensor readings, labels, alarms ╕ driver provenance | Ун╕версальну назву каналу, довгострокову thermal health чи installation compatibility |

Жоден ╕з provider-╕в не повинен бути необх╕дним для усп╕шного inventory. В╕дсутн╕сть provider-а, не п╕дтримуваний GPU family, denied access, missing runtime чи unsupported field в╕дображаються як `not-collected/unknown` ╕з причиною; вони не знижують compatibility verdict автоматично й не блокують installer.

## Guix System VM: актуальн╕ upstream зм╕ни

У Guix upstream 2026-11-14 були злит╕ дв╕ зм╕ни, як╕ сл╕д врахувати п╕д час bring-up WSM:

- Commit `42d2543dd2985a904ab5f16a1c8b2abb354aa923` зм╕ню╓ `guix system vm`, щоб launcher ╕ disk image використовували ту саму OS derivation п╕сля трансформац╕й image (зокрема UUID assignment). Це усува╓ ситуац╕ю, коли VM могла посилатися на в╕дм╕нну derivation в╕д т╕╓╖, що заре╓стрована всередин╕ образу.
- Commit `528ba9a3069a8767506f1fe6b7badeeb57a02542` дода╓ writable store у VM за замовчуванням; ран╕ше VM ╕з shared read-only store не дозволяла запускати `guix-daemon` ╕ виконувати Guix build усередин╕ guest.

Ц╕ зм╕ни не ╓ доказом, що ╖х м╕стить поточний WSM Guix environment. Перев╕ряти ╖х на фактичному `guix describe`/автентиф╕кованому channel snapshot п╕сля #39. Для базового boot smoke достатньо перев╕рити досягнення guest console; окремим наступним тестом можна перев╕рити writable store ╕ запуск `guix-daemon` усередин╕ VM.

Джерела: [Guix VM: single operating-system derivation](https://www.mail-archive.com/guix-commits%40gnu.org/msg405644.html), [Guix VM: writable store by default](https://www.mail-archive.com/guix-commits%40gnu.org/msg405638.html).

## QEMU як окремий ╕нструмент ручних VM-перев╕рок

QEMU не ╓ hardware-discovery provider ╕ не ма╓ бути обов'язковою залежн╕стю live preflight. Це контрольоване середовище для integration tests:

- Оф╕ц╕йна стор╕нка QEMU на 25.11.2026 показу╓ **11.1.3** (28.10.2026) як останн╕й stable release та **11.2.0-rc1** (18.11.2026) як нов╕ший release candidate. Для основно╖ CI-матриц╕ залишати stable-верс╕ю, яку нада╓ runner/package source; RC перев╕ряти лише в окремому compatibility job п╕сля закр╕плення checksum/version.
- Наш synthetic ISO test перев╕ря╓ саме harness, serial marker ╕ в╕дсутн╕сть host passthrough. В╕н не зам╕ню╓ Guix System build/boot або виконання `wsm-install` усередин╕ Guix guest.
- Перед пор╕внянням результат╕в потр╕бно ф╕ксувати точну верс╕ю QEMU, machine type, firmware/BIOS, kernel/initramfs, CPU model та acceleration mode (TCG/KVM). Не зм╕шувати TCG з KVM результати як однакову платформу.
- Для disposable install tests використовувати т╕льки тимчасовий qcow2, no-network за замовчуванням, без host block-device/USB/GPU passthrough ╕ без EFI variable store.

Upstream: [QEMU downloads and releases](https://www.qemu.org/download/), [QEMU 11.0 release notes](https://www.qemu.org/2026/04/22/qemu-11-0-0/). Статус 11.2.0-rc1 не означа╓, що його вже сл╕д ставити у звичайний CI runner.

## Packaging та в╕дтворюван╕сть

Цей список не п╕дтверджу╓, що будь-який пакунок уже присутн╕й у WSM live image або у Guix/Nix closure.

П╕сля появи перев╕реного `channels.lock.scm` у #39 треба для кожного кандидата записати:
1. точну pinned revision Nixpkgs або Guix;
2. package attribute/name ╕ version;
3. license metadata;
4. результат evaluation;
5. substitute availability окремо в╕д локального build;
6. dependency/closure size, якщо доступний;
7. чи тестувався tool runtime в live image/VM.

Не додавати Nonguix, nonfree firmware, substitute keys або нов╕ binary caches як поб╕чний ефект цього аудиту. П╕дтримувати free-only baseline ╕ optional compatibility profile окремо.

## Джерела

- [hwloc v2.16.0 stable release](https://www.open-mpi.org/software/hwloc/v2.16/) - стаб╕льний рел╕з в╕д 2026-11-19 за оф╕ц╕йною таблицею завантажень Open MPI; SHA-256 для tar.bz2: ad05eb466b915a4f0e0228173d7e09974ac38760c38d5b6f060254c050fca12d.
- [hwloc I/O device documentation](https://hwloc.gitlabpages.inria.fr/doc-snapshots/v2.x-html/a00369.html) - ф╕льтри I/O discovery та залежн╕сть в╕д п╕дтримки ОС/libpciaccess.
- [libdisplay-info 0.4.0 release announcement](https://mail-archive.com/wayland-devel%40lists.freedesktop.org/msg44365.html) - DisplayID v1/v2 coverage та API compatibility notes.
- [drm_info 2.10.0 package record](https://openmamba.org/en/rpms/base/drm_info/) - version, MIT license та build requirements; upstream source вище.
- [systemd hwdb 262 manual](https://www.freedesktop.org/software/systemd/man/262/hwdb.html) - modalias-like mapping ╕ query semantics.
- [Linux PCIe AER sysfs ABI](https://github.com/torvalds/linux/blob/master/Documentation/ABI/testing/sysfs-bus-pci-devices-aer) та [AER implementation](https://github.com/torvalds/linux/blob/master/drivers/pci/pcie/aer.c).
- [Linux devlink health](https://docs.kernel.org/6.19/networking/devlink/devlink-health.html), [netlink specification](https://docs.kernel.org/netlink/specs/devlink.html), [devlink-health(8)](https://manpages.debian.org/unstable/iproute2/devlink-health.8.en.html).
- [Linux VKMS](https://docs.kernel.org/gpu/vkms.html) - software-only KMS testing in isolated VM/CI.
- [fwupd HSI](https://fwupd.github.io/hsi.html) - platform security posture, a separate evidence category.

## Додатков╕ спостереження щодо Guix packaging

Ц╕ факти не доводять, що в╕дпов╕дн╕ пакунки входять до WSM closure: точний висновок можливий лише п╕сля появи перев╕реного channels.lock.scm у #39.

- У Guix upstream було знайдено оновлення пакунка hwloc до **2.15.0** у г╕лц╕ world-rebuild (commit в╕д 23.09.2026). В окремому наступному commit т╕╓╖ ж г╕лки прибрано libdrm, rocm-smi-lib, --enable-rsmi та --with-rocm через проблеми л╕нкування з р╕зними GCC. Це важливе обмеження: нав╕ть наявн╕сть hwloc у Guix не гаранту╓ AMD ROCm-SMI GPU-locality provider. Це branch-scoped upstream evidence, а не твердження про будь-який нев╕домий pinned WSM channel. Джерела: [Guix hwloc 2.15.0 update](https://www.mail-archive.com/guix-commits%40gnu.org/msg394298.html), [Guix removal of ROCm-SMI/libdrm inputs](https://www.mail-archive.com/guix-commits%40gnu.org/msg394603.html).
- У GNU Guix з'явився native fwupd-service-type для системного серв╕су fwupd. Його варто розглядати як окрему optional firmware-management/security capability, а не як зам╕ну read-only runtime firmware evidence з #16. Джерело: [Guix fwupd-service-type commit](https://www.mail-archive.com/guix-commits%40gnu.org/msg356181.html).
- libdisplay-info вже ф╕гуру╓ як dependency у Guix-описах граф╕чного стеку (наприклад, Weston/Mutter), але це не доводить окремий user-facing CLI provider у м╕н╕мальному WSM образ╕. drm_info ╕ дал╕ треба перев╕ряти як окремий package attribute у точн╕й locked revision.
- hw-probe знайдено як пакет стороннього каналу Guixrus, не як п╕дтверджену частину оф╕ц╕йного default channel. Його звичний -upload workflow несум╕сний ╕з локальною privacy-first межею WSM без явно╖ згоди користувача. Джерело: [Guixrus hw-probe package listing](https://toys.whereis.social/?channel=guixrus&page=12&search=).

## Висновок

Першими для реального WSM експерименту варто оц╕нити `libdisplay-info 0.4.0`, `drm_info 2.10.0`, `hwloc 2.16.0` (стаб╕льний upstream-рел╕з в╕д 2026-11-19; доц╕льно почати з ╕зольованого provider-прототипу) та read-only PCIe AER counters. Наявн╕сть hwloc 2.16.0 у точному Guix/Nix closure WSM ще не доведена; ╖╖ треба перев╕рити п╕сля автентиф╕кованого `channels.lock.scm` у #39. `devlink health show` - optional support for selected NIC/accelerator drivers. VKMS/IGT - т╕льки CI/VM. fwupd HSI - окремий security pane.

Н╕ один ╕з цих ╕нструмент╕в не повинен самост╕йно виставляти загальний verdict сум╕сност╕. WSM ма╓ збер╕гати первинний факт, джерело, час, обмеження та нев╕дом╕ стани окремо в╕д policy decision.
