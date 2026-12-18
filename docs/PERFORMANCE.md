# Швидк╕сть: що беремо з Clear Linux, а що н╕

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **╤СТОРИЧНИЙ ДОСЛ╤ДНИЦЬКИЙ ДОКУМЕНТ.** Python benchmark/boot collectors вилучен╕ 2026-12-16. Описан╕ нижче стар╕ команди й артефакти не ╓ активними ╕нструментами. Новий нативний benchmark harness ще не реал╕зований; не заявляти вим╕рян╕ результати без нового FPC/Bazar-based collector та сирих даних.

- Статус: **частково реал╕зовано** (`wsm/systems/performance.scm`), не вим╕ряно
- Задача: [#151](https://github.com/juv4uk/wsm-desktop/issues/151), батьк╕вська [#147](https://github.com/juv4uk/wsm-desktop/issues/147)
- План поточного виправлення provenance: [virtualization evidence](superpowers/plans/2026-11-26-perf-virtualization-evidence.md)
- План пасивних вим╕р╕в: [PSI та zram observations](superpowers/plans/2026-11-26-perf-pressure-observations.md)
- План Guix-native повторного використання артефакт╕в: [п╕дписан╕ derivations ╕ substitutes](superpowers/plans/2026-11-26-guix-native-artifact-reuse.md)
- План boot-м╕рок: [read-only boot profile collector](superpowers/plans/2026-11-26-boot-profile-collector.md)
- Р╕шення: [ADR 0007](decisions/0007-clear-linux-principles.md)

## Головна р╕зниця, яку варто зрозум╕ти

Clear Linux був швидким тому, що **перебудовував увесь св╕т** власним конве╓ром
комп╕лятор╕в: PGO, LTO, BOLT, агресивн╕ прапорц╕, власн╕ патч╕. Це працю╓, коли в
тебе ╓ Intel, build farm ╕ команда комп╕лятор╕в. У WSM нема╓ н╕ першого, н╕
другого, н╕ третього.

Коп╕ювати `-O3 -march=native` для вс╕╓╖ системи означа╓ зробити зб╕рку
нев╕дтворюваною й отримати дистрибутив, який пада╓ на ╕ншому зал╕з╕. Це прямо
суперечить принципу 4 про╓кту.

## Що беремо: `--tune`

У Guix ╓ чесн╕ший механ╕зм, н╕ж глобальн╕ прапорц╕ - **`--tune`**. В╕н оптим╕зу╓
лише пакети, позначен╕ властив╕стю `tunable?`, збира╓ ╖х ╕з `-march=<cpu>`,
**графтить** у граф залежностей (тож залежн╕ не перебудовуються) ╕ запису╓
перетворення так, що зб╕рку можна повторити.

Ключове: в╕н не жертву╓ в╕дтворюван╕стю. З погляду Guix це просто ╕нший, але
ч╕тко визначений граф залежностей.

```sh
guix package --tune=x86-64-v3 -i blender
guix shell --tune eigen-benchmarks -- benchBlasGemm 240 240 240
```

Ц╕на, яку варто знати: для налаштованих пакет╕в **не запускаються тести** - build
farm може не мати ц╕╓╖ м╕кроарх╕тектури. Тобто `--tune` - це опц╕я для
користувача, а не для рел╕зного образу.

Тому в WSM:

- **базовий образ збира╓ться без `--tune`** - переносим╕сть ╕ тести важлив╕ш╕;
- користувач, який хоче швидше на сво╓му зал╕з╕, ставить `--tune` сам, св╕домо;
- р╕вень, який п╕дтриму╓ машина, визнача╓ться контрактом `wsm-cpu-isa/1`
  ([CPU-ISA-EVIDENCE.md](hardware/CPU-ISA-EVIDENCE.md)), а не вгаду╓ться.

## Що беремо: три служби зам╕сть об╕цянок

`wsm/systems/performance.scm` п╕дключа╓ться до `desktop.scm` ╕ дода╓:

| Служба | Що зменшу╓ | Чому саме вона |
| --- | --- | --- |
| `zram-device-service-type` (zstd, 4G) | затримку при нестач╕ пам'ят╕ | без zram ядро вит╕сня╓ стор╕нки на диск, ╕ затримка зроста╓ в десятки раз╕в |
| `earlyoom-service-type` | час повного зависання | штатний OOM killer прокида╓ться зап╕зно; earlyoom прибира╓ найб╕льшого споживача ран╕ше |
| `fstrim-service-type` | деградац╕ю запису на SSD | не прискорю╓, але без нього швидк╕сть запису пада╓ з часом |

Це не "прискорювач". Кожна служба прибира╓ конкретну затримку, яку користувач
в╕дчува╓ щодня, ╕ кожну можна вим╕ряти окремо.

## Що св╕домо не беремо

- **Глобальн╕ `-O3` / `-march=native`** - нев╕дтворюван╕сть ╕ пад╕ння на ╕ншому зал╕з╕.
- **PGO для вс╕╓╖ системи** - лама╓ в╕дтворюван╕сть, якщо проф╕ль не заф╕ксований; для окремих пакет╕в - можливо, але це р╕шення пакувальника, а не дистрибутива.
- **`mitigations=off`** - це не "швидше", це "безпека вимкнена". Такого прапорця в проф╕лях не буде.
- **`swupd`, bundles, autospec** - другий пакетний менеджер (ADR 0004).
- **Твердження "найшвидший"** - без вим╕рювань це маркетинг. Clear Linux м╕г соб╕ це дозволити, маючи Phoronix-бенчмарки щотижня; WSM не ма╓.

## Статус вим╕рювань

Колишн╕й `scripts/measure_baseline.py` та пакет `wsm_perf/` видален╕.
Активного FPC benchmark collector зараз нема╓. Не запускати стар╕ Python команди,
не створювати synthetic baseline ╕ не переносити ╖хн╕ результати в новий формат.

Нативний hardware report збира╓ `tools/pascal/wsm_hwcheck.pas`, але в╕н не ╓
зам╕ною benchmark harness ╕ не вим╕рю╓ boot/service-manager performance.
Новий baseline потребуватиме FPC implementation, явно визначених повтор╕в,
median/p90/MAD, джерела режиму виконання та exact raw artifacts.

### Read-only pressure observations

Producer tool version `0.3.0` дода╓ до кожного workload результат
`system_pressure`. П╕сля warm-up ╕ безпосередньо перед/п╕сля п'яти чи б╕льше
вим╕ряних повтор╕в harness зчиту╓:

- **PSI** з `/proc/pressure/{cpu,memory,io}`: наявн╕ рядки `some/full`,
  середн╕ `avg10/avg60/avg300` та дельту cumulative `total` у м╕кросекундах.
  Рядок `full` може бути в╕дсутн╕м у деяких kernel versions; parser не вимага╓
  його для `cpu`. Семантика та одиниц╕ описан╕ в
  [Linux PSI documentation](https://docs.kernel.org/accounting/psi.html).
- **zram** з `/sys/block/zramX`: активний compressor ╕ лише стан backing
  device (`none`, `configured` або `unknown`; шлях `/dev/...` не запису╓ться),
  `mm_stat` як сир╕ before/after поля (байтов╕ розм╕ри та page counters без
  сп╕льно╖ дельти), `io_stat` як л╕чильники под╕й, а `bd_stat` як л╕чильники
  обсяг╕в у блоках по 4 KiB з дельтою. Поля в╕дпов╕дають
  [оф╕ц╕йн╕й документац╕╖ Linux zram](https://docs.kernel.org/admin-guide/blockdev/zram.html).
  Стар╕ша верс╕я ядра з неповним `mm_stat`, в╕дсутн╕й пристр╕й або reset
  counters лишають доказ `partial/unknown`, не перетворюються на нуль.

PSI й zram - **system-wide** джерела: вони включають активн╕сть ╕нших процес╕в
╕ описують ╕нтервал workload, але не доводять причинний зв'язок ╕з конкретним
процесом. ╥х використову╓мо як контекст ╕ для виявлення корельованого pressure,
не як regression threshold та не як автоматичний д╕агноз. Для ╕нтерпретац╕╖
абсолютних дельт кожен workload також запису╓ `sample_window_seconds` -
тривал╕сть сер╕╖ вим╕ряних повтор╕в. Читання telemetry в╕дбува╓ться поза timed
region, не зм╕ню╓ сам╕ workload timings ╕ не пише до procfs/sysfs. Це
викону╓ться лише п╕д час явного запуску benchmark, н╕коли в hardware preflight.

Артефакти tool version `0.2.0` мають virtualization provenance, але ще не
м╕стять `system_pressure`; в╕дсутн╕сть цих пол╕в у старому результат╕ означа╓
`unknown`, а не нульовий тиск. zswap лиша╓ться окремим opt-in експериментом:
в╕н обм╕ню╓ CPU cycles на можливе зменшення swap I/O, а не ╓ автоматично
кращою зам╕ною zram ([Linux zswap documentation](https://www.kernel.org/doc/html/latest/admin-guide/mm/zswap.html)).
Жодних зм╕н compressor, розм╕ру zram, swappiness, zswap, governor чи power
limits ця telemetry не викону╓.

**Шум визнача╓ться, а не прихову╓ться.** Прог╕н вважа╓ться шумним, якщо MAD або
в╕дхилення p90 перевищу╓ 5% мед╕ани. MAD сам по соб╕ не ловить одинака серед
однакових значень, тому перев╕ряються обидв╕ м╕ри.

Перший живий прог╕н у середовищ╕ розробки це й показав: три навантаження чист╕,
два - н╕, ╕ артефакт прямо це сказав зам╕сть того, щоб видати середн╓.

### Правило, яке з'явилося п╕сля першого прогону

Навантаження, яке трива╓ к╕лька м╕л╕секунд, м╕ря╓ таймер, а не машину. Перша
верс╕я мала 8 MiB для пам'ят╕ й 4 MiB для запису - ╕ дала розкид 716% та 27%
в╕дпов╕дно. Ус╕ навантаження в╕дкал╕бровано так, щоб тривати десят╕ секунди.

### Boot/service-manager observations

Колишн╕й `scripts/collect_boot_profile.py` видалений. У поточн╕й FPC-л╕н╕╖
нема╓ boot-profile collector-а, тому systemd/Shepherd тайм╕нги, critical path
та boot readiness залишаються **не вим╕ряними**. Не виводити готовн╕сть робочого
столу з часу старту PID 1 або з наявност╕ service definitions.

## GPU-докази GP107: посилання, а не коп╕я

Канон╕чний ф╕зичний GPU-harness ╕ його сир╕ артефакти живуть у
[juv4uk/gp107-nvidia-re](https://github.com/juv4uk/gp107-nvidia-re); тут ╖х не
дублю╓мо. Цей розд╕л лише ф╕ксу╓, що саме з тих доказ╕в WSM ма╓ право цитувати,
╕ з якими межами.

**Джерело:** `gp107-nvidia-re@62a1296` (28.11.2026), документи `docs/20`-`docs/22`.

| Поле | Значення |
| --- | --- |
| GPU | `0000:01:00.0`, `10de:1c82` - GP107, GeForce GTX 1050 Ti |
| Драйвер / ICD | NVIDIA `580.196.11`, `driverID=4`, `/usr/share/vulkan/icd.d/nvidia_icd.json` |
| Пам'ять | `HOST_VISIBLE\|HOST_COHERENT`, heap=1 |
| Повтори | 3 усп╕шн╕, кожен з╕ сво╖м manifest (`MANIFEST-OK files=11`) |
| Boot | пропр╕╓тарний за замовчуванням; в╕дкритий boot не використовувався |

**Прийнята HOST_VISIBLE baseline з docs/20 (мед╕ана трьох повтор╕в):**
4096 елемент╕в - 20 310 ns / 2,4201 GB/s; 1 Mi - 1 267 551 ns /
9,9269 GB/s; 8 Mi - 10 616 000 ns / 9,4822 GB/s. Матриця docs/21 м╕стить
108 runtime-proven NVIDIA points; найкращий вим╕ряний local_size - 128
для 1 Mi ╕ 32 для 8 Mi, на малих workloads пом╕тний submit overhead.

**Окремо: [GP107 docs/22](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/22-device-local-transfer-and-compute-phases.md) -
HISTORICAL / NOT ACCEPTED / EXPLORATORY.** Значення DEVICE_LOCAL
(~90,46 GB/s умовного compute traffic; повний staging->compute->readback
ланцюг ~52,39 ms проти ~42,58 ms для HOST_VISIBLE) отриман╕ первинним
б╕нарником **без явних Vulkan memory dependencies**
TRANSFER->COMPUTE->TRANSFER->HOST. ╥х залишено лише як ╕сторичне св╕дчення
повед╕нки того б╕нарника; correctness ╕ performance висновки не ╓ прийнятими
Vulkan-результатами й **не ╓ WSM baseline або п╕дтвердженою оптим╕зац╕йною
перевагою**. У джерело п╕зн╕ше додано barriers ╕ перев╕рку memoryTypeBits,
але статус залиша╓ться **CODE-UPDATED, PHYSICAL-RERUN-PENDING**: виправлений
б╕нарник ще не з╕браний ╕ не перев╕рений ф╕зичним повтором ╕з synchronization
validation. Не використовувати стар╕ числа для NVK A/B чи тверджень про
продуктивн╕сть VRAM/PCIe.

**Чого ц╕ числа не доводять - ╕ що з ними не можна робити:**

- це **не** сертиф╕кац╕я плати H170, не стан Guix/Linux-libre ╕ не доказ
  працездатност╕ NVK;
- це **не** ф╕зична пропускна здатн╕сть VRAM або PCIe: "умовний GB/s"
  раху╓ться з розм╕ру буфера й часу, а не з л╕чильник╕в пам'ят╕;
- пор╕вняння NVK <-> NVIDIA лиша╓ться **незавершеним**: для нього потр╕бен
  окремо схвалений власником reboot у в╕дкритий boot ╕ проходження gate
  [gp107 #18](https://github.com/juv4uk/gp107-nvidia-re/issues/18); доти статус
  NVK - `NOT_RUN`;
- з╕ставляти можна лише однаков╕ workloads, верс╕╖ harness, класи пам'ят╕,
  розм╕ри, к╕льк╕сть повтор╕в ╕ теплов╕ умови; ╕накше це не пор╕вняння.

Вим╕рян╕ й прийнят╕ факти тут обмежен╕ HOST_VISIBLE результатами docs/20-21.
docs/22 збережено окремо як неприйняте ╕сторичне спостереження; фраза про те,
що дв╕ коп╕╖ з'╖дають виграш staging, ╓ лише ╕нтерпретац╕╓ю того старого запуску,
а не прийнятим performance висновком. Будь-яке пояснення причинност╕ лиша╓ться
неперев╕реним.

## Як це м╕ряти дал╕

Задача [#151](https://github.com/juv4uk/wsm-desktop/issues/151) лиша╓ться в╕дкритою: потр╕бен baseline boot, service startup ╕ типовий workload, знятий на реальному зал╕з╕, з однаковими умовами. Доти будь-яке твердження про швидк╕сть - не твердження.

Пор╕внювати з Clear Linux **неможливо**: в╕н не оновлю╓ться з липня 2025, тож його числа не в╕дтворюван╕ на поточних ядрах. Пор╕внювати треба з поточними дистрибутивами.
