# QEMU CXL та cxl_test: результати feasibility

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: п╕дтверджений ╕нженерний експеримент; не hardware compatibility certification
- Дата: 2026-11-25
- Пов'язана задача: [#94 - QEMU CXL та kernel cxl_test](https://github.com/juv4uk/wsm-desktop/issues/94)
- Реал╕зац╕я: [#95 - QEMU Type 3 model probe](https://github.com/juv4uk/wsm-desktop/pull/95), [#104 - Linux guest sysfs enumeration](https://github.com/juv4uk/wsm-desktop/pull/104)

## Р╕шення

Для WSM доц╕льно використовувати **три окрем╕ р╕вн╕ тестування**, а не один ун╕версальний CXL тест:

1. **Synthetic sysfs fixtures** - швидка обов'язкова перев╕рка parser-а та typed topology relationships у звичайному CI.
2. **QEMU Type 3 Linux guest** - необов'язковий end-to-end smoke для реального kernel driver discovery та read-only sysfs enumeration.
3. **Linux `cxl_test` + ndctl CXL tests** - окремий розширений test environment для повед╕нки driver stack на складн╕ш╕й емульован╕й тополог╕╖, коли WSM почне споживати ц╕ в╕дносини або п╕дтримувати decoder/region workflow.

Жоден ╕з цих р╕вн╕в не ╓ доказом сум╕сност╕ ф╕зичного CXL пристрою. CXL не повинен ставати обов'язковим компонентом базового x86_64 desktop preflight.

## QEMU model: що доведено

### Model-only probe (#95)

QEMU запускали з одним synthetic volatile Type 3 пристро╓м:

- machine: `q35,cxl=on`;
- accelerator: TCG;
- host bridge: `pxb-cxl`;
- root port: `cxl-rp`;
- endpoint: `cxl-type3`;
- memory backend: 256 MiB volatile RAM;
- CXL fixed memory window задавався лише як частина модел╕ QEMU;
- QMP `info qtree` п╕дтвердив створений об'╓кт `cxl-vmem0` ╕з типом `cxl-type3`.

Фактичне п╕дтвердження: [CXL QEMU model workflow](https://github.com/juv4uk/wsm-desktop/actions/workflows/cxl-qemu-feasibility.yml) у PR #95. Усп╕шний run доводить, що встановлений QEMU binary прийняв конф╕гурац╕ю та створив саме Type 3 object; перев╕рка одного лише `-device help` або оч╕кування timeout такого доказу не дають.

### Linux guest sysfs enumeration (#104)

Окремо завантажено точний runner kernel у disposable QEMU TCG guest з одним synthetic CXL Type 3 volatile device. В╕с╕м kernel modules ╕з залежностями розпаковано до тимчасового initramfs ╕ завантажено **т╕льки всередин╕ guest**.

Фактичний усп╕шний запуск:

- GitHub Actions run: [#45688904621](https://github.com/juv4uk/wsm-desktop/actions/runs/45688904621);
- QEMU: `8.2.2 (Debian 1:8.2.2+ds-0ubuntu1.18)`;
- guest kernel: `7.0.0-1017-azure`;
- CXL module dependency closure: 8 модул╕в, 1,162,544 байти у розпакованому вигляд╕;
- `guest_sysfs_enumeration=observed`;
- `cxl_memdev_count=1`;
- `cxl_region_created=false`.

У `/sys/bus/cxl/devices` виявлено 11 ╕мен вузл╕в:

```text
decoder0.0
decoder1.0
decoder2.0
decoder2.1
decoder2.2
decoder2.3
endpoint2
mem0
nvdimm-bridge0
port1
root0
```

Read-only `devtype` observations:

| Вузол | Пов╕домлений `devtype` |
| --- | --- |
| `root0` | `cxl_port` |
| `port1` | `cxl_port` |
| `endpoint2` | `cxl_port` |
| `decoder0.0` | `cxl_decoder_root` |
| `decoder1.0` | `cxl_decoder_switch` |
| `decoder2.0`-`decoder2.3` | `cxl_decoder_endpoint` |
| `nvdimm-bridge0` | `cxl_nvdimm_bridge` |
| `mem0` | node name ╕ memdev counter; `devtype` для нього цей probe не збирав |

Результат п╕дтверджу╓, що ACPI CEDT/ACPI0017, QEMU Type 3 model ╕ Linux CXL drivers можуть разом породити гостьове дерево root/ports/endpoint/decoders та один memdev.

**Не виводити ф╕зичну пару `endpoint2 <-> mem0` лише з того, що обидва вузли ╕снують.** Linux CXL driver documentation прямо зазнача╓, що sysfs не збер╕га╓ в╕дношення м╕ж endpoint ╕ memdev ф╕зичного пристрою. WSM ма╓ ф╕ксувати лише явно представлен╕ symlink/parent/child edges; коли зв'язок не експону╓ться - залишати його `unknown/not-exposed`, а не реконструювати за ╕ндексами чи порядком enumeration.

## Пор╕вняння тестових р╕вн╕в

| Вар╕ант | Що перев╕ря╓ | Чого не доводить | Рекомендоване використання |
| --- | --- | --- | --- |
| Synthetic sysfs fixtures | Parser, нормал╕зац╕ю node names, `devtype`, symlink graph, missing/permission-denied states, privacy filtering | Реальне створення kernel kobjects, driver binding, ACPI/PCI enumeration | Швидк╕ обов'язков╕ unit tests; детерм╕нован╕ edge cases |
| QEMU Type 3 guest | Реальна повед╕нка конкретного гостьового kernel/driver stack на емульован╕й ACPI/PCI/CXL topology; фактичн╕ sysfs nodes | Cache coherency, реальна ф╕зична пам'ять, firmware конкретного vendor, ф╕зична сум╕сн╕сть, production reliability | Необов'язковий CI smoke п╕сля зм╕н topology/evidence parser-а |
| Linux `cxl_test` + ndctl | Driver-stack повед╕нку на емульованих host bridges, switches, memory devices ╕ mailboxes; live topology/sysfs; ширш╕ сценар╕╖ порт╕в/decoder/region | Повну ф╕зичну платформу, реальну firmware, electrical/link characteristics, cache-coherency hardware | Розширен╕ kernel/driver developer tests; запускати окремо, не в базовому installer path |
| Physical CXL system | Реальний BIOS/firmware, ф╕зичн╕ links, memory device та platform behavior | Автоматично - ус╕ ╕нш╕ платформи чи конф╕гурац╕╖ | Окремий hardware lab evidence ╕з повним provenance |

### QEMU limitations

Оф╕ц╕йна QEMU документац╕я опису╓ Type 3 memory devices, CXL 2.0+ topology, host bridges, ports, switches, DOE/AER/IDE-related PCIe interfaces та volatile/persistent memory backends. Водночас вона прямо зазнача╓, що QEMU **не емулю╓ cache-coherency protocol**. Отже, QEMU не може сертиф╕кувати CXL.cache, реальне coherent memory sharing або ф╕зичн╕ властивост╕ fabric.

У поточному WSM smoke ми навмисно не створювали CXL region ╕ не виконували memory allocation через CXL. Видима наявн╕сть decoder nodes не означа╓, що decoder-и committed або рег╕он активовано.

### Linux `cxl_test`

Upstream Linux опису╓ `cxl_test` як framework, що емулю╓ host bridges, switches, memory devices та mailboxes для тестування CXL driver stack без ф╕зичного обладнання. Документац╕я в╕др╕зня╓ його в╕д KUnit:

- `cxl_test` потр╕бен для повед╕нки, залежно╖ в╕д live topology ╕ sysfs ABI;
- KUnit - для ╕зольовано╖ лог╕ки без повно╖ topology;
- upstream build entry point для test modules: `make M=tools/testing/cxl`;
- integration tests п╕дтримуються в ndctl repository у `test/cxl-<name>.sh`.

Це кращий кандидат для майбутнього розширеного тестування driver interaction, н╕ж розширювати preflight скрипт прямими control operations.

## Арх╕тектура WSM: наступна робота

1. Додати synthetic sysfs fixtures для `root0 -> port -> endpoint`, decoder type та в╕дсутн╕х/недоступних attributes.
2. Перев╕ряти т╕льки реальн╕ sysfs symlinks/parent references. Не вигадувати endpoint<->memdev relation: upstream прямо попереджа╓, що вона не експону╓ться.
3. Розд╕лити стани: `observed`, `not-exposed`, `not-enumerated`, `permission-denied`, `not-applicable`; в╕дсутн╕сть вузла не дор╕вню╓ доведен╕й несум╕сност╕.
4. Залишити QEMU guest scenario необов'язковим CI job, а `cxl_test` - окремою розширеною задачею, коли з'явиться конкретна повед╕нка WSM, яку треба тестувати.
5. Не зм╕нювати report schema та core collector, доки власники #5/#6/#16/#18 не погодять typed topology contract.

## Безпеков╕ меж╕

Поточний guest сценар╕й:

- не ма╓ в╕ртуального диска, NIC чи host passthrough;
- працю╓ п╕д QEMU TCG;
- коп╕ю╓ kernel image ╕ module files т╕льки в тимчасовий workspace;
- завантажу╓ CXL modules т╕льки всередин╕ guest;
- монту╓ guest `/sys` та `/proc` read-only;
- не створю╓ CXL region ╕ не програму╓ decoder-и;
- не чита╓ serial numbers, poison lists, HPA/DPA coordinates чи firmware payloads;
- не викону╓ scrub, ECS reset, memory repair, sanitize, erase або firmware update;
- не зм╕ню╓ host sysfs, host module state чи ф╕зичн╕ пристро╖.

## Джерела

- QEMU, [Compute Express Link (CXL) devices](https://www.qemu.org/docs/master/system/devices/cxl.html) - модель Type 3, приклади тополог╕╖ та обмеження cache-coherency emulation.
- Linux kernel, [CXL driver operation](https://www.kernel.org/doc/html/latest/driver-api/cxl/linux/cxl-driver.html) - роль root/ports/endpoints/memdev, ACPI0017/CEDT discovery та обмеження endpoint<->memdev relation у sysfs.
- Linux kernel, [Testing CXL](https://docs.kernel.org/next/driver-api/cxl/testing.html) - розпод╕л ролей cxl_test та KUnit, build instructions ╕ ndctl test integration.
- WSM [QEMU Type 3 model workflow](https://github.com/juv4uk/wsm-desktop/actions/workflows/cxl-qemu-feasibility.yml).
- WSM [Linux guest sysfs workflow](https://github.com/juv4uk/wsm-desktop/actions/workflows/cxl-qemu-guest.yml).

---
**Висновок:** QEMU guest test уже ╓ корисним в╕дтворюваним regression test для CXL enumeration. Наступна ╕нженерна ц╕нн╕сть - не створювати region або виконувати RAS команди, а формал╕зувати безпечне читання topology edges та перев╕ряти ╖х на fixtures ╕ QEMU guest.
