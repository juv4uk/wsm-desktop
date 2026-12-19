<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

# Бенчмарки ядра для H170 / i5-6400 / GTX 1050 Ti

- Статус: **робочий ╕нструмент; baseline 7.2.15 ╕ два прогони 6.18.67-wsm знято**
- Дата прогон╕в: 2026-12-12
- Зал╕зо: Gigabyte GA-H170-Gaming 3, Intel Core i5-6400, 16 GiB DDR4,
  NVIDIA GeForce GTX 1050 Ti (GP107, `sm_61`), Samsung SSD 850 EVO 120 GB
- Baseline: Kali `7.2.15+kali-amd64`, governor `performance`

## Нав╕що

В╕дтворюване A/B-пор╕вняння стокового Kali-ядра з експериментальною зб╕ркою
[`6.18.67-wsm`](../../docs/hardware/KERNEL-6.18.67-WSM.md). Усе - userspace,
без мереж╕ й без модул╕в ядра, тому один ╕ той самий наб╕р працю╓ на обох
ядрах.

## Файли

| Файл | Призначення |
| --- | --- |
| `bench.py` | прог╕н набору, пише `results/<label>-<UTC>/` |
| `compare.py` | таблиця двох прогон╕в ╕ вердикт `faster`/`slower`/`noise` |
| `cuda-bw.cu` | H2D/D2H/D2D/vector-add на pinned-пам'ят╕ |
| `results/` | `summary.json` ╕ `summary.tsv`; `meta.txt` та `raw/` не ком╕тяться |

`bench.py` бере теку результат╕в з╕ свого розташування; ╕ншу можна задати
через `KERNEL_BENCH_DIR`.

## Запуск

```bash
cd tools/kernel-bench
python3 bench.py --ask-sudo --label stock-7.2.15
# перезавантажитися в 6.18.67-wsm
python3 bench.py --ask-sudo --label 6.18.67-wsm
python3 compare.py results/<stock-dir> results/<new-dir> --md comparison.md
```

`--ask-sudo` потр╕бен лише для перемикання governor на `performance` ╕ назад:
пароль чита╓ться через `getpass` ╕ не збер╕га╓ться. Наприк╕нц╕ скрипт друку╓
`governor restored: True`. На машин╕ без TTY пароль переда╓ться через
`WSM_BENCH_PASSWORD`.

**Не пор╕внюйте прог╕н у `powersave` з прогоном у `performance`.** На ц╕й
машин╕ лише governor да╓ до +44% на 4 потоках ╕ до +27% на memcpy.

## Що вим╕рю╓ться

- `sysbench cpu` 1 ╕ 4 потоки - ц╕лочисельна швидк╕сть.
- `sysbench threads` 4 потоки - планувальник ╕ передача м'ютекса.
- `sysbench memory`, блоки 1 MiB, 4 потоки - cache-resident memcpy, **не**
  пропускна здатн╕сть DRAM.
- `perf bench sched messaging` (процеси й потоки, 2 групи x 5000 цикл╕в) -
  латентн╕сть пробуджень та IPC.
- `perf bench syscall basic` - варт╕сть `getppid()`.
- `perf bench futex hash`, `perf bench epoll wait`, 4 потоки.
- `openssl speed` sha256 / aes-256-gcm / chacha20-poly1305 - криптодрайвери
  ядра й детекц╕я CPU-ф╕ч (`-march=native` ма╓ проявитися саме тут).
- `fio` на btrfs-корен╕: seq 1 MiB ╕ rand 4 KiB, O_DIRECT, 15 с на зразок.
- `stress-ng --fork 4` - fork/exit.
- CUDA: буфери 256 MiB, 5 ╕терац╕й, pinned host memory; додатково
  `~/cuda-test` як smoke-тест.

Кожен тест повторю╓ться 2-3 рази; `summary.json` збер╕га╓ вс╕ зразки, мед╕ану,
min ╕ max. `compare.py` вважа╓ зм╕ну реальною, лише якщо вона б╕льша за 3% ╕ за
сум╕сний розкид min-max, тому шум не потрапля╓ у вердикт.

## Baseline: 7.2.15+kali-amd64

| Тест | Метрика | Мед╕ана |
| --- | --- | ---: |
| sysbench_cpu_1t | events/s | 416.0 |
| sysbench_cpu_4t | events/s | 1523.1 |
| sysbench_threads_4t | events/s | 2806.4 |
| sysbench_mem_read_4t | MiB/s | 78 344.7 |
| sysbench_mem_write_4t | MiB/s | 61 086.2 |
| perf_sched_msg_proc | s | 3.961 |
| perf_sched_msg_thread | s | 3.919 |
| perf_syscall_basic | ops/s | 1 021 388 |
| perf_futex_hash | ops/s | 855 090 |
| perf_epoll_wait | ops/s | 77 637 |
| openssl_sha256 | MB/s | 415.3 |
| openssl_aes-256-gcm | MB/s | 3402.8 |
| openssl_chacha20-poly1305 | MB/s | 1929.9 |
| fio_seq_read | MB/s | 547.8 |
| fio_seq_write | MB/s | 244.5 |
| fio_rand_read_4k | MB/s | 308.2 |
| fio_rand_write_4k | MB/s | 63.8 |
| stress_fork | forks/s | 7379.4 |
| cuda_h2d | GB/s | 10.31 |
| cuda_d2h | GB/s | 9.88 |
| cuda_d2d | GB/s | 45.61 |
| cuda_vadd | GB/s | 94.31 |

Повн╕ зразки: `results/2026-12-12-stock-7.2.15/`.

## 6.18.67-wsm: два прогони

| Тест | 7.2.15 (baseline) | 6.18.67-wsm (r1 / r2) | Delta |
| --- | ---: | ---: | ---: |
| sysbench_cpu_1t, events/s | 416.0 | 417.1 / 412.9 | шум |
| sysbench_cpu_4t, events/s | 1523.1 | 1524.5 / 1539.0 | шум |
| sysbench_threads_4t, events/s | 2806.4 | 2614.9 / 2650.1 | **-6.5%** |
| sysbench_mem_read_4t, MiB/s | 78 344.7 | 80 136.4 / 79 787.9 | шум |
| perf_sched_msg_proc, s | 3.961 | 4.044 / 4.046 | +2% |
| perf_syscall_basic, ops/s | 1 021 388 | 1 030 778 / 1 021 260 | шум |
| perf_futex_hash, ops/s | 855 090 | 851 148 / 844 594 | шум |
| perf_epoll_wait, ops/s | 77 637 | 64 376 / 64 031 | **-17.5%** |
| openssl_sha256, MB/s | 415.3 | 417.5 / 412.1 | шум |
| openssl_aes-256-gcm, MB/s | 3402.8 | 3417.2 / 3320.1 | шум |
| openssl_chacha20, MB/s | 1929.9 | 1863.8 / 1868.2 | -3.3% |
| fio_seq_read, MB/s | 547.8 | 534.9 / 549.0 | шум |
| fio_seq_write, MB/s | 244.5 | 227.1 / 226.9 | **-7.1%** |
| fio_rand_read_4k, MB/s | 308.2 | 325.7 / 320.9 | **+5%** |
| fio_rand_write_4k, MB/s | 63.8 | 65.6 / 67.8 | шум |
| stress_fork, forks/s | 7379.4 | 7234.6 / 5253.4 | шум (+/-27%) |
| cuda_h2d, GB/s | 10.31 | 12.89 / 12.17 | **+20-25%** |
| cuda_d2h, GB/s | 9.88 | 12.41 / 11.89 | **+20-25%** |
| cuda_d2d, GB/s | 45.61 | 43.75 / 45.41 | шум |
| cuda_vadd, GB/s | 94.31 | 90.76 / 96.63 | шум |

Два прогони на `6.18.67-wsm` (438 с ╕ 436 с) дали однаков╕ значення для
`epoll`, `threads`, `fio seq write` ╕ CUDA H2D/D2H, тому ц╕ дельти не ╓
одноразовим шумом. `stress-ng --fork` м╕ж прогонами стриба╓ на +/-27% - його не
використовувати для висновк╕в.

Повн╕ зразки: `results/2026-12-12-6.18.67-wsm/`,
`results/2026-12-12-6.18.67-wsm-run2/`; згенерована таблиця:
`results/2026-12-12-comparison-6.18-vs-stock.md`.

## Застереження

- Прогони не ╕нтерл╕влен╕: baseline знято за ~25 хв до першого прогону `6.18`,
  а не в чергуванн╕ A/B/B/A. Два прогони `6.18` показують повторюван╕сть, але
  повн╕стю виключити дрейф машини не можна.
- `fio_rand_write_4k` - найшумн╕ший тест на цьому SSD: 55-64 MB/s м╕ж
  однаковими прогонами. +/-10% там вважати шумом.
- `perf` - userspace-пакет 7.2.15 на обох прогонах; використан╕ п╕дкоманди не
  залежать в╕д debuginfo запущеного ядра.
- `meta.txt` м╕стить `root=UUID=...` ╕ сир╕ логи, тому вони не ком╕тяться.
- Числа CUDA залежать в╕д драйвера (`580.196.11`) не менше, н╕ж в╕д ядра.
