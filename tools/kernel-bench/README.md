<!-- SPDX-License-Identifier: LicenseRef-Volnist -->

# Бенчмарки ядра для H170 / i5-6400 / GTX 1050 Ti

- Статус: **робочий інструмент; baseline стокового ядра знято, прогін `6.18.67-wsm` очікує завантаження**
- Дата baseline: 2026-12-12
- Залізо: Gigabyte GA-H170-Gaming 3, Intel Core i5-6400, 16 GiB DDR4,
  NVIDIA GeForce GTX 1050 Ti (GP107, `sm_61`), Samsung SSD 850 EVO 120 GB
- Baseline: Kali `7.2.15+kali-amd64`, governor `performance`

## Навіщо

Відтворюване A/B-порівняння стокового Kali-ядра з експериментальною збіркою
[`6.18.67-wsm`](../../docs/hardware/KERNEL-6.18.67-WSM.md). Усе — userspace,
без мережі й без модулів ядра, тому один і той самий набір працює на обох
ядрах.

## Файли

| Файл | Призначення |
| --- | --- |
| `bench.py` | прогін набору, пише `results/<label>-<UTC>/` |
| `compare.py` | таблиця двох прогонів і вердикт `faster`/`slower`/`noise` |
| `cuda-bw.cu` | H2D/D2H/D2D/vector-add на pinned-пам'яті |
| `results/` | `summary.json` і `summary.tsv`; `meta.txt` та `raw/` не комітяться |

`bench.py` бере теку результатів зі свого розташування; іншу можна задати
через `KERNEL_BENCH_DIR`.

## Запуск

```bash
cd tools/kernel-bench
python3 bench.py --ask-sudo --label stock-7.2.15
# перезавантажитися в 6.18.67-wsm
python3 bench.py --ask-sudo --label 6.18.67-wsm
python3 compare.py results/<stock-dir> results/<new-dir> --md comparison.md
```

`--ask-sudo` потрібен лише для перемикання governor на `performance` і назад:
пароль читається через `getpass` і не зберігається. Наприкінці скрипт друкує
`governor restored: True`. На машині без TTY пароль передається через
`WSM_BENCH_PASSWORD`.

**Не порівнюйте прогін у `powersave` з прогоном у `performance`.** На цій
машині лише governor дає до +44% на 4 потоках і до +27% на memcpy.

## Що вимірюється

- `sysbench cpu` 1 і 4 потоки — цілочисельна швидкість.
- `sysbench threads` 4 потоки — планувальник і передача м'ютекса.
- `sysbench memory`, блоки 1 MiB, 4 потоки — cache-resident memcpy, **не**
  пропускна здатність DRAM.
- `perf bench sched messaging` (процеси й потоки, 2 групи × 5000 циклів) —
  латентність пробуджень та IPC.
- `perf bench syscall basic` — вартість `getppid()`.
- `perf bench futex hash`, `perf bench epoll wait`, 4 потоки.
- `openssl speed` sha256 / aes-256-gcm / chacha20-poly1305 — криптодрайвери
  ядра й детекція CPU-фіч (`-march=native` має проявитися саме тут).
- `fio` на btrfs-корені: seq 1 MiB і rand 4 KiB, O_DIRECT, 15 с на зразок.
- `stress-ng --fork 4` — fork/exit.
- CUDA: буфери 256 MiB, 5 ітерацій, pinned host memory; додатково
  `~/cuda-test` як smoke-тест.

Кожен тест повторюється 2–3 рази; `summary.json` зберігає всі зразки, медіану,
min і max. `compare.py` вважає зміну реальною, лише якщо вона більша за 3% і за
сумісний розкид min–max, тому шум не потрапляє у вердикт.

## Baseline: 7.2.15+kali-amd64

| Тест | Метрика | Медіана |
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

Повні зразки: `results/2026-12-12-stock-7.2.15/`.

## Застереження

- `fio_rand_write_4k` — найшумніший тест на цьому SSD: 55–64 MB/s між
  однаковими прогонами. ±10% там вважати шумом.
- `perf` — userspace-пакет 7.2.15 на обох прогонах; використані підкоманди не
  залежать від debuginfo запущеного ядра.
- `meta.txt` містить `root=UUID=...` і сирі логи, тому вони не комітяться.
- Числа CUDA залежать від драйвера (`580.196.11`) не менше, ніж від ядра.
