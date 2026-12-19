# Синтетичне тестування CXL: QEMU, cxl_test ╕ sysfs-ф╕кстури

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Дата перев╕рки джерел: 25 листопада 2026 року
- Статус: feasibility note; експеримент на реальному QEMU guest ще не виконано
- Пов'язано: #94 (CXL synthetic topology), #18 (device topology), #79 (╕зольований QEMU guest runner)
- Межа: лише тестова ╕нфраструктура; схема, колектор та пол╕тика ╕нсталятора не зм╕нюються

## Висновок

Для WSM потр╕бн╕ три р╕зн╕ р╕вн╕ тест╕в. ╥х не сл╕д зм╕шувати або подавати як вза╓мозам╕нн╕:

1. **Synthetic sysfs fixtures** - основа швидких ╕ детерм╕нованих тест╕в парсера та семантичного вал╕датора. Вони перев╕ряють правильн╕сть читання вже сформованих об'╓кт╕в ╕ зв'язк╕в, але не запускають kernel driver.
2. **Linux `cxl_test`** - найкращий upstream-шлях для перев╕рки повед╕нки CXL driver stack на жив╕й емуляц╕йн╕й тополог╕╖ та реальному sysfs ABI. В╕н потребу╓ спец╕ально з╕браних kernel modules ╕ окремого тестового kernel.
3. **QEMU CXL Type 3** - end-to-end перев╕рка PCI/ACPI enumeration у справжньому guest kernel. Вона корисна для одн╕╓╖-двох контрольних тополог╕й, але сама собою не перев╕ря╓ повний протокол когерентност╕, ф╕зичне обладнання або працездатн╕сть рег╕ону пам'ят╕.

**Рекомендац╕я:** спочатку побудувати synthetic fixtures для майбутнього #18; паралельно перев╕рити наявн╕сть CXL-конф╕гурац╕╖ та модул╕в у середовищ╕ #79; окремий QEMU Type 3 smoke запускати лише п╕сля проходження цього gate. Для широкого тестування драйвер╕в використовувати окремий `cxl_test` lane, а не роздувати базовий `make check` чи обов'язковий hardware preflight.

## Перев╕рен╕ upstream-можливост╕

### QEMU CXL

Стаб╕льний upstream-рел╕з QEMU на дату перев╕рки - **11.1.3 в╕д 28 жовтня 2026 року**; 11.2.0-rc1 в╕д 18 листопада ╓ кандидатом у випуск, а не базовою верс╕╓ю для в╕дтворюваного тесту.

Оф╕ц╕йна документац╕я опису╓ CXL 2.0+ emulation, host bridges, root ports, switches, Type 3 volatile/persistent memory, HDM decoders, DOE, AER та IDE. Для м╕н╕мального WSM smoke достатньо одного volatile Type 3 пристрою без switch ╕ без створення memory region.

Приклад device topology з оф╕ц╕йно╖ документац╕╖ QEMU:

```sh
qemu-system-x86_64 \
  -M q35,cxl=on \
  -m 4G,maxmem=8G,slots=8 \
  -smp 4 \
  -object memory-backend-ram,id=vmem0,share=on,size=256M \
  -device pxb-cxl,bus_nr=12,bus=pcie.0,id=cxl.1 \
  -device cxl-rp,port=0,bus=cxl.1,id=root_port13,chassis=0,slot=2 \
  -device cxl-type3,bus=root_port13,volatile-memdev=vmem0,id=cxl-vmem0 \
  -M cxl-fmw.0.targets.0=cxl.1,cxl-fmw.0.size=4G
```

Це фрагмент конф╕гурац╕╖ CXL-пристро╖в, а не повна команда запуску WSM guest: kernel, initramfs, serial console, timeout та bounded output мають надходити з окремого runner. У CI потр╕бно додати `-nodefaults`, `-no-user-config`, `-nic none` ╕ не передавати гостьов╕й систем╕ жодних host block devices, USB/GPU passthrough або shared folders.

Важлив╕ меж╕ QEMU-модел╕:

- Документац╕я прямо обмежу╓ модель одним host ╕ статичною topology; fabric management не моделю╓ться.
- QEMU не емулю╓ CXL cache-coherency protocol. Ус╕ твердження про когерентн╕сть, реальний bandwidth/latency, RAS recovery чи ф╕зичну сум╕сн╕сть поза цим тестом.
- QTG 0 - ╓диний QTG, який зараз п╕дтриму╓ться моделлю QEMU.
- Для першого smoke перев╕ряти лише discovery та read-only topology. Не запускати `cxl create-region`, не програмувати decoders ╕ не додавати CXL memory до системного RAM: це вже ╕нший тест ╕з конф╕гурац╕йними записами та б╕льшим ризиком.

QEMU Type 3 з volatile memory доступний ╕ в документац╕╖ г╕лки 8.2; тому не сл╕д автоматично вважати, що поточний Ubuntu QEMU 8.2.x не ма╓ CXL. Але WSM ма╓ перев╕ряти фактичну зб╕рку: наявн╕сть device models ╕ усп╕шне розбирання `q35,cxl=on` - обов'язковий preflight, а не припущення за номером пакета. Для контрольного baseline рекомендовано заф╕ксувати stable 11.1.3 та точний build/package origin.

### Linux `cxl_test`, ndctl ╕ KUnit

Поточна документац╕я Linux розр╕зня╓ два шляхи:

- `cxl_test` ╕з `tools/testing/cxl/` емулю╓ host bridges, switches, memory devices та mailboxes. В╕н призначений для тест╕в, що залежать в╕д живо╖ topology: port/endpoint enumeration, region assembly, decoder commit ╕ sysfs ABI.
- KUnit перев╕ря╓ ╕зольовану лог╕ку без CXL topology: encoding/decoding, interleave/address translation, firmware/device data parsing ╕ mailbox logic через stub transport. KUnit не зам╕ню╓ `cxl_test` для topology tests.

Оф╕ц╕йна процедура `cxl_test`:

```sh
# У корен╕ kernel source tree, що в╕дпов╕да╓ тестовому kernel:
make M=tools/testing/cxl

# П╕сля встановлення модул╕в до в╕дпов╕дного тестового kernel:
meson test -C build --suite cxl
```

Модул╕ потр╕бно з╕брати для того самого kernel, у якому вони завантажуватимуться. Для CI це означа╓ окремий test kernel, узгоджен╕ kernel source/config та module ABI; не можна збирати модул╕ для одного ядра й завантажувати ╖х у випадкове ядро GitHub runner.

Документац╕я ndctl м╕стить типовий CXL test config fragment. Основн╕ параметри:

- `CONFIG_CXL_BUS=m`
- `CONFIG_CXL_PCI=m`
- `CONFIG_CXL_ACPI=m`
- `CONFIG_LIBNVDIMM=m`
- `CONFIG_CXL_MEM=m`
- `CONFIG_CXL_PORT=m`
- `CONFIG_CXL_REGION=y`
- для повно╖ ndctl CXL suite додатково: `CONFIG_CXL_REGION_INVALIDATION_TEST=y`, `CONFIG_CXL_FEATURES=y`, `CONFIG_DAX=m`, `CONFIG_DEV_DAX=m`, `CONFIG_DEV_DAX_CXL=m`, `CONFIG_MEMORY_HOTPLUG=y`, `CONFIG_MEMORY_HOTREMOVE=y` та залежност╕ конкретних тест╕в.

`CONFIG_CXL_PMEM` потр╕бен для persistent-memory test coverage, але не ╓ умовою лише для первинного volatile Type 3 discovery. Фактичний наб╕р залежить в╕д тестового сценар╕ю; цей список не сл╕д механ╕чно переносити до WSM production kernel.

### Готовий upstream CI для CXL tests

Про╓кт [pmem/ndctl-test-runner](https://github.com/pmem/ndctl-test-runner) нада╓ GitHub Actions harness, який:

1. перев╕ря╓ окремо задан╕ kernel ╕ ndctl repository/branch;
2. збира╓ kernel з CXL test config;
3. запуска╓ kernel у QEMU через run_qemu infrastructure;
4. викону╓ вибрану `cxl` suite та публ╕ку╓ per-test summary/logs.

README опису╓ приклад ╕з CXL maintainer tree `cxl/cxl.git`, branch `next`, ndctl branch `pending`, suite `cxl` ╕ timeout 35 хвилин. На дату огляду репозитор╕й `ndctl-test-runner` мав commit `7d5619a59f9fe27be38a8c8d643124c00968dab2`.

Це корисний upstream-maintained **reference harness**, але не нова WSM runtime dependency. Якщо його використовувати в окремому WSM research workflow, потр╕бно заф╕ксувати commit самого harness, kernel ╕ ndctl; перев╕рити workflow та вс╕ third-party actions; не передавати secrets; обмежити permissions та збер╕гати точн╕ revision IDs. Не п╕дключати рухом╕ `main`/`next`/`pending` як release evidence.

## Що реально видно в Linux CXL sysfs

Kernel driver розд╕ля╓ лог╕чну topology та memory-device object:

| Sysfs object / link | Що доводить | Обмеження для WSM |
|---|---|---|
| `root0`, `portX` з `devtype=cxl_port` | Kernel створив logical CXL root/port object | Сам факт object не доводить реальну передачу memory traffic |
| `portX/dportY` | Downstream port, який може бути target для decode | Збер╕гати лише relationship, п╕дтверджений symlink |
| `portX/uport` | Upstream device, що опубл╕кував port capability | Не п╕дм╕няти це ф╕зичною схемою board |
| `portX/parent_dport`, `endpointX/parent_dport` | Який downstream port батьк╕вського port веде до доч╕рнього port/endpoint | Це явний kernel edge, його можна тестувати у synthetic graph |
| `endpointX/decoderX.Y` | Endpoint decoder та його властивост╕ | Decoder state не дор╕вню╓ memory reliability |
| `root0/decoderX.Y`, `portX/decoderX.Y` | Root/switch decoder object | Частина decoder attributes ╓ writable; preflight чита╓ лише затверджений RO allowlist |
| `memX` | Окремий CXL memory-device object в╕д `cxl_pci` | Kernel sysfs **не м╕стить endpoint<->memdev relationship**; не з'╓днувати ╖х за ╕менем або порядком |

Для первинно╖ read-only перев╕рки достатньо перерахувати `/sys/bus/cxl/devices`, прочитати `devtype` та дозволен╕ symlink `uport`, `parent_dport`, `dportY`; заф╕ксувати наявн╕ decoder object names ╕ типи. Не читати `memX/serial`, firmware unique identifiers або raw poison data.

Не читати/не записувати sensitive чи state-changing surfaces: `security/sanitize`, `trigger_poison_list`, scrub/repair controls, decoder `target*`/commit/region configuration та будь-як╕ firmware update controls. `regionX` не ╓ вимогою для enumeration smoke: region може бути в╕дсутн╕й, якщо гостьова система його не створювала.

## Перев╕рка середовища перед QEMU експериментом

Усп╕шний #79 використовував гостьове ядро з л╕н╕йки Azure runner kernel; попередн╕й exact run заф╕ксував `7.0.0-1017-azure`. Це **не ╓ доказом**, що потр╕бн╕ CXL options або modules наявн╕. Runner images рухаються: публ╕кац╕я Ubuntu 24.04 image в╕д 22 листопада 2026 року вже назива╓ `7.0.0-1020-azure`. Тому у кожному run потр╕бно збер╕гати exact output, а не робити висновок ╕з назви `ubuntu-24.04`.

Перший read-only probe ма╓ виконати:

```sh
set -eu
uname -r
qemu-system-x86_64 --version
qemu-system-x86_64 -device help | grep -E 'pxb-cxl|cxl-rp|cxl-type3|cxl-upstream|cxl-downstream'
KCFG="/boot/config-$(uname -r)"
if [ -r "$KCFG" ]; then
  grep -E '^CONFIG_CXL_(BUS|PCI|ACPI|MEM|PORT|REGION|PMEM)=' "$KCFG" || true
elif [ -r /proc/config.gz ]; then
  zcat /proc/config.gz | grep -E '^CONFIG_CXL_(BUS|PCI|ACPI|MEM|PORT|REGION|PMEM)=' || true
else
  echo "kernel config: unknown"
fi
for module in cxl_core cxl_pci cxl_acpi cxl_mem cxl_port; do
  modinfo "$module" 2>&1 | sed -n '1,4p' || true
done
```

╤нтерпретац╕я:

- В╕дсутн╕сть `/boot/config-*` та `/proc/config.gz` означа╓ **unknown**, а не в╕дсутн╕сть п╕дтримки.
- `CONFIG_*=m` без доступного точного `.ko` у guest initramfs недостатньо: модуль треба передати з т╕╓╖ само╖ kernel build або з╕брати разом ╕з test kernel.
- Наявн╕сть `modinfo` на host не доводить, що guest initramfs реально завантажив модул╕. Потр╕бн╕ окрем╕ guest-side докази `modprobe/insmod`, driver binding та створених sysfs objects.
- Якщо kernel config або QEMU device models не доступн╕, сценар╕й зупиня╓ться як `environment unavailable`; це не CXL incompatibility verdict.

## Пор╕вняння та рекомендований порядок

| Метод | Перев╕ря╓ | Не перев╕ря╓ | М╕сце у WSM |
|---|---|---|---|
| Synthetic sysfs fixtures | path resolution, symlink graph, devtype parsing, unknown/dangling edge, privacy filters | Реальний kernel, driver binding, PCI/ACPI discovery | Перший крок для #18; звичайний швидкий CI |
| `cxl_test` + ndctl | Живий CXL driver stack, topology objects, sysfs ABI, region/decoder behavior у тестовому kernel | Ф╕зичний пристр╕й, firmware implementation, electrical reliability | Окремий пов╕льний/н╕чний kernel-test lane |
| QEMU Type 3 | Guest PCI/ACPI discovery, CXL driver enumeration, реальн╕ sysfs links у guest kernel | Повна coherency/fabric model, реальн╕ latency/RAS/firmware, ф╕зична сум╕сн╕сть | Один optional end-to-end smoke п╕сля kernel/module gate |
| KUnit | ╤зольовану kernel logic ╕ parser/helper behavior | Живу topology та PCI device discovery | Upstream driver logic; не зам╕ня╓ #18 fixtures або `cxl_test` |

Рекомендована посл╕довн╕сть:

1. Для #18 п╕дготувати fixture наб╕р: один прямий root->host bridge->root port->endpoint; switch з двома downstream ports; два Type 3 devices; в╕дсутн╕й endpoint<->memdev edge; dangling symlink; в╕дсутн╕й decoder; partial/inaccessible sysfs; synthetic serial, який ма╓ бути в╕дф╕льтрований.
2. Перев╕рити QEMU device models ╕ точн╕ `CONFIG_CXL_*`/module inputs у runner. Зберегти `uname -r`, QEMU version, kernel config, `modinfo`, module hashes та exact CI image release.
3. Якщо gate пройдено - зробити окремий disposable no-disk/no-network QEMU guest ╕з одним volatile Type 3 device. П╕дтвердити лише PCI/ACPI enumeration ╕ RO sysfs edges; не створювати region.
4. Для глибшо╖ тополог╕╖ та повед╕нки drivers запустити `cxl_test`/ndctl на окремому kernel через dedicated QEMU test lane. Залишити destructive suite вимкненою.
5. Лише п╕сля цього розглядати optional CXL provider у зв╕т╕ #18. Не додавати CXL як обов'язкову вимогу WSM preflight.

## Acceptance для першого QEMU Type 3 smoke

- Exact commit kernel, exact QEMU version/build ╕ runner image записан╕ в артефакт╕ run.
- `q35,cxl=on` та `cxl-type3` усп╕шно створено; guest kernel ма╓ потр╕бн╕ CXL options/modules.
- У guest ╕сну╓ `/sys/bus/cxl/devices`; знайдено щонайменше один оч╕куваний CXL port/endpoint ╕ один memdev object, якщо драйвер ╖х експону╓.
- Ус╕ relationship edges виводяться лише з перев╕рених symlink або decoder ABI; endpoint<->memdev лиша╓ться `unknown`.
- Увесь probe read-only: нема╓ `cxl create-region`, decoder writes, poison retrieval, scrub, sanitize, firmware actions або memory hotplug.
- Не передаються serial numbers, HPA/DPA координати чи raw poison addresses.
- Нема╓ disk, NIC, host passthrough чи network у тестовому guest; output bounded ╕ збер╕га╓ лише потр╕бн╕ summary/evidence.
- Висновок назива╓ться **synthetic QEMU topology enumeration**, не hardware compatibility certification.

## Джерела

1. [QEMU CXL model, limitations and device examples](https://www.qemu.org/docs/master/system/devices/cxl.html)
2. [QEMU official releases](https://www.qemu.org/download/)
3. [Linux: Testing CXL (`cxl_test` and KUnit)](https://docs.kernel.org/next/driver-api/cxl/testing.html)
4. [Linux: CXL driver operation and topology objects](https://docs.kernel.org/driver-api/cxl/linux/cxl-driver.html)
5. [Linux: CXL sysfs ABI](https://docs.kernel.org/admin-guide/abi-testing.html)
6. [ndctl build and CXL test configuration](https://github.com/pmem/ndctl/blob/main/README.md)
7. [ndctl-test-runner: QEMU-based CXL test harness](https://github.com/pmem/ndctl-test-runner/tree/7d5619a59f9fe27be38a8c8d643124c00968dab2)
8. [GitHub Actions Ubuntu 24.04 runner image release 20261122.23](https://github.com/actions/runner-images/releases/tag/ubuntu24%2F20261122.23)
9. [QEMU RFC: initialize Type 3 regions at guest boot](https://lore-kernel.gnuweeb.org/qemu-devel/0b67947b-e4ee-4e47-b61f-c6ae06501298%40gmail.com/T/) - RFC only, not baseline behavior.


## Обмеження ресурс╕в CXL guest runner

П╕дготовка kernel module dependency closure ма╓ жорсткий л╕м╕т як для archive input (128 MiB на module), так ╕ для aggregate expanded output (128 MiB на closure). `zstd`, `xz` та `gzip` запускаються через pipe; stdout чита╓ться потоково невеликими блоками й запису╓ться лише до встановленого л╕м╕ту. На першому байт╕ понад budget subprocess завершу╓ться, частковий файл видаля╓ться; кожен decompressor ма╓ timeout 20 секунд. Нерозпакован╕ `.ko` коп╕юються тим самим bounded reader-ом, а aggregate remainder переда╓ться в кожний наступний виклик.

Host commands використовують сп╕льний `scripts/qemu_boot_smoke.py:run_bounded_process`: stdout/stderr мають окрем╕ ф╕ксован╕ capture budgets. QEMU guest serial обмежений 64 KiB, stderr - 16 KiB; перевищення не перев╕ря╓ться постфактум п╕сля необмеженого `capture_output`.

Результати feasibility та меж╕ тестового фреймворку - у [CXL-QEMU-AND-TEST-FRAMEWORK-FEASIBILITY.md](CXL-QEMU-AND-TEST-FRAMEWORK-FEASIBILITY.md).
