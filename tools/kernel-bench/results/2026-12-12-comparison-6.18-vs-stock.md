# Benchmark: 7.2.15+kali-amd64 -> 6.18.67-wsm

- old: `results/2026-12-12-stock-7.2.15` (kernel 7.2.15+kali-amd64)
- new: `results/2026-12-12-6.18.67-wsm` (kernel 6.18.67-wsm)

| test | metric | old median | new median | delta | verdict |
| --- | --- | ---: | ---: | ---: | --- |
| cuda_d2d | GB_per_sec | 45.61 GB/s | 43.75 GB/s | -4.1% | slower |
| cuda_d2h | GB_per_sec | 9.88 GB/s | 12.41 GB/s | +25.6% | faster |
| cuda_h2d | GB_per_sec | 10.31 GB/s | 12.89 GB/s | +25.0% | faster |
| cuda_vadd | GB_per_sec | 94.31 GB/s | 90.76 GB/s | -3.8% | noise |
| fio_rand_read_4k | bw_MBps | 308.17 MB/s | 325.66 MB/s | +5.7% | faster |
| fio_rand_read_4k | iops | 75,237.22 IOPS | 79,506.53 IOPS | +5.7% | faster |
| fio_rand_write_4k | bw_MBps | 63.84 MB/s | 65.63 MB/s | +2.8% | noise |
| fio_rand_write_4k | iops | 15,585.23 IOPS | 16,022.63 IOPS | +2.8% | noise |
| fio_seq_read | bw_MBps | 547.81 MB/s | 534.85 MB/s | -2.4% | noise |
| fio_seq_read | iops | 522.43 IOPS | 510.07 IOPS | -2.4% | noise |
| fio_seq_write | bw_MBps | 244.46 MB/s | 227.13 MB/s | -7.1% | slower |
| fio_seq_write | iops | 233.14 IOPS | 216.61 IOPS | -7.1% | slower |
| openssl_aes-256-gcm | MB_per_sec | 3,402.82 MB/s | 3,417.19 MB/s | +0.4% | noise |
| openssl_chacha20-poly1305 | MB_per_sec | 1,929.86 MB/s | 1,863.85 MB/s | -3.4% | slower |
| openssl_sha256 | MB_per_sec | 415.27 MB/s | 417.45 MB/s | +0.5% | noise |
| perf_epoll_wait | ops_per_sec | 77,637.00 ops/s | 64,376.00 ops/s | -17.1% | slower |
| perf_futex_hash | ops_per_sec | 855,090.00 ops/s | 851,148.00 ops/s | -0.5% | noise |
| perf_sched_msg_proc | total_time_s | 3.96 s | 4.04 s | +2.1% | noise |
| perf_sched_msg_thread | total_time_s | 3.92 s | 3.99 s | +1.9% | noise |
| perf_syscall_basic | ops_per_sec | 1,021,388.00 ops/s | 1,030,778.00 ops/s | +0.9% | noise |
| stress_fork | forks_per_sec | 7,379.43 ops/s | 7,234.62 ops/s | -2.0% | noise |
| sysbench_cpu_1t | events_per_sec | 416.03 events/s | 417.11 events/s | +0.3% | noise |
| sysbench_cpu_4t | events_per_sec | 1,523.11 events/s | 1,524.49 events/s | +0.1% | noise |
| sysbench_mem_read_4t | MiB_per_sec | 78,344.70 MiB/s | 80,136.41 MiB/s | +2.3% | noise |
| sysbench_mem_write_4t | MiB_per_sec | 61,086.20 MiB/s | 61,276.79 MiB/s | +0.3% | noise |
| sysbench_threads_4t | events_per_sec | 2,806.42 events/s | 2,614.86 events/s | -6.8% | slower |

## Significant changes
- **cuda_d2d/GB_per_sec**: -4.1% (slower)
- **cuda_d2h/GB_per_sec**: +25.6% (faster)
- **cuda_h2d/GB_per_sec**: +25.0% (faster)
- **fio_rand_read_4k/bw_MBps**: +5.7% (faster)
- **fio_rand_read_4k/iops**: +5.7% (faster)
- **fio_seq_write/bw_MBps**: -7.1% (slower)
- **fio_seq_write/iops**: -7.1% (slower)
- **openssl_chacha20-poly1305/MB_per_sec**: -3.4% (slower)
- **perf_epoll_wait/ops_per_sec**: -17.1% (slower)
- **sysbench_threads_4t/events_per_sec**: -6.8% (slower)
