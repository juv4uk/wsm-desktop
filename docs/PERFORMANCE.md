# Швидкість: що беремо з Clear Linux, а що ні

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **ІСТОРИЧНИЙ ДОСЛІДНИЦЬКИЙ ДОКУМЕНТ.** Python benchmark/boot collectors вилучені 2026-12-16. Описані нижче старі команди й артефакти не є активними інструментами. Новий нативний benchmark harness ще не реалізований; не заявляти виміряні результати без нового FPC/Bazar-based collector та сирих даних.

- Статус: **частково реалізовано** (`wsm/systems/performance.scm`), не виміряно
- Задача: [#151](https://github.com/juv4uk/wsm-desktop/issues/151), батьківська [#147](https://github.com/juv4uk/wsm-desktop/issues/147)
- План поточного виправлення provenance: [virtualization evidence](superpowers/plans/2026-11-26-perf-virtualization-evidence.md)
- План пасивних вимірів: [PSI та zram observations](superpowers/plans/2026-11-26-perf-pressure-observations.md)
- План Guix-native повторного використання артефактів: [підписані derivations і substitutes](superpowers/plans/2026-11-26-guix-native-artifact-reuse.md)
- План boot-мірок: [read-only boot profile collector](superpowers/plans/2026-11-26-boot-profile-collector.md)
- Рішення: [ADR 0007](decisions/0007-clear-linux-principles.md)

## Головна різниця, яку варто зрозуміти

Clear Linux був швидким тому, що **перебудовував увесь світ** власним конвеєром
компіляторів: PGO, LTO, BOLT, агресивні прапорці, власні патчі. Це працює, коли в
тебе є Intel, build farm і команда компіляторів. У WSM немає ні першого, ні
другого, ні третього.

Копіювати `-O3 -march=native` для всієї системи означає зробити збірку
невідтворюваною й отримати дистрибутив, який падає на іншому залізі. Це прямо
суперечить принципу 4 проєкту.

## Що беремо: `--tune`

У Guix є чесніший механізм, ніж глобальні прапорці - **`--tune`**. Він оптимізує
лише пакети, позначені властивістю `tunable?`, збирає їх із `-march=<cpu>`,
**графтить** у граф залежностей (тож залежні не перебудовуються) і записує
перетворення так, що збірку можна повторити.

Ключове: він не жертвує відтворюваністю. З погляду Guix це просто інший, але
чітко визначений граф залежностей.

```sh
guix package --tune=x86-64-v3 -i blender
guix shell --tune eigen-benchmarks -- benchBlasGemm 240 240 240
```

Ціна, яку варто знати: для налаштованих пакетів **не запускаються тести** - build
farm може не мати цієї мікроархітектури. Тобто `--tune` - це опція для
користувача, а не для релізного образу.

Тому в WSM:

- **базовий образ збирається без `--tune`** - переносимість і тести важливіші;
- користувач, який хоче швидше на своєму залізі, ставить `--tune` сам, свідомо;
- рівень, який підтримує машина, визначається контрактом `wsm-cpu-isa/1`
  ([CPU-ISA-EVIDENCE.md](hardware/CPU-ISA-EVIDENCE.md)), а не вгадується.

## Що беремо: три служби замість обіцянок

`wsm/systems/performance.scm` підключається до `desktop.scm` і додає:

| Служба | Що зменшує | Чому саме вона |
| --- | --- | --- |
| `zram-device-service-type` (zstd, 4G) | затримку при нестачі пам'яті | без zram ядро витісняє сторінки на диск, і затримка зростає в десятки разів |
| `earlyoom-service-type` | час повного зависання | штатний OOM killer прокидається запізно; earlyoom прибирає найбільшого споживача раніше |
| `fstrim-service-type` | деградацію запису на SSD | не прискорює, але без нього швидкість запису падає з часом |

Це не "прискорювач". Кожна служба прибирає конкретну затримку, яку користувач
відчуває щодня, і кожну можна виміряти окремо.

## Що свідомо не беремо

- **Глобальні `-O3` / `-march=native`** - невідтворюваність і падіння на іншому залізі.
- **PGO для всієї системи** - ламає відтворюваність, якщо профіль не зафіксований; для окремих пакетів - можливо, але це рішення пакувальника, а не дистрибутива.
- **`mitigations=off`** - це не "швидше", це "безпека вимкнена". Такого прапорця в профілях не буде.
- **`swupd`, bundles, autospec** - другий пакетний менеджер (ADR 0004).
- **Твердження "найшвидший"** - без вимірювань це маркетинг. Clear Linux міг собі це дозволити, маючи Phoronix-бенчмарки щотижня; WSM не має.

## Статус вимірювань

Колишній `scripts/measure_baseline.py` та пакет `wsm_perf/` видалені.
Активного FPC benchmark collector зараз немає. Не запускати старі Python команди,
не створювати synthetic baseline і не переносити їхні результати в новий формат.

Нативний hardware report збирає `tools/pascal/wsm_hwcheck.pas`, але він не є
заміною benchmark harness і не вимірює boot/service-manager performance.
Новий baseline потребуватиме FPC implementation, явно визначених повторів,
median/p90/MAD, джерела режиму виконання та exact raw artifacts.

### Read-only pressure observations

Producer tool version `0.3.0` додає до кожного workload результат
`system_pressure`. Після warm-up і безпосередньо перед/після п'яти чи більше
виміряних повторів harness зчитує:

- **PSI** з `/proc/pressure/{cpu,memory,io}`: наявні рядки `some/full`,
  середні `avg10/avg60/avg300` та дельту cumulative `total` у мікросекундах.
  Рядок `full` може бути відсутнім у деяких kernel versions; parser не вимагає
  його для `cpu`. Семантика та одиниці описані в
  [Linux PSI documentation](https://docs.kernel.org/accounting/psi.html).
- **zram** з `/sys/block/zramX`: активний compressor і лише стан backing
  device (`none`, `configured` або `unknown`; шлях `/dev/...` не записується),
  `mm_stat` як сирі before/after поля (байтові розміри та page counters без
  спільної дельти), `io_stat` як лічильники подій, а `bd_stat` як лічильники
  обсягів у блоках по 4 KiB з дельтою. Поля відповідають
  [офіційній документації Linux zram](https://docs.kernel.org/admin-guide/blockdev/zram.html).
  Старіша версія ядра з неповним `mm_stat`, відсутній пристрій або reset
  counters лишають доказ `partial/unknown`, не перетворюються на нуль.

PSI й zram - **system-wide** джерела: вони включають активність інших процесів
і описують інтервал workload, але не доводять причинний зв'язок із конкретним
процесом. Їх використовуємо як контекст і для виявлення корельованого pressure,
не як regression threshold та не як автоматичний діагноз. Для інтерпретації
абсолютних дельт кожен workload також записує `sample_window_seconds` -
тривалість серії виміряних повторів. Читання telemetry відбувається поза timed
region, не змінює самі workload timings і не пише до procfs/sysfs. Це
виконується лише під час явного запуску benchmark, ніколи в hardware preflight.

Артефакти tool version `0.2.0` мають virtualization provenance, але ще не
містять `system_pressure`; відсутність цих полів у старому результаті означає
`unknown`, а не нульовий тиск. zswap лишається окремим opt-in експериментом:
він обмінює CPU cycles на можливе зменшення swap I/O, а не є автоматично
кращою заміною zram ([Linux zswap documentation](https://www.kernel.org/doc/html/latest/admin-guide/mm/zswap.html)).
Жодних змін compressor, розміру zram, swappiness, zswap, governor чи power
limits ця telemetry не виконує.

**Шум визначається, а не приховується.** Прогін вважається шумним, якщо MAD або
відхилення p90 перевищує 5% медіани. MAD сам по собі не ловить одинака серед
однакових значень, тому перевіряються обидві міри.

Перший живий прогін у середовищі розробки це й показав: три навантаження чисті,
два - ні, і артефакт прямо це сказав замість того, щоб видати середнє.

### Правило, яке з'явилося після першого прогону

Навантаження, яке триває кілька мілісекунд, міряє таймер, а не машину. Перша
версія мала 8 MiB для пам'яті й 4 MiB для запису - і дала розкид 716% та 27%
відповідно. Усі навантаження відкалібровано так, щоб тривати десяті секунди.

### Boot/service-manager observations

Колишній `scripts/collect_boot_profile.py` видалений. У поточній FPC-лінії
немає boot-profile collector-а, тому systemd/Shepherd таймінги, critical path
та boot readiness залишаються **не виміряними**. Не виводити готовність робочого
столу з часу старту PID 1 або з наявності service definitions.

## GPU-докази GP107: посилання, а не копія

Канонічний фізичний GPU-harness і його сирі артефакти живуть у
[juv4uk/gp107-nvidia-re](https://github.com/juv4uk/gp107-nvidia-re); тут їх не
дублюємо. Цей розділ лише фіксує, що саме з тих доказів WSM має право цитувати,
і з якими межами.

**Джерело:** `gp107-nvidia-re@62a1296` (28.11.2026), документи `docs/20`-`docs/22`.

| Поле | Значення |
| --- | --- |
| GPU | `0000:01:00.0`, `10de:1c82` - GP107, GeForce GTX 1050 Ti |
| Драйвер / ICD | NVIDIA `580.196.11`, `driverID=4`, `/usr/share/vulkan/icd.d/nvidia_icd.json` |
| Пам'ять | `HOST_VISIBLE\|HOST_COHERENT`, heap=1 |
| Повтори | 3 успішні, кожен зі своїм manifest (`MANIFEST-OK files=11`) |
| Boot | пропрієтарний за замовчуванням; відкритий boot не використовувався |

**Прийнята HOST_VISIBLE baseline з docs/20 (медіана трьох повторів):**
4096 елементів - 20 310 ns / 2,4201 GB/s; 1 Mi - 1 267 551 ns /
9,9269 GB/s; 8 Mi - 10 616 000 ns / 9,4822 GB/s. Матриця docs/21 містить
108 runtime-proven NVIDIA points; найкращий виміряний local_size - 128
для 1 Mi і 32 для 8 Mi, на малих workloads помітний submit overhead.

**Окремо: [GP107 docs/22](https://github.com/juv4uk/gp107-nvidia-re/blob/62a129608b57ca3d6cde1ca6d9beda0ba03130c5/docs/22-device-local-transfer-and-compute-phases.md) -
HISTORICAL / NOT ACCEPTED / EXPLORATORY.** Значення DEVICE_LOCAL
(~90,46 GB/s умовного compute traffic; повний staging->compute->readback
ланцюг ~52,39 ms проти ~42,58 ms для HOST_VISIBLE) отримані первинним
бінарником **без явних Vulkan memory dependencies**
TRANSFER->COMPUTE->TRANSFER->HOST. Їх залишено лише як історичне свідчення
поведінки того бінарника; correctness і performance висновки не є прийнятими
Vulkan-результатами й **не є WSM baseline або підтвердженою оптимізаційною
перевагою**. У джерело пізніше додано barriers і перевірку memoryTypeBits,
але статус залишається **CODE-UPDATED, PHYSICAL-RERUN-PENDING**: виправлений
бінарник ще не зібраний і не перевірений фізичним повтором із synchronization
validation. Не використовувати старі числа для NVK A/B чи тверджень про
продуктивність VRAM/PCIe.

**Чого ці числа не доводять - і що з ними не можна робити:**

- це **не** сертифікація плати H170, не стан Guix/Linux-libre і не доказ
  працездатності NVK;
- це **не** фізична пропускна здатність VRAM або PCIe: "умовний GB/s"
  рахується з розміру буфера й часу, а не з лічильників пам'яті;
- порівняння NVK <-> NVIDIA лишається **незавершеним**: для нього потрібен
  окремо схвалений власником reboot у відкритий boot і проходження gate
  [gp107 #18](https://github.com/juv4uk/gp107-nvidia-re/issues/18); доти статус
  NVK - `NOT_RUN`;
- зіставляти можна лише однакові workloads, версії harness, класи пам'яті,
  розміри, кількість повторів і теплові умови; інакше це не порівняння.

Виміряні й прийняті факти тут обмежені HOST_VISIBLE результатами docs/20-21.
docs/22 збережено окремо як неприйняте історичне спостереження; фраза про те,
що дві копії з'їдають виграш staging, є лише інтерпретацією того старого запуску,
а не прийнятим performance висновком. Будь-яке пояснення причинності лишається
неперевіреним.

## Як це міряти далі

Задача [#151](https://github.com/juv4uk/wsm-desktop/issues/151) лишається відкритою: потрібен baseline boot, service startup і типовий workload, знятий на реальному залізі, з однаковими умовами. Доти будь-яке твердження про швидкість - не твердження.

Порівнювати з Clear Linux **неможливо**: він не оновлюється з липня 2025, тож його числа не відтворювані на поточних ядрах. Порівнювати треба з поточними дистрибутивами.
