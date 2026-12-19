# Експериментальне ядро 6.18.67-wsm для H170 на Kali

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **експериментальна зб╕рка; завантаження, NVIDIA ╕ CUDA перев╕рено на машин╕ власника 2026-12-12**
- Дата: 2026-12-12
- Артефакт: [рел╕з `kernel-6.18.67-wsm`](https://github.com/juv4uk/wsm-desktop/releases/tag/kernel-6.18.67-wsm)
- Канон╕чна документац╕я артефакта: `README.md` ╕ `BUILD-INFO.txt` у рел╕з╕

## Межа

Це **не** ядро WSM Desktop ╕ **не** частина Guix-системи. Воно не зам╕ню╓
`linux-wsm-gp107-7.3.5` з Compatibility-проф╕лю, не входить до WSM-каналу,
release lock чи ISO ╕ не зм╕ню╓ `systems/`, `drivers/` або verdicts
Hardware-проф╕л╕в. Це Debian-пакети для поточно╖ Kali-машини власника.

`CONFIG_X86_NATIVE_CPU=y` (`-march=native`) - св╕домий виняток для одного
в╕домого зал╕за. В╕н суперечить
[пол╕тиц╕ CPU-оптим╕зац╕й](../performance/CPU-OPTIMIZATION-POLICY.md), яка
забороня╓ глобальний `-march=native` для рел╕зних артефакт╕в WSM. Ц╕ пакети не
можна використовувати як переносимий baseline: на CPU без в╕дпов╕дних
╕нструкц╕й ядро може не завантажитися.

## Факти

| Поле | Значення |
| --- | --- |
| База | upstream Linux `6.18.67` без патч╕в |
| Конф╕г | `/boot/config-7.2.15+kali-amd64`, `olddefconfig` |
| Зм╕ни конф╕гу | `LOCALVERSION="-wsm"`, `X86_NATIVE_CPU=y`, `DEBUG_INFO_NONE=y`, BTF вимкнено |
| Пакети | `linux-image-6.18.67-wsm`, `linux-headers-6.18.67-wsm` |
| Комп╕лятор | GCC 16.2.0, GNU Make 4.4.1 |
| Зб╕рка | `make -j4 bindeb-pkg`, 1 год 12 хв, `rc=0`, 0 помилок, 0 попереджень |
| NVIDIA | DKMS `580.196.11` з╕брано для `6.18.67-wsm` |
| GRUB | запис `Linux 6.18.67-wsm` створено; default лишився `7.2.15+kali-amd64` |
| Завантаження | `6.18.67-wsm`, 2026-12-12, `systemctl --failed` порожн╕й |

## Докази

| Твердження | Стан |
| --- | --- |
| Джерело завантажене, SHA-256 зв╕рено | так |
| Пакети з╕бран╕ й встановлен╕ | так |
| DKMS-модуль NVIDIA з╕брано, vermagic зб╕га╓ться | так |
| Завантаження в `6.18.67-wsm` | так, 2026-12-12, 0 failed units |
| `nvidia-smi` ╕ CUDA-тест на новому ядр╕ | так: `580.196.11`, `cuda-test` rc=0 |
| Стаб╕льн╕сть, suspend/resume, ╕гри | не перев╕рено |

Машину перезавантажено в `6.18.67-wsm` 2026-12-12. `uname -r` да╓
`6.18.67-wsm` (`#2 SMP PREEMPT_DYNAMIC`), `nvidia-smi` бачить GTX 1050 Ti з
драйвером `580.196.11`, `cuda-test` завершився з `rc=0`, `systemctl --failed`
порожн╕й. У `journalctl -k -b -p err` лишилися лише сторонн╕ записи: ABRT
генератора `systemd-sslh` ╕ повторна ре╓страц╕я `pcspkr`.

## Бенчмарки

Для пор╕вняння з╕ стоковим ядром додано в╕дтворюваний наб╕р
[`tools/kernel-bench`](../../tools/kernel-bench/README.md): `sysbench`, `perf
bench`, `openssl speed`, `fio` на btrfs-корен╕, `stress-ng --fork` ╕ CUDA
H2D/D2H/D2D/VADD. Baseline стокового `7.2.15+kali-amd64` знято 2026-12-12 при
governor `performance`; мед╕ани й окрем╕ вим╕ри лежать у
`tools/kernel-bench/results/2026-12-12-stock-7.2.15/`.

| Тест | 7.2.15 | 6.18.67-wsm (r1 / r2) | Delta |
| --- | ---: | ---: | ---: |
| sysbench cpu 4T, events/s | 1523.1 | 1524.5 / 1539.0 | шум |
| sysbench threads 4T, events/s | 2806.4 | 2614.9 / 2650.1 | -6.5% |
| perf epoll wait, ops/s | 77 637 | 64 376 / 64 031 | -17.5% |
| perf syscall, ops/s | 1 021 388 | 1 030 778 / 1 021 260 | шум |
| perf futex hash, ops/s | 855 090 | 851 148 / 844 594 | шум |
| openssl sha256, MB/s | 415.3 | 417.5 / 412.1 | шум |
| openssl chacha20, MB/s | 1929.9 | 1863.8 / 1868.2 | -3.3% |
| fio seq write, MB/s | 244.5 | 227.1 / 226.9 | -7.1% |
| fio 4k rand read, MB/s | 308.2 | 325.7 / 320.9 | +5% |
| stress-ng fork, forks/s | 7379.4 | 7234.6 / 5253.4 | шум |
| CUDA H2D / D2H, GB/s | 10.31 / 9.88 | 12.9 / 12.4, 12.2 / 11.9 | +20-25% |
| CUDA D2D, GB/s | 45.61 | 43.75 / 45.41 | шум |

Два прогони `6.18.67-wsm` (438 с ╕ 436 с) повторюють `epoll`, `threads`,
`fio seq write` ╕ CUDA H2D/D2H, тому це не одноразовий шум. `stress-ng --fork`
м╕ж прогонами стриба╓ на +/-27% ╕ для висновк╕в не використову╓ться. Повн╕
зразки й згенерована таблиця - у
[`tools/kernel-bench/results`](../../tools/kernel-bench/results/2026-12-12-comparison-6.18-vs-stock.md).

Пор╕внювати можна лише прогони з однаковим governor: на ц╕й машин╕
`powersave` проти `performance` да╓ до +44% на 4 потоках.

## Чому це не доказ для WSM

- Один прог╕н на одн╕й машин╕ без ╕нтерл╕в╕нгу: числа описують цей H170, а не WSM-baseline.
- Нема╓ native Linux `wsm-hwcheck` report для H170 ╕ функц╕ональних тест╕в.
- Це upstream 6.18.67, а не Kali 7.2.15: Kali-специф╕чних патч╕в нема╓.
- `-march=native` прив'язу╓ артефакт до Skylake.
- Нема╓ Secure Boot-п╕дпису; `MODULE_SIG_FORCE` не вв╕мкнено.
- Статуси `runtime_binding`, firmware presence, KMS/display ╕
  `functional_validation` у H170-проф╕лях лишаються без зм╕н.

## В╕дтворення, встановлення, в╕дкат

Канон╕чн╕ команди, хеш╕, склад asset-╕в ╕ порядок в╕дкату наведен╕ в
`README.md` та `BUILD-INFO.txt` рел╕зу. Тут вони навмисно не дублюються, щоб не
тримати другу коп╕ю ╕нструкц╕й.

## Пов'язан╕ документи

- [Дов╕дка про зал╕зо H170](OWNER-HARDWARE-REFERENCE.md)
- [Пол╕тика CPU-оптим╕зац╕й](../performance/CPU-OPTIMIZATION-POLICY.md)
- [Матриця firmware та microcode H170](H170-FIRMWARE-MATRIX.md)
