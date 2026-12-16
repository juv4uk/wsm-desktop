# Експериментальне ядро 6.18.67-wsm для H170 на Kali

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **експериментальна збірка; завантаження, NVIDIA і CUDA перевірено на машині власника 2026-12-12**
- Дата: 2026-12-12
- Артефакт: [реліз `kernel-6.18.67-wsm`](https://github.com/juv4uk/wsm-desktop/releases/tag/kernel-6.18.67-wsm)
- Канонічна документація артефакта: `README.md` і `BUILD-INFO.txt` у релізі

## Межа

Це **не** ядро VOLNOSTI і **не** частина основного профілю VOLNOSTI. Воно не замінює
`linux-wsm-gp107-7.3.5` з Compatibility-профілю, не входить до каналу VOLNOSTI,
release lock чи ISO і не змінює `systems/`, `drivers/` або verdicts
Hardware-профілів. Це Debian-пакети для поточної Kali-машини власника.

`CONFIG_X86_NATIVE_CPU=y` (`-march=native`) — свідомий виняток для одного
відомого заліза. Він суперечить
[політиці CPU-оптимізацій](../performance/CPU-OPTIMIZATION-POLICY.md), яка
забороняє глобальний `-march=native` для релізних артефактів VOLNOSTI. Ці пакети не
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
| Завантаження | `6.18.67-wsm`, 2026-12-12, `systemctl --failed` порожній |

## Докази

| Твердження | Стан |
| --- | --- |
| Джерело завантажене, SHA-256 звірено | так |
| Пакети зібрані й встановлені | так |
| DKMS-модуль NVIDIA зібрано, vermagic збігається | так |
| Завантаження в `6.18.67-wsm` | так, 2026-12-12, 0 failed units |
| `nvidia-smi` і CUDA-тест на новому ядрі | так: `580.196.11`, `cuda-test` rc=0 |
| Стабільність, suspend/resume, ігри | не перевірено |

Машину перезавантажено в `6.18.67-wsm` 2026-12-12. `uname -r` дає
`6.18.67-wsm` (`#2 SMP PREEMPT_DYNAMIC`), `nvidia-smi` бачить GTX 1050 Ti з
драйвером `580.196.11`, `cuda-test` завершився з `rc=0`, `systemctl --failed`
порожній. У `journalctl -k -b -p err` лишилися лише сторонні записи: ABRT
генератора `systemd-sslh` і повторна реєстрація `pcspkr`.

## Бенчмарки

Для порівняння зі стоковим ядром додано відтворюваний набір
[`tools/kernel-bench`](../../tools/kernel-bench/README.md): `sysbench`, `perf
bench`, `openssl speed`, `fio` на btrfs-корені, `stress-ng --fork` і CUDA
H2D/D2H/D2D/VADD. Baseline стокового `7.2.15+kali-amd64` знято 2026-12-12 при
governor `performance`; медіани й окремі виміри лежать у
`tools/kernel-bench/results/2026-12-12-stock-7.2.15/`.

| Тест | 7.2.15 | 6.18.67-wsm (r1 / r2) | Δ |
| --- | ---: | ---: | ---: |
| sysbench cpu 4T, events/s | 1523.1 | 1524.5 / 1539.0 | шум |
| sysbench threads 4T, events/s | 2806.4 | 2614.9 / 2650.1 | −6.5% |
| perf epoll wait, ops/s | 77 637 | 64 376 / 64 031 | −17.5% |
| perf syscall, ops/s | 1 021 388 | 1 030 778 / 1 021 260 | шум |
| perf futex hash, ops/s | 855 090 | 851 148 / 844 594 | шум |
| openssl sha256, MB/s | 415.3 | 417.5 / 412.1 | шум |
| openssl chacha20, MB/s | 1929.9 | 1863.8 / 1868.2 | −3.3% |
| fio seq write, MB/s | 244.5 | 227.1 / 226.9 | −7.1% |
| fio 4k rand read, MB/s | 308.2 | 325.7 / 320.9 | +5% |
| stress-ng fork, forks/s | 7379.4 | 7234.6 / 5253.4 | шум |
| CUDA H2D / D2H, GB/s | 10.31 / 9.88 | 12.9 / 12.4, 12.2 / 11.9 | +20–25% |
| CUDA D2D, GB/s | 45.61 | 43.75 / 45.41 | шум |

Два прогони `6.18.67-wsm` (438 с і 436 с) повторюють `epoll`, `threads`,
`fio seq write` і CUDA H2D/D2H, тому це не одноразовий шум. `stress-ng --fork`
між прогонами стрибає на ±27% і для висновків не використовується. Повні
зразки й згенерована таблиця — у
[`tools/kernel-bench/results`](../../tools/kernel-bench/results/2026-12-12-comparison-6.18-vs-stock.md).

Порівнювати можна лише прогони з однаковим governor: на цій машині
`powersave` проти `performance` дає до +44% на 4 потоках.

## Чому це не доказ для VOLNOSTI

- Один прогін на одній машині без інтерлівінгу: числа описують цей H170, а не baseline VOLNOSTI.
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
