<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->
# Бенчмарки: машиночитний журнал

Ця тека - **точка входу для агентів**. Людський журнал із правилами й
висновками лишається в [KISTOCHKA-BENCHMARKS.md](../performance/KISTOCHKA-BENCHMARKS.md);
тут лежить те саме, але у формі, яку агент читає без розбору прози.

## Порядок читання (3 файли, нічого більше)

1. [`index.json`](index.json) - усі прогони, згруповані за серіями, з
   посиланнями на останній запис у кожній серії. Цього достатньо, щоб
   відповісти "яка зараз база".
2. [`records/<id>.json`](records/) - конкретний прогін: числа, середовище,
   commit, сирі дані, статус.
3. [`negative-results.json`](negative-results.json) - **перевірені й
   відкинуті гіпотези**. Читати перед будь-якою оптимізацією.

Схема запису: [`schema/record.schema.json`](schema/record.schema.json).

## Для зовнішніх вебагентів

Репозиторій публічний, тож усе доступне без авторизації за стабільними
шляхами:

```text
https://raw.githubusercontent.com/juv4uk/wsm-desktop/main/docs/benchmarks/index.json
https://raw.githubusercontent.com/juv4uk/wsm-desktop/main/docs/benchmarks/records/<id>.json
https://raw.githubusercontent.com/juv4uk/wsm-desktop/main/docs/benchmarks/negative-results.json
```

`index.json` має `schema_version`, тому формат можна перевіряти перед
розбором. Кожен запис містить `raw.sha256` - хеш сирого логу, з якого
взято числа, тож підміну числа видно без довіри до прози.

## Три правила, які не обговорюються

**1. Порівнювати можна лише всередині серії.** Два записи порівнювані
тоді й тільки тоді, коли в них однакові `series` **і** `methodology_id`.
Різні методики агрегування (найкращий час проти медіани) або різне
середовище (GitHub runner проти 1 vCPU пісочниці, QEMU/TCG проти заліза)
- це різні серії, навіть якщо корпус той самий. Поле
`comparability.comparable_with` перелічує ID, з якими порівняння
дозволене; порожній список означає "поки ні з чим".

**2. `unknown` - це стан, а не нуль.** Якщо число не знято, у записі
`"state": "unknown"` і `"value": null`. Заборонено писати `0`, `pass`
або вигадувати оцінку. Те саме для `stable_files`, коли скрипт його не
друкував.

**3. Минулі записи не редагуються.** Змінилася методика - нова серія
(інший `methodology_id`), а не виправлення історії.

## Часовий вимір корпусу Кісточки

`corpus_bench.sh` зберігає тривалість цілим числом наносекунд (`time_unit=ns`).
На Linux із Bash використовується вбудований `EPOCHREALTIME`: він не запускає `date`
для кожного кінця заміру й має мікросекундну роздільність. Тому
`clock_source=bash-epochrealtime` означає `clock_resolution=us`, а не точність до
однієї наносекунди. Коли Bash-годинник недоступний, скрипт переходить
на GNU `date`; поля `clock_source` і `clock_resolution` показують фактично
використаний варіант (`ns`, `ms` або `s`).

Перехід від старих цілих `total_median_ms` до наносекундного формату,
а також усунення накладних витрат таймера змінюють методику виміру.
Старі мілісекундні результати не є базою для прямого порівняння з новими:
потрібен повторний вимір. Для записів нової методики використовуйте
`methodology_id=corpus-median-v2`. Історичні записи лишаються незмінними.

## Як додати запис

```sh
# 1. прогнати вимір і зберегти сирий лог
make -C tools/pascal kistochka-corpus-bench > /tmp/bench.log 2>&1

# 2. перетворити лог на запис (метадані - прапорцями, не руками)
tools/pascal/kistochka/tests/bench_record.sh \
  --series kistochka-corpus \
  --methodology corpus-median-v2 \
  --workload kistochka-parse-and-codegen \
  --label corpus \
  --raw /tmp/bench.log \
  --commit "$(git rev-parse HEAD)" \
  --ci-url "$CI_JOB_URL" \
  --runner "github-hosted linux x86_64" \
  --compiler "fpc 3.3.1" \
  --reps 5 \
  --aggregation median

# 3. перевірити узгодженість і перебудувати індекс
tools/pascal/kistochka/tests/bench_check.sh
tools/pascal/kistochka/tests/bench_index.sh
```

Скрипт сам витягує з логу пари `ключ=значення` (`files=25`,
`accepted=24`, `total_ms=51`, ...), рахує `sha256` логу і відмовляється
писати запис без `series`, `methodology_id`, `commit` і `raw`.

## Чого тут свідомо немає

- **Автоматичного regression gate.** За
  [політикою](../performance/CPU-OPTIMIZATION-POLICY.md) #8 поріг
  вводиться лише після стабільної бази на конкретному класі runner'а.
  Поки база нестабільна, gate перетворився б на флакі-детектор.
- **Зведення всіх серій в одне число.** kernel-bench, корпус Кісточки й
  фікстурні A/B - різні питання; спільний "загальний бал" зробив би їх
  непорівнюваними між собою і непридатними для рішень.
- **Python.** Рішення власника: нових `.py` не додаємо (див. `AGENTS.md`,
  бюджет `tools/python-budget.txt`). Harness - POSIX shell.
