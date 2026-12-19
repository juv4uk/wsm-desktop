# Gigabyte GA-H170-Gaming 3

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **досл╕дницька дов╕дка, не hardware evidence bundle; не перев╕рено `wsm-hwcheck`**
- Джерело: [`wsm-os/docs/OWNER-HARDWARE-PROFILE.md`](https://github.com/juv4uk/wsm-os/blob/main/docs/OWNER-HARDWARE-PROFILE.md) (зн╕мок в╕д 2026-08-29, жива повторна перев╕рка 2026-09-02)
- Рев╕з╕я материнсько╖ плати: **unknown** - Windows CIM повертав `x.x`; F22e ╕сну╓ для к╕лькох рев╕з╕й, але це не визнача╓ рев╕з╕ю конкретно╖ плати
- `evidence.json`: **нема╓**, ╕ саме тому цей проф╕ль не бере участ╕ в ╕нсталяц╕╖

## Чому це дов╕дка, а не evidence bundle

Дан╕ нижче - датован╕ спостереження Windows ╕ WSL, зроблен╕ в ╕ншому про╓кт╕.
Вони корисн╕ для планування тест╕в, але це **не** доказ у сенс╕
[HARDWARE-PROFILE-EVIDENCE.md](../HARDWARE-PROFILE-EVIDENCE.md):
нема╓ `report_id` в╕д `wsm-hwcheck`, нема╓ перел╕ку перев╕рених функц╕й, нема╓
того, що саме не працю╓.

Вигадати ц╕ поля означало б зробити р╕вно те, проти чого ╕сну╓ формат. Тому
машина описана тут, а bundle з'явиться п╕сля першого прогону на н╕й.

## Що в╕домо

| Компонент | Значення | Джерело |
| --- | --- | --- |
| Плата | Gigabyte GA-H170-Gaming 3; рев╕з╕я нев╕дома (`x.x`) | Windows CIM |
| Firmware | AMI BIOS F22e, 2018-03-09, UEFI | Windows CIM |
| CPU | Intel Core i5-6400, Skylake, 4C/4T, без SMT | WSL |
| ISA | WSL показав AVX, AVX2, FMA, BMI1/2, ADX, AES, POPCNT; це вх╕д для synthetic classifier test, не native Linux CPU evidence | WSL |
| Пам'ять | 16 GiB, 2x8 DDR4-2133 | Windows CIM |
| Граф╕ка | Intel HD 530 + NVIDIA GTX 1050 Ti 4 GiB (Pascal, sm_61), PCI `01:00.0` | Windows + `nvidia-smi` |
| Мережа | Killer E2200 Gigabit Ethernet | Windows CIM |
| Накопичувач╕ | Kingston SNV2S1000G NVMe 1 TB; Samsung 850 EVO SATA 120 GB; Samsung HD321KJ HDD 320 GB | Windows CIM |

## Що з цього виплива╓ для WSM

**CPU ISA нараз╕ NOT_VERIFIED.** Старий Python synthetic test
`tests/test_cpu_isa.py` видалено разом ╕з Python collector-ом. Поточний
`tools/pascal/wsm_hwcheck.pas` чита╓ PCI identity, але не CPUID/MSR чи
`/proc/cpuinfo` ISA flags. Датований WSL snapshot може бути лише дов╕дкою;
в╕н не ╓ bare-metal evidence ╕ не п╕дтверджу╓ `x86-64-v3` на сам╕й машин╕.

**Оч╕куваний Free graphics path - Intel i915/Mesa.** Windows/WSL snapshot
п╕дтверджу╓ ╕дентичн╕сть Intel HD 530, але не ╖╖ native Linux driver binding,
DRM/KMS display path або Plasma session. Усе це лиша╓ться `not-assessed` до
перев╕рки з native Linux/live USB. NVIDIA GTX 1050 Ti - окремий Pascal
Compatibility candidate; це не доказ роботи `nvda-580` на цьому Guix lock.

**NVMe ╓, ╕ в╕н один.** Це спостереження походить ╕з попереднього
╕нвентарю, а не з поточного FPC collector-а: `wsm-hwcheck` поки не збира╓
block-device topology. Нативний `tools/pascal/wsm_partition.pas` форму╓ лише
layout data; writer, який створю╓ device paths або розд╕ли, ще не реал╕зований.
Будь-який майбутн╕й writer ма╓ окремо врахувати NVMe naming з `p` перед номером
розд╕лу та перев╕рити реальну topology на ц╕л╕.

**Два р╕зн╕ накопичувач╕ SATA.** ╤нсталятор не повинен обирати ц╕ль
самост╕йно - т╕льки явний виб╕р користувача.

## Чого браку╓, щоб це стало проф╕лем

1. Прог╕н `wsm-hwcheck` на сам╕й машин╕ й отримання `report_id`.
2. Заповнення `verified_functions`: що реально перев╕рено (граф╕ка, звук,
   мережа, suspend).
3. Список того, що **не** перев╕рено - обов'язковий ╕ непорожн╕й.
4. `hardware_signature` з реальними PCI-╕дентиф╕каторами.

Перший крок робить `scripts/draft_profile_evidence.py` п╕сля native Linux
`wsm-hwcheck`; решту - людина, яка виконувала контрольован╕ функц╕ональн╕ тести.
Не переносити Windows/WSL спостереження в `verified_functions` ╕ не створювати
`evidence.json`, доки нема╓ report ID, реальних artifact bytes та окремих
function-test результат╕в.


## Зовн╕шн╓ досл╕дження GP107 (окремий стенд; не сертиф╕кац╕я H170)

Станом на 2026-11-27 ╕сну╓ окреме досл╕дницьке сховище
[juv4uk/gp107-nvidia-re](https://github.com/juv4uk/gp107-nvidia-re), яке
м╕стить clean-room probes, REA evidence та ф╕зичн╕ експерименти саме для
PCI ID `10de:1c82` (GP107 / GTX 1050 Ti). Його README опису╓ тестовий
стенд як Kali Rolling 2026.3, kernel `7.2.15+kali-amd64` та NVIDIA
`580.196.11`, GPU на BDF `0000:01:00.0`.

**Не ототожнювати цей test host з H170 reference machine без окремого
доказу.** Зб╕г модел╕ GPU/PCI ID п╕дтверджу╓ релевантн╕сть результат╕в до
GP107, але не п╕дтверджу╓ материнську плату, BIOS, CPU, пам'ять, Guix
channel, Linux-libre чи повний склад саме ц╕╓╖ H170 конф╕гурац╕╖. Ц╕
матер╕али ╓ зовн╕шн╕ми device-level research references, а не
`wsm-profile-evidence/2` ╕ не зм╕нюють статус жодного H170 manifest.

### Що вже доведено у GP107 research

- [Матриця можливостей](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/05-gp107-capability-matrix.md)
  розд╕ля╓ runtime-proven, statically proven, interpretation та UNPROVEN.
  Вона не стверджу╓, що RM probes в╕дкрили BAR0/MMIO або довели повний
  GPU command submission.
- [NVK compute result](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/14-nvk-vector-add-compute-result.md)
  ф╕ксу╓ один реальний vector-add compute run на окремому GP107 witness host.
  Водночас [документ над╕йност╕](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/18-procedural-deviation-and-benchmark-reliability.md)
  прямо ф╕ксу╓, що погоджений source/BTF preflight не був повн╕стю завершений
  до dispatch (**procedural deviation**). Тому це ╕сторичний device-level
  runtime fact, а не clean acceptance, поточний benchmark baseline чи доказ
  для H170; повторний експеримент потребу╓ окремого owner-approved plan.
- [Пор╕вняння NVK/NVIDIA](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/17-vulkan-compute-benchmark-open-vs-proprietary.md)
  ма╓ три повтори обох стек╕в, але було зняте до виправлень benchmark
  harness. [Документ над╕йност╕](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/18-procedural-deviation-and-benchmark-reliability.md)
  прямо познача╓ ц╕ цифри як ╕сторичн╕, не як поточний acceptance baseline.
- [Над╕йна NVIDIA baseline](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/20-reliability-baseline-proprietary.md)
  да╓ median-of-three: 20,310 ns / 2.4201 GB/s для 4,096 елемент╕в;
  1,267,551 ns / 9.9269 GB/s для 1 Mi; 10,616,000 ns / 9.4822 GB/s
  для 8 Mi. Це proprietary ICD 580.196.11 ╕ HOST_VISIBLE|HOST_COHERENT
  шлях, а не VRAM bandwidth.
- [Матриця workgroup x batching](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/21-proprietary-performance-matrix.md)
  м╕стить 108 усп╕шних NVIDIA runtime points. Вона вказу╓ на пом╕тний
  submit overhead для малих задач ╕ workload-залежний вплив local size.
- [DEVICE_LOCAL transfer/compute](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/22-device-local-transfer-and-compute-phases.md)
  м╕стить виправлений command stream ╕з memory dependencies для H2D ->
  compute -> D2H та `memoryTypeBits` validation у код╕, але build,
  synchronization-validation ╕ новий ф╕зичний rerun ще не прийнят╕.
  ╤сторичн╕ 90.46 GB/s ╕ 52.39 ms лишаються **EXPLORATORY / NOT ACCEPTED**
  ╕ не можуть бути baseline чи доказом NVK/NVIDIA performance gap.

### Обмеження й незакрит╕ питання

- Оновлений NVK A/B на виправленому benchmark harness ще не виконаний.
  docs/20-21 - NVIDIA-only baselines; docs/22 залиша╓ться EXPLORATORY / NOT
  ACCEPTED до виправлення synchronization; старе docs/17 не можна
  використовувати як остаточний NVK-vs-NVIDIA висновок.
- Canonical NVK acceptance harness - [GP107 PR #21](https://github.com/juv4uk/gp107-nvidia-re/pull/21),
  нараз╕ Draft. Додатков╕ PR #23/#24 також Draft; не запускати паралельн╕
  harness-и.
- GP107 issue [#18](https://github.com/juv4uk/gp107-nvidia-re/issues/18)
  вимага╓ version-pinned Mesa 26.3.1 source audit, read-only host
  preflight та окремого explicit owner approval перед Vulkan enumeration
  або ф╕зичним експериментом. Enumeration може створити тимчасов╕ GR
  channel/VM/BO об'╓кти; це не read-only операц╕я. До такого дозволу
  не запускати `vulkaninfo --summary`, Vulkan enumeration, channel init,
  compute submit чи reboot.
- Оф╕ц╕йний [Nouveau thermal hwmon documentation](https://docs.kernel.org/driver-api/thermal/nouveau_thermal.html) опису╓ read-only `temp1_input` там, де датчик експону╓ться; це можна best-effort записувати до/п╕сля кожного повтору.
- `VK_KHR_pipeline_executable_properties` може надати shader executable statistics (instruction counts/spills тощо), якщо extension реально доступний на конкретному NVK runtime; це instrumentation candidate, не гарант╕я п╕дтримки GP107.
- Оф╕ц╕йний [Nouveau feature status](https://nouveau.freedesktop.org/FeatureMatrix.html)
  зазнача╓, що reclocking доступний для деяких стар╕ших покол╕нь та Turing+,
  але для GP10x Pascal ╕сну╓ firmware-signing обмеження. Це важливий
  performance ceiling для GP107, а не доказ несправност╕ всього драйвера.
- Оф╕ц╕йна [Mesa NVK documentation](https://docs.mesa3d.org/drivers/nvk.html)
  опису╓ покол╕ння Kepler ╕ нов╕ш╕, але конкретний API version, features,
  performance та стаб╕льн╕сть GP107 треба брати з version-pinned source
  ╕ ф╕зичних тест╕в, а не виводити з загального опису.

### Насл╕дки для WSM

1. Збер╕гати GP107 findings як зовн╕шн╕ посилання; не коп╕ювати harness
   або велик╕ масиви raw logs у wsm-desktop.
2. Не п╕двищувати H170 profile statuses: package resolution, kernel config,
   firmware presence, runtime binding ╕ functional validation лишаються
   `not-assessed` / `unknown` до H170-specific evidence.
3. docs/22 уже м╕стить кодов╕ виправлення memory dependencies та
   `memoryTypeBits`, але ╖х треба з╕брати, перев╕рити synchronization
   validation ╕ повторити workload на тому самому стенд╕. До прийняття
   нових артефакт╕в ╕сторичн╕ DEVICE_LOCAL числа не використовувати;
   причинн╕сть NVK/NVIDIA performance gap лиша╓ться UNPROVEN.
4. Не об╕цяти ун╕версальне перевершення NVIDIA. Спершу визначити workload,
   де WSM ма╓ вим╕ряну перевагу; окремо документувати обмеження reclocking,
   power/clock control та в╕дсутн╕ функц╕╖.


## Експериментальна зб╕рка ядра для Kali (2026-12-12)

Окремо в╕д WSM/Guix: [Linux 6.18.67-wsm](KERNEL-6.18.67-WSM.md) - Debian-пакети
для поточно╖ Kali-машини власника. Зб╕рка встановлена, але завантаження ще не
перев╕рено; вона не зм╕ню╓ жоден H170 profile verdict ╕ не ╓ WSM-артефактом.

## Пов'язана матриця firmware та microcode

Для зведеного огляду firmware, microcode, л╕ценз╕й ╕ функц╕ональних обмежень
див. [H170 firmware/capability matrix](H170-FIRMWARE-MATRIX.md).

## Актуал╕зац╕я GP107: identity, UVM caller chain, firmware та FIFO evidence (2026-11-28)

Останн╕й зовн╕шн╕й GP107 REA snapshot на момент цього оновлення:
[juv4uk/gp107-nvidia-re @ `62a129608b57ca3d6cde1ca6d9beda0ba03130c5`](https://github.com/juv4uk/gp107-nvidia-re/tree/62a129608b57ca3d6cde1ca6d9beda0ba03130c5). Стар╕ evidence-посилання нижче залишаються закр╕пленими на попередньому immutable snapshot `62a129608b57ca3d6cde1ca6d9beda0ba03130c5`, якщо сам зв╕т не оновлювався.
PR [#54](https://github.com/juv4uk/gp107-nvidia-re/pull/54) закрив production BAR-read шлях до доведення safe offset; [#55](https://github.com/juv4uk/gp107-nvidia-re/pull/55) зробив ASM load leaf private; [#56](https://github.com/juv4uk/gp107-nvidia-re/pull/56) закрив Pascal pinned-dirfd identity gap. Ус╕ три merged; #53 закритий як superseded без merge. Exact-head static runs: #54 `46085676976`, #55 `46085947551`, #56 `46087161680` - success.

- **C11 API:** public `gp107_mmio_read32()` п╕сля opt-in, identity, driver-binding, BAR metadata та offset checks поверта╓ `GP107_ERR_SAFE_OFFSET_UNPROVEN=21`. Production C path не в╕дкрива╓ `resource0` contents, не мапить BAR ╕ не чита╓ register. `stat(resource0)` у inventory - лише metadata про розм╕р.
- **Free Pascal API:** `Read32()` спершу отриму╓ inventory, пот╕м виклика╓ `VerifyPinnedIdentity()` перед safe-offset refusal. Перев╕рка в╕дкрива╓ оч╕куваний BDF directory, трима╓ один fd ╕ через нього зв╕ря╓ `PCI_SLOT_NAME`, `PCI_ID`, `PCI_SUBSYS_ID`, vendor/device/revision, subsystem IDs, PCI config та driver binding (`readlinkat`). Доч╕рн╕ sysfs-файли в╕дкриваються через `openat(O_NOFOLLOW|O_NONBLOCK)` ╕ перев╕ряються `fstat`. Public API завершу╓ться code 21 до будь-якого `resource0` content open / BAR mapping / load.
- **Pascal regression:** п'ять synthetic cases перев╕ряють bound, unbound (лише в╕дсутн╕й driver link), invalid driver entry, BDF symlink на ╕нший BDF та same-BDF symlink на ╕нший PCI ID. Exact-head run `46087161680` пройшов ╕з pinned FPC 3.2.2, host-independent fail-closed gate, C/FPC compile та static tests. Це synthetic/software proof, не ф╕зичний H170 test. Packed 140-byte inventory layout не зм╕нено; `Load32Asm()` лиша╓ться поза public unit interface п╕сля #55.
- **UVM/BTF типи:** [docs/34](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/34-rea-p1-parent-object-and-test-context.md) та [docs/35](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/35-rea-p1-btf-type-proof.md) з╕ставляють ╕нструкц╕╖ з `.BTF` того самого shipped `nvidia-uvm.ko`: `g_uvm_global+0x28` = `parent_gpus[32]` (`uvm_parent_gpu_t *`), `parent+0x08` = `gpus[8]` (`uvm_gpu_t *`), `gpu+0x19f8` = `channel_manager` (`uvm_channel_manager_t *`). Розм╕ри allocation `0x1d98` ╕ `0xc228` зб╕гаються з BTF типами `uvm_gpu_struct` ╕ `uvm_parent_gpu_struct`.
- **`add_gpu` caller та аргументи ([docs/37](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/37-rea-p1-add-gpu-call-sites.md)):** доведено р╕вно два прям╕ `call add_gpu` - `0x0801eb42` ╕ `0x0801ebf7`, обидва з `uvm_gpu_retain_by_uuid`. На цих call-site `rdi` ╓ UUID-аргументом, `r8` - базою `parent->gpus[]`. Чотири `uvm_channel_manager_create` calls б╕ля `0x080bad5a`, `0x080baeba`, `0x080bb1d0`, `0x080bb2d2` належать `uvm_test_channel_sanity`: це self-test path, не доведений production GPU-init path.
- **UUID chain в╕д ioctl ([docs/38](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/38-rea-p1-register-gpu-uuid-chain.md)):** у shipped `nvidia-uvm.ko` доведено `uvm_api_register_gpu -> uvm_va_space_register_gpu -> uvm_gpu_retain_by_uuid -> add_gpu`. UUID, переданий у `add_gpu`, береться з першого поля ioctl-параметра; на г╕лц╕ `r8==0` слот `[rbp-0x118]` збер╕га╓ початковий `rdi`. Хто форму╓ UUID у userspace та в╕дпов╕дн╕сть `BDF <-> RM gpu_id` лишаються `UNPROVEN`.
- **`GetGpuInfo` call-site correction ([docs/37](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/37-rea-p1-add-gpu-call-sites.md)):** нове targeted Rizin observation виправля╓ другий `nvUvmInterfaceGetGpuInfo` call усередин╕ `uvm_gpu_retain_by_uuid`: instruction почина╓ться в Rizin `0x0801eadb`, relocation у ELF `0x1a47c` вказу╓ на поле `0x0801eadc`. Evidence `ev_580d64fc...` (`pd 14 @ 0x0801ead0`) ╕ оновлений witness hash у GP107 master. Це уточню╓ static UVM call chain, але не встановлю╓ userspace UUID producer, BDF <-> RM `gpu_id` чи H170 runtime.
- **UUID direction through GetGpuInfo ([docs/40](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/40-rea-p1-gpu-info-uuid-direction.md)):** у shipped `nvidia-uvm.ko` доведено, що UUID переда╓ться як перший вх╕дний аргумент до `nvUvmInterfaceGetGpuInfo`; у `nvidia.ko` цей аргумент forwarded через `rm_gpu_ops_get_gpu_info` до `_nv046828rm`. Тому г╕потеза, що `nvUvmInterfaceGetGpuInfo` генеру╓ UUID, в╕дкликана (`retracted hypothesis`). Хто форму╓ UUID у userspace ╕ в╕дпов╕дн╕сть `BDF <-> RM gpu_id` лишаються `UNPROVEN`; це окремий Kali/R580 статичний доказ, не H170 runtime.
- **Userspace UUID path ([docs/41](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/41-rea-p1-libcuda-userspace-uuid-source.md)):** у shipped `libcuda.so.580.196.11` (SHA-256 `20ad4403...`) статично простежено `device+0xc06` до payload ╓диного ц╕льового `ioctl(fd, 0x25, ...)`, тобто `UVM_REGISTER_GPU`; `cuDeviceGetUuid` чита╓ те саме поле. Це звужу╓ шлях UUID у userspace, але **не** доводить, хто встановлю╓ к╕нцевий callback `[holder+0x30]`, зв╕дки походить значення чи в╕дпов╕дн╕сть `BDF <-> RM gpu_id`. Build-ID/package pairing ц╕╓╖ `libcuda` ╕з уже paired kernel modules також не завершено. Це статичний R580/Kali artifact evidence, не H170 runtime або H170 package evidence.
- **Зовн╕шн╕й артефакт ╕ межа тотожност╕:** BTF зв╕т pin-ить `nvidia-uvm.ko.xz` SHA-256 `80132204f76981b2373baeb936866347e3c80e8527feb118bffe03f6adc10e8f` та в╕дновлений `.ko` SHA-256 `81b21527017a096f8276e7b93d04e82a414d03ac3b6a0831f9acba3a4ac488b6`. [docs/36 - pairing](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/36-r580-artifact-pairing.md) закрива╓ provenance **на окремому Kali test host**: встановлен╕ `.ko.xz`, DKMS outputs, розпакован╕ REA targets ╕ завантажен╕ `nvidia`/`nvidia_uvm` зб╕гаються за package/version, `srcversion` ╕ GNU Build ID. Це не доводить, що така сама package/kernel/module build pair сто╖ть на H170; H170-specific source pairing та native Linux inventory лишаються окремими.
- **Nouveau firmware dependency map ([docs/39](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/39-gp107-nouveau-firmware-dependency-map.md)):** source-only карта на Linux `f4585067150b85e33f60876149a6e742928da75e` та WHENCE snapshot показу╓ GP107 GR FECS/GPCCS ╕ software-context paths, shared GP102 ACR paths, SEC2 v0/v1 candidates та NVDEC scrubber. Це `SOURCE_CONFIRMED`/`SOURCE_CANDIDATE`, не доказ boot request/load, Guix closure/initrd/ISO presence чи pairing ╕з завантаженим `nouveau.ko`. `LICENCE.nvidia` п.2.1.2 вимага╓, щоб firmware використовувалися на ОС, що розповсюджуються п╕д OSI-approved open-source license, ╕з незм╕неними binaries та коп╕╓ю л╕ценз╕╖. В╕дпов╕дно до злитого #586, WSM не включа╓ й не перерозповсюджу╓ ц╕ blobs у Free або Compatibility channel/ISO до письмового owner/legal clearance для конкретно╖ distribution model. Окрема нев╕дпов╕дн╕сть власних package license metadata WSM залиша╓ться в╕дкритою в #367.
- **FIFO/non-stall evidence ([docs/09](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/09-gp107-fifo-nonstall-source-audit.md)):** окремий Kali Nouveau boot witness показав decoded `TOP_GR_RUNLIST_0_OBSERVED` для GR. Це не доводить, що конкретний GR/compute user channel прив'язаний до runlist 0, ╕ не доводить `NONSTALL object registration / ALLOW / refcount`; статуси - `USER_CHANNEL_RUNLIST_UNCORRELATED / NONSTALL_SUBSCRIPTION_UNPROVEN`. Це зовн╕шн╕й host, не H170 acceptance. Найменший наступний крок - read-only exact `nouveau.ko` <-> kernel source/patchset pairing на witness host; використовувати `uname -r`, `modinfo -n/-F vermagic/-F firmware`, `dpkg-query`, `readelf -n`, `sha256sum` та Debian source/patch series. Якщо pairing не встановлено, не робити runtime inference. Не запускати повторну Vulkan enumeration/submit, probe attach, driver switch, MMIO, firmware чи reboot.
- **Лишаються UNPROVEN:** `+0x1e0` як RM handle, RM class/runlist/notifier/fence semantics, `BOOT0`, `0x137000A1`, к╕нцевий callback/producer поля `device+0xc06`, його зв'язок ╕з BDF/RM `gpu_id`, повний userspace/package pairing, причина NVK<->NVIDIA gap та безпечний GP107 BAR0 register offset. Чотири channel-manager calls у self-test не закривають ц╕ питання.
- **Розмежування стенд╕в:** окремий Kali GP107 witness host ма╓ заф╕ксован╕ Nouveau boot, NVK enumeration ╕ `TOP_GR_RUNLIST_0_OBSERVED`; конкретний user GR/compute channel -> runlist та NONSTALL registration/ALLOW/refcount лишаються `UNPROVEN`. Ц╕ факти не ╓ доказом для H170. На GA-H170-Gaming 3 native Linux `wsm-hwcheck`, driver/firmware binding, Nouveau boot, Vulkan enumeration/channel/submit ╕ functional tests залишаються **NOT RUN / NOT ASSESSED**.
- **Для вс╕х стенд╕в:** physical BAR/MMIO, `resource0` contents read, driver unbind, RM/UVM ioctl, firmware/VBIOS mutation, BOOT0 register read, kernel instrumentation ╕ reboot залишаються **NOT AUTHORIZED / NOT RUN**. Ledger лиша╓ться `deferred/read-safe-offset-unproven`; `owner-approval=not-inferred`; `physical-mmio=not-authorized`.
- GP107 [docs/20-21](https://github.com/juv4uk/gp107-nvidia-re/tree/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs) залишаються NVIDIA R580-only HOST_VISIBLE/HOST_COHERENT baseline та матрицею 108 точок на зовн╕шньому host, не NVK A/B ╕ не H170 performance baseline. [docs/22](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/22-device-local-transfer-and-compute-phases.md) ма╓ оновлений code ╕з memory dependencies та `memoryTypeBits`, але build, synchronization validation ╕ ф╕зичний rerun ще не прийнят╕; ╕сторичн╕ DEVICE_LOCAL цифри - **EXPLORATORY / NOT ACCEPTED**.
- Для WSM це лише зовн╕шня GP107 software/source evidence. Вона не п╕двищу╓ H170 `runtime_binding`, firmware presence, KMS/display, functional validation, package resolution або Free/Compatibility profile verdicts. Поточний FPC `wsm-hwcheck` на GA-H170-Gaming 3 дасть лише PCI identity та доступну driver binding; це необх╕дний, але недостатн╕й крок. CPU ISA, storage topology, KMS/display, network/audio та ╕нш╕ функц╕╖ лишаються `NOT_VERIFIED`, доки не з'являться окрем╕ native collectors, functional tests ╕ прийнятий profile validator.

## Read-only PE-╕нвентар на Free Pascal (2026-11-28)

Зр╕з: `main@b7c6be06239dc4567cfb954e9c6882278458170a`. Обрано найпрост╕ший безпечно перев╕рюваний шматок Windows-╕нвентарю: **структура PE-файлу**, а не disassembler ╕ не реверс vendor-коду. ╤нструмент [wsm_pe_exports](../../tools/fpc-pe/README.md) на FPC 3.2.4 чита╓ заголовки PE/COFF ╕ таблицю експорту, не завантажуючи й не викликаючи жодно╖ функц╕╖ з образу.

Pinned witness - нев╕део складова H170 (USB/xHCI companion driver):

| Поле | Значення |
| --- | --- |
| Файл | `C:\Windows\System32\DriverStore\FileRepository\usbxhci.inf_amd64_2e6c4275823ecc2c\UsbXhciCompanion.dll` |
| Розм╕р | 195136 bytes |
| SHA-256 | `70a60534cb902130f236b2da68ac599e6c9f326d4bad1d4d05fe5507d6e09f1c` |
| REA export evidence | `ev_2420b259df471db8c1e70585e1af3268dd8db3a8a6c85aec2b99575a729deafa` (coverage: complete, 2/2) |
| REA summary view | `ev_823c628e81d43dd6fdd75c694fead1f81b567693361d4429bf95bc8a4e97f214` |

**Statically proven:** PE32+ (`amd64`), export directory RVA `141408` / size `120`, ordinal base `1`, два name-записи - `FxDriverEntryUm` (ordinal 1, RVA `0x1be20`) ╕ `__ImagePolicyMetadata` (ordinal 2, RVA `0x27080`). FPC-читач ╕ REA дають той самий наб╕р ordinal/name/RVA; parity покритий synthetic PE-ф╕кстурами в `tests/test_fpc_pe_exports.py` (╕мена, ordinal gaps, forwarder, в╕дсутн╕й export directory, fail-closed на пошкоджених образах).

**UNPROVEN / NOT RUN:** повед╕нка цих функц╕й, завантаження DLL у процес, USB-пристр╕й ╕ Linux driver binding на H170, наявн╕сть екв╕валентного драйвера в Guix closure. Це структурний ╕нвентар, а не сертиф╕кац╕я обладнання.

Меж╕: жодного vendor-коду, дампу чи б╕нарного файлу до репозитор╕ю не додано; не виконувалося GPU enumeration, CUDA/NVML, RM/UVM/D3DKMT ioctl, MMIO, firmware, reboot чи driver switch. Новий ╕нструмент не перетина╓ться з в╕дкритими FPC-PR на `wsm_hwcheck`/класиф╕катор (#831/#836/#838/#840) ╕ не зм╕ню╓ release/channel стан.

