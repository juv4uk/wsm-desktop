# План: read-only PSI та zram evidence у performance baseline

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Дата: 2026-11-26
- Канон╕чна задача: [#151 - вим╕рюваний baseline boot, services ╕ desktop workloads](https://github.com/juv4uk/wsm-desktop/issues/151)
- Базовий `main`: `c50f09ca661bf1dd27948c4be42fa1fbea9a792d`

## Мета

П╕д час явного запуску benchmark ф╕ксувати системний memory/CPU/I/O pressure та фактичний стан zram. Не зм╕нювати kernel tunables, zram або zswap; не додавати це до hardware preflight.

## Реал╕зац╕я

1. Читати `/proc/pressure/{cpu,memory,io}` до та п╕сля сер╕╖ кожного workload. Збер╕гати `some/full`, avg10/60/300 та дельту cumulative `total` у м╕кросекундах.
2. Зн╕мати read-only `/sys/block/zram*/{mm_stat,io_stat,bd_stat}`, активний compressor та backing device. Збер╕гати `mm_stat` як raw before/after (зм╕шан╕ size та page fields), а I/O/backing counters - окремими дельтами.
3. Вказувати system-wide scope: PSI й zram охоплюють ус╕ процеси та не доводять, що затримку спричинив саме benchmark workload.
4. В╕дсутн╕ файли, стар╕ формати kernel ╕ reset counters подавати як `unknown`/partial; не п╕дм╕няти ╖х нулями.
5. Зберегти timed region незм╕нним: читання telemetry в╕дбува╓ться поза таймерами workload. Нема╓ write у procfs/sysfs.
6. Додати fixture-тести та оновити укра╖нську документац╕ю. Зберегти schema v1 як additive fields; п╕дняти producer version до 0.3.0.
7. Зберегти scope system-wide та не робити причинних/регрес╕йних висновк╕в т╕льки за pressure counters.

## Перев╕рки

- `python3 -m unittest discover -s tests -p 'test_perf_baseline.py' -v`
- повний `python -m unittest discover -s tests -p 'test_*.py' -v` у GitHub Actions;
- `python scripts/check_docs.py`;
- exact-head CI перед merge.

Не робити performance claims, не зм╕нювати swappiness, zram size/compressor, zswap, governor або power limits. Benchmark workload запуска╓ться лише явною CLI-командою, не з preflight.
