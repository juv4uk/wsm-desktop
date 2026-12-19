# H170: матриця драйвер╕в, firmware та microcode

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Дата аудиту: 2026-11-28.
- Ц╕ль: Gigabyte GA-H170-Gaming 3, Intel Core i5-6400, Intel HD Graphics 530, NVIDIA GTX 1050 Ti (GP107), Killer Ethernet, HDA audio, SATA, NVMe, USB.
- Джерело апаратно╖ ╕дентичност╕: [OWNER-HARDWARE-REFERENCE.md](OWNER-HARDWARE-REFERENCE.md) та [wsm-os OWNER-HARDWARE-PROFILE](https://github.com/juv4uk/wsm-os/blob/main/docs/OWNER-HARDWARE-PROFILE.md).
- Статус: статичний source/license audit; не ╓ ф╕зичною Linux functional certification.

## 1. Ключовий висновок

Базов╕ в╕дкрит╕ host drivers уже присутн╕ в типов╕й конф╕гурац╕╖
Linux-libre 7.3.5 ╕з pinned Guix channel. Mesa 26.2.6 у цьому канал╕
вже збира╓ться з NVK для x86_64. Отже, власн╕ kernel patches або Mesa
fork лише для вв╕мкнення i915/Nouveau/NVK/alx/HDA/AHCI/NVMe не потр╕бн╕.

Головна перешкода повно╖ свободи - не package recipe, а firmware:
- GP107 GR 3D/compute потребу╓ NVIDIA-signed FECS/GPCCS firmware через ACR;
- Skylake i915 DMC потр╕бен для повного display runtime power management;
- Intel CPU OS microcode update ╓ окремим нев╕льним пакетом, хоча BIOS уже нада╓ стар╕шу рев╕з╕ю.

Наявн╕сть драйвера в kernel config не доводить package closure, runtime binding, firmware load або функц╕ональн╕сть. Ус╕ ц╕ стани ведуться окремо.

## 2. Матриця пристро╖в

| Пристр╕й | В╕дкритий host driver / шлях | Host firmware | В╕домий вплив / обмеження | Доказ ╕ статус |
| --- | --- | --- | --- | --- |
| Intel Core i5-6400 (Skylake) | x86 CPU + kernel microcode loader | OS update optional, nonfree; BIOS уже м╕стить 0xC2 | Без раннього Intel package Linux використову╓ BIOS 0xC2; Windows owner evidence показу╓ 0xD6 | CPUID 0x506E3, BIOS/UEFI 0xC2, Windows 0xD6 у [wsm-os FIT analysis](https://github.com/juv4uk/wsm-os/blob/main/hardware/bios-f22e/FIT-AND-STRUCTURE-ANALYSIS.md). Runtime Linux revision не перев╕рена |
| Intel HD Graphics 530 | i915, Mesa | DMC optional/nonfree; GuC/HuC окрем╕ optional capabilities | Без DMC i915 вимика╓ runtime power management; це не означа╓ в╕дсутн╕сть базово╖ граф╕ки | [i915 DMC source](https://kernel.googlesource.com/pub/scm/linux/kernel/git/soc/soc/+/e805c06a80fb657f568ea36600a8e1e6746c2987/drivers/gpu/drm/i915/display/intel_dmc.c); exact physical binding не перев╕рений |
| NVIDIA GTX 1050 Ti / GP107 | nouveau + Mesa NVK | GR FECS/GPCCS required/nonfree | Без потр╕бно╖ firmware fallback поверта╓ -ENODEV для GR. На окремому GP107 witness host заф╕ксовано Nouveau binding ╕ один vector-add compute run п╕д Kali 7.2.15/Mesa 26.1.6; однак [docs/18](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/18-procedural-deviation-and-benchmark-reliability.md) п╕дтверджу╓, що погоджений source/BTF preflight не був повн╕стю завершений до dispatch (**procedural deviation**). Збер╕гати це лише як ╕сторичний device-level runtime witness, не як clean acceptance, поточний benchmark baseline чи H170 доказ. Motherboard/CPU/BIOS witness host не доводять H170 тотожн╕сть; package/blob GR firmware не ╕дентиф╕ковано. [GP107 docs/39](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/39-gp107-nouveau-firmware-dependency-map.md) - source-only map GR FECS/GPCCS, ACR, SEC2 ╕ NVDEC шлях╕в, не boot request/load чи Guix closure evidence. Basic KMS/display та power/reclocking оц╕нюються окремо | [Pinned GP107 firmware map](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/39-gp107-nouveau-firmware-dependency-map.md), [historical NVK compute witness](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/14-nvk-vector-add-compute-result.md), [procedural deviation](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/18-procedural-deviation-and-benchmark-reliability.md), [Nouveau feature matrix](https://nouveau.freedesktop.org/FeatureMatrix.html). Historical external runtime witness only; not current acceptance/benchmark baseline; H170 runtime_binding remains unknown and WSM Free profile remains not-run |
| Killer Ethernet (Windows label E2200) | alx candidate | Не потр╕бна зовн╕шня host firmware | alx source не м╕стить request_firmware/MODULE_FIRMWARE у перев╕рених файлах. Точний PCI ID нев╕домий | Owner profile: Windows label E2200. GIGABYTE Rev. 1.0 вказу╓ E2201, Rev. 1.1 - E2400; [Rev. 1.0 spec](https://www.gigabyte.com/Motherboard/GA-H170-Gaming-3-rev-10/sp), [Rev. 1.1 spec](https://www.gigabyte.com/Motherboard/GA-H170-Gaming-3-rev-11/sp). Не виводити PCI ID з назви |
| HDA audio | snd_hda_intel + Realtek codec candidate | Не потр╕бна для стандартного codec path | Optional user-supplied HDA patch loader - окрема override; не vendor firmware. Board spec lists ALC1150, exact codec ID не спостер╕гався | [HDA notes](https://cdn.kernel.org/doc/html/latest/sound/hd-audio/notes.html), [GIGABYTE Rev. 1.0](https://www.gigabyte.com/Motherboard/GA-H170-Gaming-3-rev-10/sp) |
| SATA/AHCI + Samsung drives | ahci | Не потр╕бна зовн╕шня host firmware для generic AHCI | Внутр╕шня firmware диска - окремий компонент пристрою, не host package Guix | [Linux AHCI source](https://github.com/torvalds/linux/blob/master/drivers/ata/ahci.c); disk firmware не перев╕рялася й не оновлювалася |
| Kingston NV2 / NVMe | nvme host driver | Не потр╕бна зовн╕шня host firmware для generic NVMe | Внутр╕шня firmware SSD окрема; не плутати з host driver dependency | [Linux NVMe host source](https://github.com/torvalds/linux/tree/master/drivers/nvme/host); SSD firmware не перев╕рялася й не оновлювалася |
| USB / xHCI | xhci-pci + xhci-hcd | Intel PCI xHCI path не запиту╓ зовн╕шню firmware; окремий Renesas controller driver ма╓ firmware loader, але це не Intel H170 PCH | Типовий kernel config ма╓ xHCI built-in; конкретн╕ USB перифер╕йн╕ пристро╖ не ╕нвентаризован╕ | [xhci-pci source](https://github.com/torvalds/linux/blob/master/drivers/usb/host/xhci-pci.c), [Renesas-specific firmware loader](https://github.com/torvalds/linux/blob/master/drivers/usb/host/xhci-pci-renesas.c) та pinned Linux-libre config; physical USB enumeration не виконувалася |
| Intel MEI/HECI PCI function | mei_me | Не потр╕бна host firmware | HECI PCI ID 8086:a13a та базовий MKHI обм╕н ф╕зично перев╕рен╕ через `/dev/mei0` у Kali Linux; WSM Guix binding ще не перев╕рений | [wsm-os HECI trace](https://github.com/juv4uk/wsm-os/blob/main/docs/HECI-HARDWARE-TRACE.md), pinned Linux-libre config (`CONFIG_INTEL_MEI=m`, `CONFIG_INTEL_MEI_ME=m`) |
| Intel ME/CSME firmware | Pre-OS firmware in motherboard BIOS/SPI | ME 11.8.50.3425 - nonfree platform firmware | Не ╓ Linux driver firmware package; працю╓ до ОС ╕ лиша╓ться в BIOS/SPI domain | [CSME architecture](https://github.com/juv4uk/wsm-os/blob/main/hardware/CSME-ARCHITECTURE.md). Не дублювати ME region/raw dumps |

## 3. Guix/Linux-libre package facts

Pinned Guix channel commit
`4e5195be20d9b124df8a8bb69213412236e4668e` (2026-11-25):
- Mesa 26.2.6 для x86_64 ма╓ `-Dvulkan-drivers=amd,intel,intel_hasvk,nouveau,swrast,virtio` та Cargo inputs для NVK.
- Default `linux-libre` alias - 7.3.5.
- Default `7.3-x86_64.conf` ма╓ i915, nouveau, alx, HDA/Realtek, AHCI, NVMe, xHCI та CPU microcode loader.

Джерела: [Mesa package](https://codeberg.org/guix/guix/src/commit/4e5195be20d9b124df8a8bb69213412236e4668e/gnu/packages/gl.scm), [Linux packages](https://codeberg.org/guix/guix/src/commit/4e5195be20d9b124df8a8bb69213412236e4668e/gnu/packages/linux.scm), [kernel config](https://codeberg.org/guix/guix/src/commit/4e5195be20d9b124df8a8bb69213412236e4668e/gnu/packages/aux-files/linux-libre/7.3-x86_64.conf), [NVK requirements](https://docs.mesa3d.org/drivers/nvk.html).

Це package-source/config evidence, не доказ, що конкретний WSM ISO вже з╕брано або що модул╕ завантажилися на ф╕зичн╕й H170.

### 3.1. NVK у точному upstream Mesa 26.2.6: source-only аудит GP107

Тар╜ет для цього висновку - upstream tag `mesa-26.2.6`, commit
`8e87a503ebd91408c88596d1b9eeb5f4c0b2088d` (tag object
`66b63490b62bc685f7075cb9f99d26747ff8d80f`). Release archive ма╓ SHA-256
`b9436b3e1a8be76fbd4823dc884f90596ab7c6ac5e1867a305e66ffccfb31a92`.
Guix channel лиша╓ться pinned на `4e5195be20d9b124df8a8bb69213412236e4668e`;
цей аудит не зм╕ню╓ lock, Guix recipe чи package inputs.

За точним source snapshot:

- `nvk_get_vk_version()` поверта╓ Vulkan 1.2 до Maxwell, 1.3 для клас╕в
  в╕д Maxwell до Turing, ╕ 1.4 в╕д Turing. Pascal/GP107 тому ма╓ source policy
  Vulkan 1.3 (якщо нема╓ зовн╕шнього version override).
- `nvk_is_conformant()` в╕дхиля╓ non-discrete devices, але познача╓ discrete
  класи Kepler-Ada conformant. Для дискретно╖ GTX 1050 Ti / GP107 це означа╓,
  що Pascal не потрапля╓ в non-conformant escape hatch лише через св╕й клас.
- `nvk_create_drm_physical_device()` в╕дхиля╓ покол╕ння до Kepler ╕ створю╓
  NVK physical device т╕льки п╕сля усп╕шного `nvkmd_try_create_pdev_for_drm()`;
  окремий compiler object створю╓ться через `nak_compiler_create()`.
- Nouveau KMD path вимага╓ DRM render node, PCI vendor NVIDIA, усп╕шне
  розп╕знавання Nouveau на render fd та `has_vm_bind`. Саме джерело
  `drm_device_is_nouveau()` в╕дкрива╓ render node з `O_RDWR|O_CLOEXEC`;
  отже, цей кодовий шлях не сл╕д називати суто read-only physical probe.
  У вих╕дному код╕ коментар прямо ф╕ксу╓ Linux kernel 6.6+ як вимогу NVK.
- Дискретний NVK physical device ма╓ graphics/compute/transfer queue family;
  це оголошення можливостей у source, а не доказ усп╕шного GR channel init
  чи compute dispatch на ц╕й машин╕.

**Висновок:** `GP107_SOURCE_ELIGIBLE=YES` для NVK у Mesa 26.2.6 за device-class
policy та compile-time source path. Це не дор╕вню╓
`H170_RUNTIME_BINDING=PASS`, `GR_FIRMWARE_AVAILABLE=YES`,
`NVK_ENUMERATION=PASS` або `COMPUTE=PASS`.

#### Незакрит╕ залежност╕

- NVIDIA-signed FECS/GPCCS firmware для GP107 GR - окремий nonfree dependency.
  Source-level eligibility NVK не створю╓ firmware, не обходить ACR/signature
  chain ╕ не дозволя╓ включати ц╕ blobs у WSM Free closure.
- Цей аудит не доводить, що firmware package присутн╕й у pinned Guix closure,
  initrd, live image або встановлен╕й систем╕; для цього потр╕бен окремий
  package/closure/manifest audit без читання чи декомп╕ляц╕╖ blob.
- Не доведено, що конкретний H170 завантажить Nouveau, отрима╓ render node,
  `VM_BIND`, потр╕бну firmware або п╕дн╕ме GR.
- Зовн╕шн╕й GP107 vector-add witness на Kali/Mesa 26.1.6 залиша╓ться окремим
  device-level св╕дченням. В╕н не переноситься на Mesa 26.2.6, H170 чи strict
  WSM Free profile.
- Intel HD 530 DMC лиша╓ться окремою optional/nonfree capability для повного
  runtime power management; ╖╖ в╕дсутн╕сть не скасову╓ базовий i915 display path.

Джерела для точного snapshot:
[Mesa 26.2.6 release notes and archive hash](https://docs.mesa3d.org/relnotes/26.2.6.html),
[upstream Mesa 26.2.6 tag/commit](https://chromium.googlesource.com/chromiumos/third_party/mesa/+/refs/tags/upstream/mesa-26.2.6),
[NVK physical-device policy](https://chromium.googlesource.com/chromiumos/third_party/mesa/+/refs/tags/upstream/mesa-26.2.6/src/nouveau/vulkan/nvk_physical_device.c),
[Nouveau DRM/VM_BIND gates](https://chromium.googlesource.com/chromiumos/third_party/mesa/+/refs/tags/upstream/mesa-26.2.6/src/nouveau/vulkan/nvkmd/nouveau/nvkmd_nouveau_pdev.c).

### 3.2. GP107 Nouveau firmware dependency map

Зовн╕шн╕й GP107 source audit [docs/39](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/39-gp107-nouveau-firmware-dependency-map.md)
закр╕плю╓ Linux source `f4585067150b85e33f60876149a6e742928da75e` та
linux-firmware WHENCE snapshot. В╕н показу╓ GP107 GR FECS/GPCCS ╕ software
context paths, сп╕льн╕ GP102 ACR paths, дв╕ SEC2 version candidates та NVDEC
scrubber path. Це лише source/manifest evidence: не встановлено, як╕ з
кандидат╕в запитав або завантажив конкретний boot, ╕ не доведено ╖х наявн╕сть
у Guix package closure, initrd, live ISO чи installed rootfs. Pairing цього
Linux source ╕з фактичним `nouveau.ko` окремого witness host також не
п╕дтверджено.

`WHENCE` в╕дсила╓ до `LICENCE.nvidia`. ╥╖ п.2.1.2 дозволя╓ коп╕ювання та
розповсюдження firmware binaries лише для використання на операц╕йних системах,
як╕ розповсюджуються п╕д OSI-approved open-source license; binaries мають бути
незм╕неними, а коп╕я л╕ценз╕╖ - супроводжувати ╖х. WSM `LicenseRef-VOLNOSTI`
прямо не ╓ OSI-визнаною (`docs/LICENSING.md`); Guix metadata лише точно
в╕добража╓ авторську л╕ценз╕ю ╕ не перетворю╓ ╖╖ на OSI-approved license.
Тому статус Compatibility `opt-in` не можна вважати достатн╕м доказом
виконання п.2.1.2.

Консервативна WSM release policy: **не включати та не перерозповсюджувати
NVIDIA firmware через WSM Free або Compatibility channel/ISO**, не додавати
автоматичний downloader ╕ не публ╕кувати firmware assets, доки власник/юрист
письмово не п╕дтвердить правову п╕дставу для конкретно╖ модел╕ розповсюдження.
Це package/release gate, а не остаточний юридичний висновок про будь-яке
особисте використання firmware поза WSM distribution. Жодних firmware blobs
або пох╕дних payloads до репозитор╕ю не додавати.


## 4. В╕дом╕ нев╕льн╕ залежност╕ та л╕ценз╕йн╕ меж╕

- GP107 firmware group у linux-firmware поширю╓ться за `LICENCE.nvidia`; це не open firmware. NVIDIA license м╕стить заборони на firmware translation, reverse engineering/decompilation/disassembly binary software та обх╕д authentication mechanisms.
- Intel i915 firmware та CPU microcode поширюються за окремими Intel licenses; binary redistribution не означа╓ право модиф╕кувати або декомп╕лювати.
- Free profile може документувати в╕дому nonfree залежн╕сть, але не включати ╖╖. Compatibility profile - окремий opt-in ╕ не зм╕ню╓ Free closure.
- Перед прямим REA firmware/microcode binary потр╕бна окрема правова оц╕нка застосовного права. Не обходити ACR/signature chain, не збер╕гати vendor blobs ╕ не створювати пох╕дн╕ firmware без п╕дтверджених прав.

Джерела: [linux-firmware WHENCE](https://kernel.googlesource.com/pub/scm/linux/kernel/git/firmware/linux-firmware/+/refs/heads/main/WHENCE), [NVIDIA Linux license](https://www.nvidia.com/en-us/drivers/nvidia-license/), [LICENCE.nvidia](https://kernel.googlesource.com/pub/scm/linux/kernel/git/firmware/linux-firmware.git/+/133355e89e7f0ab5d61e51eaeda6166c1bb3deb3/LICENCE.nvidia), [Intel LICENSE.i915](https://kernel.googlesource.com/pub/scm/linux/kernel/git/firmware/linux-firmware/%2B/refs/tags/20250211/LICENSE.i915), [Intel microcode license](https://github.com/intel/Intel-Linux-Processor-Microcode-Data-Files/blob/main/license).

## 5. Меж╕ продуктивност╕

- NVK оф╕ц╕йно охоплю╓ Kepler ╕ нов╕ш╕ покол╕ння, включно з Pascal, та потребу╓ Linux 6.6+; pinned Guix stack в╕дпов╕да╓ ц╕й вимоз╕.
- **Зовн╕шн╕й device-level факт:** на окремому GP107 research host з GTX 1050 Ti пройшов один clean-room NVK vector-add workload (1024 елементи, fence, host readback, checksum match). Це доводить, що Nouveau/NVK може виконувати compute на GP107 у Kali Linux 7.2.15/Mesa 26.1.6; motherboard/CPU/BIOS цього test host не доведен╕ як H170 reference machine.
- Firmware provenance того запуску не записаний. GR firmware, необх╕дна для усп╕шного compute, була доступна в тестовому середовищ╕, але package/blob/version не заф╕ксовано; `pmu: firmware unavailable` у kernel log стосу╓ться окремого PMU шляху. Тому цей результат не доводить, що strict WSM Free closure може повторити тест.
- У `gp107-nvidia-re` (зр╕з `409bfc7`, 28.11.2026) ╓ proprietary-only baseline та optimization matrix; попередн╕й NVK-vs-NVIDIA A/B (docs/17) ╓ ╕сторичним ╕ переду╓ виправленням над╕йност╕ harness (docs/18). Сучасний NVK A/B на виправленому harness ще не виконано.
- Proprietary-only docs/21 м╕стить 108 HOST_VISIBLE/HOST_COHERENT host-side submit-to-completion points; це корисна exploratory matrix, але не VRAM bandwidth ╕ не GPU-only duration. docs/22 (DEVICE_LOCAL transfer/compute) нараз╕ позначено EXPLORATORY / NOT ACCEPTED через в╕дсутн╕ Vulkan memory dependencies м╕ж H2D -> compute -> D2H, неперев╕рений `memoryTypeBits` та в╕дсутн╕сть окремих GPU timestamp measurements. Не використовувати ╖╖ 90.46 GB/s чи 52.39 ms як вал╕дн╕ performance conclusions до виправлення та повторного запуску. VRAM residency, batching ╕ зменшення коп╕й залишаються г╕потезами для коректного NVK A/B, а не доведеними оптим╕зац╕ями.
- Для прийнятного A/B обов'язков╕: Vulkan memory barriers H2D->compute->D2H->host-read, перев╕рка `memoryTypeBits` кожного allocation, synchronization validation (якщо доступна), правильний readback/checksum, окрем╕ host submit-to-completion latency та GPU timestamp queries з `timestampValidBits`/`timestampPeriod`, а також temperature/power/clock capture.
- Не заявляти перевагу над NVIDIA, доки не буде коректного A/B на тому самому GP107, workload, memory type, clocks/thermal state та верс╕ях.

Канон╕чн╕ GPU досл╕дження: [gp107-nvidia-re](https://github.com/juv4uk/gp107-nvidia-re) (твердження вище зв╕рен╕ з╕ зр╕зом `409bfc7` в╕д 28.11.2026), [benchmark reliability issue](https://github.com/juv4uk/gp107-nvidia-re/issues/28).

## 6. Зовн╕шн╕й physical NVK witness та межа проф╕лю

[GP107 docs/13](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/13-nouveau-nvk-boot-witness-result.md) п╕дтверджу╓ на зовн╕шньому GP107 test host `Kernel driver in use: nouveau`, NVK `driverID=24`, Mesa 26.1.6 та Vulkan API 1.3.354; це не доказ, що host ╓ H170 reference machine. [docs/14](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/14-nvk-vector-add-compute-result.md) п╕дтверджу╓ один реальний GPU dispatch, fence, host readback ╕ checksum. Це **functional smoke**, не benchmark.

Тест виконано на окремому GP107 test host з Kali Linux 7.2.15, а не на доведен╕й H170 reference machine ╕ не на pinned Guix Mesa 26.2.6/Linux-libre 7.3.5. Точний пакет ╕ hash GR firmware у capture не заф╕ксовано; усп╕шний GR compute означа╓, що необх╕дна firmware була доступна, але не доводить ╖╖ походження або л╕ценз╕йний склад. У kernel log ╓ `pmu: firmware unavailable`; це окремий PMU firmware path ╕ в╕н не завадив цьому workload. Через це `h170-free.json` збер╕га╓ `runtime_binding=unknown` та `functional_validation=not-run` для H170/strict Free profile; candidate evidence лише посила╓ться на зовн╕шн╕й GP107 test host.

Попередн╕й NVK/NVIDIA A/B з docs/17 позначено ╕сторичним п╕сля виправлень над╕йност╕ в docs/18. Актуальний benchmark на виправленому harness ще не виконаний.

## 7. Що ще нев╕домо / потребу╓ owner-approved перев╕рки

- Точна рев╕з╕я GA-H170-Gaming 3 та точний PCI ID Killer Ethernet.
- Фактичний codec ID HDA; ALC1150 п╕дтверджений лише специф╕кац╕╓ю плати.
- Ф╕зичний Linux driver binding на сам╕й H170 для вс╕х пристро╖в, firmware load stages, suspend/resume, audio/network/storage I/O. Зовн╕шн╕й GP107 host не зам╕ню╓ H170 inventory.
- H170-specific NVK enumeration/channel/runlist correlation та GP107 runtime A/B. Зовн╕шн╕й GP107 compute witness уже ╕сну╓, але був виконаний до завершення повного preflight (це задокументовано в GP107 docs/18). За gp107-nvidia-re #18 повторн╕ Vulkan enumeration/channel init/submit/reboot потребують завершення preflight та окремого explicit owner approval.
- Повна Guix system build/ISO closure та physical boot на H170.

До виконання цих перев╕рок manifest збер╕га╓ `not-assessed`, `unknown` та `not-run`; не перетворю╓ package/config evidence на hardware certification.


## 8. Реал╕стичн╕сть незалежно╖ в╕дкрито╖ реал╕зац╕╖

| Компонент | Поточна оц╕нка | Що реально робити | Межа / що не об╕цяти |
| --- | --- | --- | --- |
| GP107 GR FECS/GPCCS | **Hard limit для поточного Free path** | Продовжувати в╕дкритий Nouveau/NVK driver work, досл╕джувати публ╕чн╕ протоколи та незалежн╕ hardware observations у межах прав | Без потр╕бно╖ NVIDIA-signed firmware upstream fallback поверта╓ `-ENODEV`; звичайний kernel patch не зам╕нить signed Falcon firmware. В╕дкриту сум╕сну firmware реал╕зац╕ю не знайдено |
| GP107 Pascal reclocking | **Hard limit у поточному Nouveau** | Оптим╕зувати queueing, memory residency, synchronization та userspace workloads у доступному power state | Nouveau Feature Matrix вказу╓ на в╕дсутн╕сть практичного reclocking шляху для GP10x через п╕дписан╕ firmware. Не об╕цяти частоти/продуктивн╕сть на р╕вн╕ NVIDIA proprietary |
| Intel HD 530 DMC | **Обмежена функц╕ональн╕сть** | Зберегти в╕дкритий i915/Mesa; оптим╕зувати базову граф╕ку та workload paths; окремо вим╕рювати idle/power | Без nonfree DMC firmware upstream вимика╓ runtime power management. В╕дкриту зам╕ну DMC не п╕дтверджено |
| Intel GuC/HuC | **Optional capability gap** | Перев╕рити workloads, як╕ реально потребують GuC/HuC; оптим╕зувати доступн╕ без них шляхи | Не називати media/scheduling capabilities доступними без в╕дпов╕дного firmware evidence |
| Intel CPU microcode | **Nonfree optional update** | Використовувати BIOS-provided 0xC2 у Free profile; ф╕ксувати revision у benchmark metadata | OS update до 0xD6 потребу╓ Intel nonfree package. В╕дкрито╖ зам╕ни microcode не знайдено; не декомп╕лювати blob |
| Intel ME/CSME | **Pre-OS domain, поза Guix host closure** | П╕дтримувати в╕дкритий host-side MEI/HECI driver та документувати доступн╕ ╕нтерфейси | ME 11.8.50.3425 лиша╓ться в BIOS/SPI. Це не Linux driver firmware; не об╕цяти зам╕ну CSME в межах desktop profile |
| Killer E2200 family / alx | **Software-optimization opportunity** | Оптим╕зувати open alx path лише за вим╕ряного bottleneck; перев╕рити точний PCI ID | Зовн╕шня host firmware не потр╕бна у перев╕реному alx source; точний silicon/PCI ID ще unknown |
| HDA / Realtek | **Software-optimization opportunity** | Налаштувати ALSA/UCM, codec verbs та power states п╕сля точного codec enumeration | Базовий HDA path не потребу╓ vendor firmware; ALC1150 поки board-spec evidence, не ф╕зично прочитаний codec ID |
| SATA/AHCI, NVMe, USB/xHCI | **Software-optimization opportunity** | Проф╕лювати I/O queues, scheduler, latency та power; окремо тестувати кожний пристр╕й | Host driver не потребу╓ зовн╕шнього firmware у перев╕рених шляхах; firmware всередин╕ SSD/контролера не ╓ Guix host package |

**Важливо:** "Hard limit" означа╓, що в цьому аудит╕ не знайдено п╕дтвердженого в╕дкритого й законного шляху до повно╖ функц╕╖. Це не твердження про математичну неможлив╕сть майбутнього р╕шення. Не обходити ACR/signature chain ╕ не робити firmware reverse engineering без окремо╖ правово╖ оц╕нки.

## 9. Завершення статичного аудиту та наступн╕ перев╕рки

Статичний firmware/license audit вважа╓ться завершеним, коли:
- кожен в╕домий H170 компонент ма╓ host-driver/firmware classification або явний unknown;
- в╕дом╕ nonfree firmware/microcode не прихован╕ як unknown ╕ не включен╕ до Free closure;
- кожен висновок ма╓ джерело та межу доказу;
- physical/runtime checks винесен╕ в окрем╕ задач╕.

Залишков╕ physical/runtime роботи ведуться окремо:
- #511 - benchmark baseline та актуальний NVK A/B;
- #512 - GP107 capability gaps та H170 decision;
- #514 - Guix profile build/closure та ф╕зична ╕нтеграц╕я.

До окремого owner approval не виконувати GPU enumeration, Vulkan channel init/submit, reboot, firmware update або destructive storage tests.


## 10. М╕н╕мальна acceptance matrix саме для H170

Це план майбутньо╖ перев╕рки, не твердження, що тести вже виконан╕.
Кожен результат ма╓ бути прив'язаний до exact H170 board revision,
BIOS F22e, CPU CPUID, PCI ID/BDF, kernel, Mesa, driver та firmware
package/hash. Зовн╕шн╕й GP107 test host не зам╕ню╓ H170.

| Р╕вень | П╕дсистема | М╕н╕мальний тест | Умови / меж╕ |
| --- | --- | --- | --- |
| 0 - build | Guix / Linux-libre | Чиста оц╕нка й зб╕рка system closure, kernel, Mesa, ICD та initrd; перев╕рка, що nonfree firmware не потрапила у Free closure | Без ф╕зичного boot; заф╕ксувати channel commit ╕ closure |
| 1 - read-only inventory | CPU / PCI / USB | CPUID + microcode revision; `lspci -nnk`; `lsusb -t`; module/config/firmware metadata | Без module reload, PCI config writes, reboot або firmware update |
| 1 - read-only inventory | MEI/HECI | Перев╕рити `/dev/mei*`, module binding та read-only version query | Базовий MKHI вже ф╕зично пройшов у Kali; повтор на WSM Guix окремо |
| 2 - functional | Ethernet | Link negotiation, packet loss, throughput ╕ reconnect | Не зм╕нювати permanent network config; ф╕ксувати точний PCI ID |
| 2 - functional | HDA | Playback + capture, codec enumeration, jack/mixer controls | П╕дтвердити фактичний codec ID, не лише board spec |
| 2 - functional | SATA/NVMe | SMART/read-only health + file-backed read/write/checksum test | Т╕льки тимчасов╕ файли на явно обраному том╕; жодних destructive/raw-device tests |
| 2 - functional | USB | Контролер/порт topology, input devices та file-backed transfer test | Не прошивати перифер╕ю; заф╕ксувати speed/port/controller |
| 2 - functional | Intel HD 530 | KMS/modeset, OpenGL render, video decode/encode capability checks | DMC absent означа╓ окремо позначений runtime-PM gap; не плутати з базовою граф╕кою |
| 2 - functional | GTX 1050 Ti / Nouveau | KMS/display, OpenGL, Vulkan device enumeration, NVK compute witness ╕ correctness/readback | Vulkan enumeration/channel init/submit - лише п╕сля GP107 #18 preflight та explicit owner approval; external GP107 witness не ╓ H170 proof |
| 3 - performance | CPU/GPU/memory | Repeatable workload matrix: sizes, workgroup sizes, batching, HOST_VISIBLE vs DEVICE_LOCAL, transfer/compute/readback phases | Однаков╕ firmware, clocks, thermals, driver versions, correctness checks; memory barriers + memoryTypeBits checks; synchronization validation; окрем╕ host latency та GPU timestamps; best-effort Nouveau hwmon temperature; median + spread, не один запуск |
| 3 - power/stability | GPU/CPU/system | Idle/load power, clock/temperature, long-run stability, suspend/resume | Окреме explicit approval; не виконувати автоматично п╕д час benchmark bring-up |

### Критер╕й прийняття

- **Build pass**: точний Guix closure з╕брався; не означа╓ hardware support.
- **Driver-bound pass**: конкретний модуль прив'язався до exact PCI ID/BDF на H170.
- **Firmware pass**: ус╕ потр╕бн╕ файли й верс╕╖ встановлено/завантажено; для Free closure - т╕льки дозволен╕ компоненти.
- **Functional pass**: workload пройшов correctness/readback та повторю╓ться.
- **Performance win**: пор╕вняння з baseline на т╕й сам╕й H170 ╕ в однакових умовах; не переносити результати з GP107 test host.
- **Profile pass**: ус╕ попередн╕ р╕вн╕ п╕дтверджен╕ саме для заявленого проф╕лю (Free або Compatibility), а manifest збер╕га╓ provenance.

Поки ц╕ критер╕╖ не виконан╕, H170 profile залиша╓ться draft, а нев╕дом╕ стани не п╕двищуються.

## H170 Free: GP107 Nouveau atomic-KMS kernel candidate

Pinned Guix revision `4e5195be20d9b124df8a8bb69213412236e4668e` selects Linux-libre 7.3.5. The upstream fix `ed7fb901fce31588bd12ab95adc36ebcb51bc8ea` adds atomic check/commit callbacks for Nouveau atomic modesetting. WSM package `linux-libre-h170` inherits the upstream Linux-libre source, deblob transformations, configuration, build phases, inputs, supported systems, ABI and license metadata, then appends this one upstream patch.

Evidence boundary: усп╕шна Guix package build не доводить H170 boot, ф╕зичну Nouveau binding, KMS, 3D/compute, suspend/resume або firmware evidence. No NVIDIA FECS/GPCCS firmware, proprietary driver, Nonguix input or binary firmware is included. GP107 GR 3D/compute remains unavailable in the strict Free closure without separately licensed signed firmware. Keep `runtime_binding=unknown`, `functional_validation=not-run`, and profile status `draft` until physical evidence exists.

## 11. Поза-GPU firmware-блоби: статичний ╕нвентар (GP107 в╕дкладено)

Зр╕з: `main@b7c6be06239dc4567cfb954e9c6882278458170a`. Цей розд╕л ф╕ксу╓ лише нев╕део залежност╕ вашо╖ H170-машини. GP107/GPU блоби св╕домо не розглядаються тут ╕ переносяться в окремий етап. Статус рядк╕в нижче - source/license evidence; в╕н не доводить наявн╕сть файлу в Guix closure, initrd/rootfs, runtime load або ф╕зичну функц╕ю на ц╕й плат╕.

| Компонент | Блоб / шлях | Статус для H170 Free | Що доведено з джерел | Що лиша╓ться `not-assessed` / `unknown` |
| --- | --- | --- | --- | --- |
| Intel Core i5-6400, CPUID `0x506E3` | `kernel/x86/microcode/GenuineIntel.bin` - optional OS early update | `optional`, `nonfree`, не входить у Free closure | BIOS F22e вже м╕стить м╕крокод `0xC2` (2017-11-16); Windows п╕зн╕ше пов╕домляв `0xD6` (2019-10-03). Linux може стартувати на BIOS-верс╕╖ `0xC2`; п╕нений kernel config ма╓ `CONFIG_MICROCODE=y` ╕ вимика╓ late-load. Л╕ценз╕я Intel допуска╓ б╕нарне поширення без модиф╕кац╕╖ й забороня╓ RE/disassembly | наявн╕сть package у точному Guix closure/initrd, фактичну Linux-верс╕ю п╕сля boot, застосовн╕сть оновлення до цього CPU |
| Intel HD Graphics 530 (Skylake i915) | Skylake DMC (та окремо GuC/HuC) | `optional`, `nonfree` (`LICENSE.i915`), не входить у Free closure | DMC потр╕бен для DMC-backed runtime power management; без нього upstream вимика╓ runtime PM, але базова граф╕ка ╓ окремим шляхом. GuC/HuC - окрем╕ workload-specific capabilities | package presence, module binding, `/dev/dri`, фактичний runtime-PM стан ╕ display/KMS на ц╕й H170 |
| Intel ME/CSME | Pre-OS firmware у BIOS/SPI, ME `11.8.50.3425` | не host-loadable, поза Guix host closure | Це не Linux driver firmware; працю╓ до ОС. Не дублювати ME region/raw dumps | жодних нових дамп╕в, RE чи оновлень ME у ц╕й робот╕ не виконувалося |
| Killer Ethernet (Windows label E2200) | нема╓ host firmware blob у перев╕реному alx шляху | `not-required`, точний PCI ID `unknown` | У перев╕реному open-source шляху alx нема╓ `request_firmware`/`MODULE_FIRMWARE`; початковий Windows-п╕дпис пристрою не да╓ PCI ID | точний PCI ID/revision ╕ Linux binding на ц╕й плат╕ |
| HDA / Realtek | стандартний codec-шлях не потребу╓ vendor blob; `snd-hda-patch-loader` - лише optional user-supplied patch | `not-required`, exact codec ID `unknown` | Kernel HD-audio docs описують базовий шлях без vendor firmware; patch loader ╓ окремою опц╕╓ю, не baseline dependency | фактичний codec ID (ALC1150 - лише board-spec), UCM, playback/capture |
| SATA/AHCI та Samsung/NVMe | generic `ahci` / `nvme` host drivers не запитують host firmware | `not-required`, device-internal firmware окремо | Внутр╕шня прошивка диск╕в ╓ device-managed ╕ не ╓ host-loadable Guix dependency | верс╕╖ firmware диск╕в, SMART/health ╕ будь-як╕ write tests |
| USB / xHCI | Intel PCH xHCI - зовн╕шня firmware не потр╕бна; Renesas loader не стосу╓ться ц╕╓╖ плати | `not-required` для Intel шляху | Pinned kernel config ╕ xHCI source не показують зовн╕шн╕й firmware запит для Intel контролера | перел╕к перифер╕йних пристро╖в, port topology ╕ функц╕йн╕ transfer tests |

### В╕дпов╕дн╕сть до рекомендац╕й #171

У #171 заф╕ксовано "Чергов╕сть реверсу" (коментар `2026-11-27T23:26:09Z`):

- **P0** - ╕дентиф╕кац╕я конкретних H170 компонент╕в ╕ нативний Linux binding;
- **P1** - GP107 Nouveau firmware dependency map (exact kernel-requested names, WHENCE `File/RawFile/Link`, symlink targets, license, initrd/rootfs);
- **P2** - FIFO channel/runlist/non-stall correlation;
- глибше декодування R580 UVM/RM - в╕дкласти.

Оск╕льки GPU в╕дкладено, P1 ╕ P2 тут не виконуються. Для нев╕део-пристро╖в coordinator-р╕шення в тому самому issue (`2026-11-28T02:35:52Z`) прямо каже: "No WSM-owned reverse engineering or generic driver pack indicated" - тобто потр╕бен read-only native H170 inventory, а не реверс б╕нарник╕в. Цей розд╕л ф╕ксу╓ лише source/license ╕нвентар; **P0 залиша╓ться NOT_RUN** ╕ потребу╓ окремого owner-approved запуску на реальн╕й машин╕, а не емуляц╕╖ в WSL/QEMU.

Сп╕льн╕ меж╕ цього ╕нвентарю:

- жодн╕ б╕нарн╕ blobs, firmware образи, ключ╕ або дампи до репозитор╕ю не додаються;
- статуси `live_rootfs`, `initrd`, `installed_rootfs`, `runtime_load` ╕ `functional_validation` у `drivers/profiles/h170-free.json` лишаються `not-assessed`/`not-run`, доки не буде окремого native H170 `wsm-hwcheck` report;
- Nonfree Intel firmware/pkg не входить у Free closure; Compatibility/л╕ценз╕йн╕ р╕шення ведуться окремо за #171 ╕ чинним release gate;
- тут не виконувалися GPU enumeration, CUDA/NVML, RM/UVM/D3DKMT ioctl, MMIO, firmware update, reboot, tag або release; GP107 залиша╓ться в╕дкладеним.

Джерела вже наведен╕ вище в п.2-п.4 ╕ в [h170-free.json](../../drivers/profiles/h170-free.json); цей розд╕л лише збира╓ ╖х у поза-GPU ╕нвентар, а не дода╓ нову hardware чи runtime сертиф╕кац╕ю.
