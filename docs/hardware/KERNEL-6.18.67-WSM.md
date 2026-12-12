# Експериментальне ядро 6.18.67-wsm для H170 на Kali

<!-- SPDX-License-Identifier: LicenseRef-Volnist -->

- Статус: **експериментальна збірка; встановлено, завантаження не перевірено**
- Дата: 2026-12-12
- Артефакт: [реліз `kernel-6.18.67-wsm`](https://github.com/juv4uk/wsm-desktop/releases/tag/kernel-6.18.67-wsm)
- Канонічна документація артефакта: `README.md` і `BUILD-INFO.txt` у релізі

## Межа

Це **не** ядро WSM Desktop і **не** частина Guix-системи. Воно не замінює
`linux-wsm-gp107-7.3.5` з Compatibility-профілю, не входить до WSM-каналу,
release lock чи ISO і не змінює `systems/`, `drivers/` або verdicts
Hardware-профілів. Це Debian-пакети для поточної Kali-машини власника.

`CONFIG_X86_NATIVE_CPU=y` (`-march=native`) — свідомий виняток для одного
відомого заліза. Він суперечить
[політиці CPU-оптимізацій](../performance/CPU-OPTIMIZATION-POLICY.md), яка
забороняє глобальний `-march=native` для релізних артефактів WSM. Ці пакети не
можна використовувати як переносимий baseline: на CPU без відповідних
інструкцій ядро може не завантажитися.

## Факти

| Поле | Значення |
| --- | --- |
| База | upstream Linux `6.18.67` без патчів |
| Конфіг | `/boot/config-7.2.15+kali-amd64`, `olddefconfig` |
| Зміни конфігу | `LOCALVERSION="-wsm"`, `X86_NATIVE_CPU=y`, `DEBUG_INFO_NONE=y`, BTF вимкнено |
| Пакети | `linux-image-6.18.67-wsm`, `linux-headers-6.18.67-wsm` |
| Компілятор | GCC 16.2.0, GNU Make 4.4.1 |
| Збірка | `make -j4 bindeb-pkg`, 1 год 12 хв, `rc=0`, 0 помилок, 0 попереджень |
| NVIDIA | DKMS `580.196.11` зібрано для `6.18.67-wsm` |
| GRUB | запис `Linux 6.18.67-wsm` створено; default лишився `7.2.15+kali-amd64` |

## Докази

| Твердження | Стан |
| --- | --- |
| Джерело завантажене, SHA-256 звірено | так |
| Пакети зібрані й встановлені | так |
| DKMS-модуль NVIDIA зібрано, vermagic збігається | так |
| Завантаження в `6.18.67-wsm` | **не перевірено** |
| `nvidia-smi` і CUDA-тест на новому ядрі | **не перевірено** |
| Стабільність, suspend/resume, ігри | **не перевірено** |

На момент публікації машина працює на штатному Kali-ядрі `7.2.15`. Твердження
«працює» немає: потрібен reboot і факти з `uname -r`, `nvidia-smi` та
CUDA-тесту.

## Бенчмарки

Для порівняння зі стоковим ядром додано відтворюваний набір
[`tools/kernel-bench`](../../tools/kernel-bench/README.md): `sysbench`, `perf
bench`, `openssl speed`, `fio` на btrfs-корені, `stress-ng --fork` і CUDA
H2D/D2H/D2D/VADD. Baseline стокового `7.2.15+kali-amd64` знято 2026-12-12 при
governor `performance`; медіани й сирі зразки лежать у
`tools/kernel-bench/results/2026-12-12-stock-7.2.15/`.

| Тест | Стокове 7.2.15 | 6.18.67-wsm |
| --- | ---: | --- |
| sysbench cpu 4T, events/s | 1523.1 | ще не знято |
| perf syscall, ops/s | 1 021 388 | ще не знято |
| perf futex hash, ops/s | 855 090 | ще не знято |
| openssl sha256, MB/s | 415.3 | ще не знято |
| fio 4k rand read, MB/s | 308.2 | ще не знято |
| stress-ng fork, forks/s | 7379.4 | ще не знято |
| CUDA H2D / D2D, GB/s | 10.31 / 45.61 | ще не знято |

Прогін на `6.18.67-wsm` виконується після завантаження в нього. Порівнювати
можна лише прогони з однаковим governor: на цій машині `powersave` проти
`performance` дає до +44% на 4 потоках.

## Чому це не доказ для WSM

- Завантаження не виконано, тому немає навіть baseline «ядро стартує».
- Немає native Linux `wsm-hwcheck` report для H170 і функціональних тестів.
- Це upstream 6.18.67, а не Kali 7.2.15: Kali-специфічних патчів немає.
- `-march=native` прив'язує артефакт до Skylake.
- Немає Secure Boot-підпису; `MODULE_SIG_FORCE` не ввімкнено.
- Статуси `runtime_binding`, firmware presence, KMS/display і
  `functional_validation` у H170-профілях лишаються без змін.

## Відтворення, встановлення, відкат

Канонічні команди, хеші, склад asset-ів і порядок відкату наведені в
`README.md` та `BUILD-INFO.txt` релізу. Тут вони навмисно не дублюються, щоб не
тримати другу копію інструкцій.

## Пов'язані документи

- [Довідка про залізо H170](OWNER-HARDWARE-REFERENCE.md)
- [Політика CPU-оптимізацій](../performance/CPU-OPTIMIZATION-POLICY.md)
- [Матриця firmware та microcode H170](H170-FIRMWARE-MATRIX.md)
