# Процес REA -> незалежна реал╕зац╕я -> upstream -> Guix

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: робочий процес для #510-#514 та #519.
- Власник low-level GP107 evidence: [juv4uk/gp107-nvidia-re](https://github.com/juv4uk/gp107-nvidia-re).
- Власник hardware profiles, package policy та ╕нтеграц╕╖: цей репозитор╕й.

## 1. Меж╕ в╕дпов╕дальност╕

Не створювати паралельн╕ джерела ╕стини.

Що з цих доказ╕в потр╕бно **десктопу** - ╕ в якому порядку - описано окремо:
[GP107-REVERSE-NEEDS.md](GP107-REVERSE-NEEDS.md). Коротко: реверс не сто╖ть на
критичному шляху рел╕зу; в╕н потр╕бен для незалежност╕ в╕д пропр╕╓тарного блоба.

| Р╕вень | Канон╕чне м╕сце | Що там збер╕гати |
| --- | --- | --- |
| Виявлення пристрою й апаратн╕ докази | H170 owner profile та hardware evidence | PCI/USB IDs, рев╕з╕╖, джерело й р╕вень спостереження |
| GP107 reverse engineering та ф╕зичн╕ експерименти | [gp107-nvidia-re](https://github.com/juv4uk/gp107-nvidia-re) | REA artifacts, RM ABI observations, probes, raw logs, benchmark harness, capability matrix |
| Р╕шення WSM | [#510](https://github.com/juv4uk/wsm-desktop/issues/510), [#512](https://github.com/juv4uk/wsm-desktop/issues/512), [#514](https://github.com/juv4uk/wsm-desktop/issues/514), [#519](https://github.com/juv4uk/wsm-desktop/issues/519) | потр╕бн╕ можливост╕, обмеження Free/Compatibility, пр╕оритети, acceptance |
| В╕дкритий код ╕ патч╕ | в╕дпов╕дний upstream kernel/Mesa/Guix репозитор╕й | реал╕зац╕я, тести, changelog та upstream review |
| WSM-specific ╕нтеграц╕я | цей репозитор╕й | м╕н╕мальн╕ патч╕, package manifests, system profile, регрес╕йн╕ тести |

WSM не коп╕ю╓ GP107 raw evidence або harness. В╕н посила╓ться на конкретний документ, commit, тест ╕ обмеження. Зм╕на статусу hardware profile потребу╓ доказу в╕дпов╕дного р╕вня.

## 2. Класи доказ╕в

Кожне твердження ма╓ бути одним ╕з таких:

- **confirmed** - п╕дтверджено незалежним в╕дтворюваним тестом або авторитетним джерелом для точно╖ рев╕з╕╖;
- **observed** - безпосередньо побачено на конкретному хост╕/пристро╖, але меж╕ спостереження обмежен╕;
- **inferred** - лог╕чний висновок ╕з джерел або к╕лькох спостережень; причина й альтернативи зазначен╕;
- **unknown** - доказу нема╓ або джерела суперечать одне одному.

Не п╕дм╕няти одне ╕ншим:

1. пакет ╕сну╓ /= пакет розв'язаний у Guix;
2. kernel config ма╓ `=m`/`=y` /= модуль потрапив у конкретний образ;
3. модуль з╕браний /= драйвер прив'язався до пристрою;
4. драйвер прив'язався /= firmware завантажився;
5. firmware завантажився /= функц╕я пройшла тест;
6. один усп╕шний compute workload /= повноц╕нний desktop/display/media stack;
7. benchmark на ╕ншому хост╕ /= доказ для H170 reference machine.

У manifest окремо вести `kernel_config`, `package_resolution`, `runtime_binding`, firmware stages та `functional_validation`. Не п╕двищувати статуси за аналог╕╓ю.

## 3. REA та незалежна реал╕зац╕я

REA - зас╕б отримання перев╕рюваних знань, а не дозв╕л коп╕ювати закритий код.

Допустимий робочий результат досл╕дження:
- опис спостережувано╖ повед╕нки або протоколу;
- точний пристр╕й, рев╕з╕я, верс╕я драйвера/firmware та умови тесту;
- джерело доказу, confidence level, альтернативн╕ пояснення;
- незалежна специф╕кац╕я повед╕нки та тестов╕ vectors;
- список прогалин у в╕дкрит╕й реал╕зац╕╖.

Для ново╖ реал╕зац╕╖:
1. спершу перев╕рити, чи потр╕бна функц╕я вже ╓ в Linux/Mesa/upstream;
2. в╕докремити апаратне обмеження в╕д обмеження драйвера, firmware, API чи конф╕гурац╕╖;
3. написати незалежну специф╕кац╕ю з provenance;
4. в╕докремити досл╕дника в╕д реал╕затора, якщо доступн╕ окрем╕ агенти/люди: реал╕затор отриму╓ лише незалежну специф╕кац╕ю, provenance та тестов╕ vectors, а не vendor binaries, декомп╕льований вив╕д або vendor pseudocode;
5. реал╕зувати власний код без коп╕ювання vendor source, pseudocode або декомп╕льованих фрагмент╕в;
6. додати unit/synthetic tests, пот╕м physical tests за дозволом;
7. вим╕ряти регрес╕╖ та продуктивн╕сть;
8. запропонувати загальну зм╕ну upstream; WSM-specific patch залишати лише за документовано╖ причини.

Для GP107 low-level evidence лиша╓ться в [канон╕чн╕й capability matrix](https://github.com/juv4uk/gp107-nvidia-re/blob/master/docs/05-gp107-capability-matrix.md). Досл╕дницьк╕ приклади й меж╕ описан╕ в [FPC clean-room probe](https://github.com/juv4uk/gp107-nvidia-re/blob/master/docs/03-fpc-clean-room-probe.md), [proprietary artifact ABI facts](https://github.com/juv4uk/gp107-nvidia-re/blob/master/docs/11-proprietary-shipped-artifact-abi-facts.md) та [REA/ICD boundary](https://github.com/juv4uk/gp107-nvidia-re/blob/master/docs/19-rea-icd-boundary-and-memory-controls.md). WSM не створю╓ другу matrix.

## 4. Л╕ценз╕йн╕ та техн╕чн╕ меж╕

WSM Free не залежить в╕д Nonguix, proprietary drivers або nonfree firmware. В╕дом╕ nonfree залежност╕ можна описувати в manifest як зовн╕шн╕ вимоги, але не включати до Free closure.

Особливо уважно ставитися до vendor firmware:
- GP107 GR використову╓ FECS/GPCCS firmware через ACR; без потр╕бних blobs fallback поверта╓ `-ENODEV`. Не обходити ACR/signature chain.
- Skylake i915 DMC потр╕бен для повного DMC-backed runtime power management; базову граф╕ку оц╕нювати окремо.
- Intel CPU microcode може бути наданий BIOS; OS early-update package ╓ окремою залежн╕стю.
- [NVIDIA Linux driver license](https://www.nvidia.com/en-us/drivers/nvidia-license/), [LICENCE.nvidia](https://kernel.googlesource.com/pub/scm/linux/kernel/git/firmware/linux-firmware.git/+/133355e89e7f0ab5d61e51eaeda6166c1bb3deb3/LICENCE.nvidia), [Intel LICENSE.i915](https://kernel.googlesource.com/pub/scm/linux/kernel/git/firmware/linux-firmware/%2B/refs/tags/20250211/LICENSE.i915) та [Intel microcode license](https://github.com/intel/Intel-Linux-Processor-Microcode-Data-Files/blob/main/license) м╕стять обмеження щодо модиф╕кац╕╖, зворотного анал╕зу або перекладу firmware/microcode. Перед декомп╕ляц╕╓ю, перекладом firmware, обходом техн╕чного захисту або розповсюдженням пох╕дних матер╕ал╕в потр╕бна окрема правова оц╕нка застосовного права.

Це не юридичний висновок про вс╕ можлив╕ interoperability exceptions. До правово╖ оц╕нки працювати з в╕дкритим upstream source, публ╕чною документац╕╓ю, незалежними hardware observations та власними clean-room реал╕зац╕ями. Не збер╕гати vendor blobs, ключ╕, дампи або декомп╕льований код у WSM.

Детал╕ пол╕тики: [ETHICS.md](../ETHICS.md) та [LICENSING.md](../LICENSING.md).

## 5. Ф╕зичн╕ експерименти та безпека

Ф╕зичний тест ма╓ бути вузьким, описаним ╕ явно дозволеним.

Для GP107 д╕╓ окремий gate [gp107-nvidia-re #18](https://github.com/juv4uk/gp107-nvidia-re/issues/18): read-only preflight не дор╕вню╓ Vulkan enumeration. Enumeration/channel init/compute submit можуть створювати тимчасов╕ GPU objects ╕ потребують окремого owner approval. До нього не запускати `vulkaninfo`, enumeration, channel init, submit, reboot або зм╕ни драйвера/firmware.

Не виконувати автоматично:
- BIOS/UEFI, VBIOS, ME/CSME або SSD firmware update;
- destructive storage tests або запис на ф╕зичн╕ диски;
- модиф╕кац╕ю п╕дписаного firmware чи обх╕д ACR;
- benchmark без ф╕ксац╕╖ температури, power/clock state, верс╕й ╕ повтор╕в.

VM/QEMU перев╕ря╓ зб╕рку та boot, але не доводить ф╕зичний PCI binding, GPU firmware load або performance.

## 6. Бенчмарки та критер╕й переваги

Пор╕внювати в╕дкриту й закриту реал╕зац╕╖ лише за однакових:
- ф╕зичного GPU та PCI BDF;
- workload, input size, API, buffer memory type та correctness checks;
- kernel, driver, Mesa, ICD, firmware та compiler revisions;
- power/clock/thermal conditions;
- к╕лькост╕ повтор╕в ╕ способу статистичного п╕дсумку.

Окремо вим╕рювати throughput, latency/frame time, CPU overhead, memory/VRAM, transfer, power та stability. Не називати пох╕дний `effective GB/s` ф╕зичною пропускною здатн╕стю VRAM/PCIe.

Перевага заявля╓ться для конкретного workload ╕ метрики, якщо вона в╕дтворю╓ться та не куплена регрес╕╓ю correctness, stability або security. Ун╕версальна перемога над закритим драйвером не ╓ acceptance criterion.

## 7. Guix та проф╕л╕

Pinned Guix channel уже ма╓ Mesa 26.2.6 з NVK для x86_64 ╕ Linux-libre 7.3.5 з kernel config для i915, nouveau, alx, HDA, AHCI, NVMe та xHCI. Це усува╓ потребу створювати fork/override лише для вв╕мкнення драйвер╕в; це не доводить build, runtime або firmware success.

`systems/wsm-gp107.modconfig` належить лише окремому proprietary NVIDIA Compatibility ISO й навмисно вимика╓ nouveau/i915. Не використовувати його для Free profile.

Guix ╕нтеграц╕я в╕дбува╓ться п╕сля source/license evaluation та package closure review. Free ╕ Compatibility залишаються окремими проф╕лями; nonfree firmware не переходить у Free через сп╕льний package list.

## 8. Готовн╕сть задач╕

Зм╕на готова до merge, якщо:
- ╓ ч╕тка проблема, пристр╕й/рев╕з╕я та evidence provenance;
- в╕дд╕лено confirmed/observed/inferred/unknown;
- нема╓ скоп╕йованого vendor code/firmware;
- ╓ тести коректност╕ й regression plan;
- benchmark ма╓ baseline та в╕дтворюван╕ умови, якщо заявля╓ться performance win;
- package/profile statuses не п╕двищен╕ без в╕дпов╕дного proof;
- upstream шлях перев╕рено, а WSM-specific patch ма╓ об╜рунтування;
- exact-head CI зелений, diff перев╕рений, rollback зрозум╕лий.
