<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->
# Бенчмарки: машиночитний журнал

Ця тека - **точка входу для агент╕в**. Людський журнал ╕з правилами й
висновками лиша╓ться в [KISTOCHKA-BENCHMARKS.md](../performance/KISTOCHKA-BENCHMARKS.md);
тут лежить те саме, але у форм╕, яку агент чита╓ без розбору прози.

## Порядок читання (3 файли, н╕чого б╕льше)

1. [`index.json`](index.json) - ус╕ прогони, згрупован╕ за сер╕ями, з
   посиланнями на останн╕й запис у кожн╕й сер╕╖. Цього достатньо, щоб
   в╕дпов╕сти "яка зараз база".
2. [`records/<id>.json`](records/) - конкретний прог╕н: числа, середовище,
   commit, сир╕ дан╕, статус.
3. [`negative-results.json`](negative-results.json) - **перев╕рен╕ й
   в╕дкинут╕ г╕потези**. Читати перед будь-якою оптим╕зац╕╓ю.

Схема запису: [`schema/record.schema.json`](schema/record.schema.json).

## Для зовн╕шн╕х вебагент╕в

Репозитор╕й публ╕чний, тож усе доступне без авторизац╕╖ за стаб╕льними
шляхами:

```text
https://raw.githubusercontent.com/juv4uk/wsm-desktop/main/docs/benchmarks/index.json
https://raw.githubusercontent.com/juv4uk/wsm-desktop/main/docs/benchmarks/records/<id>.json
https://raw.githubusercontent.com/juv4uk/wsm-desktop/main/docs/benchmarks/negative-results.json
```

`index.json` ма╓ `schema_version`, тому формат можна перев╕ряти перед
розбором. Кожен запис м╕стить `raw.sha256` - хеш сирого логу, з якого
взято числа, тож п╕дм╕ну числа видно без дов╕ри до прози.

## Три правила, як╕ не обговорюються

**1. Пор╕внювати можна лише всередин╕ сер╕╖.** Два записи пор╕внюван╕
тод╕ й т╕льки тод╕, коли в них однаков╕ `series` **╕** `methodology_id`.
Р╕зн╕ методики агрегування (найкращий час проти мед╕ани) або р╕зне
середовище (GitHub runner проти 1 vCPU п╕сочниц╕, QEMU/TCG проти зал╕за)
- це р╕зн╕ сер╕╖, нав╕ть якщо корпус той самий. Поле
`comparability.comparable_with` перел╕чу╓ ID, з якими пор╕вняння
дозволене; порожн╕й список означа╓ "поки н╕ з чим".

**2. `unknown` - це стан, а не нуль.** Якщо число не знято, у запис╕
`"state": "unknown"` ╕ `"value": null`. Заборонено писати `0`, `pass`
або вигадувати оц╕нку. Те саме для `stable_files`, коли скрипт його не
друкував.

**3. Минул╕ записи не редагуються.** Зм╕нилася методика - нова сер╕я
(╕нший `methodology_id`), а не виправлення ╕стор╕╖.

## Як додати запис

```sh
# 1. прогнати вим╕р ╕ зберегти сирий лог
make -C tools/pascal kistochka-corpus-bench > /tmp/bench.log 2>&1

# 2. перетворити лог на запис (метадан╕ - прапорцями, не руками)
tools/pascal/kistochka/tests/bench_record.sh \
  --series kistochka-corpus \
  --methodology corpus-median-v1 \
  --workload kistochka-parse-and-codegen \
  --label corpus \
  --raw /tmp/bench.log \
  --commit "$(git rev-parse HEAD)" \
  --ci-url "$CI_JOB_URL" \
  --runner "github-hosted linux x86_64" \
  --compiler "fpc 3.3.1" \
  --reps 5 \
  --aggregation median

# 3. перев╕рити узгоджен╕сть ╕ перебудувати ╕ндекс
tools/pascal/kistochka/tests/bench_check.sh
tools/pascal/kistochka/tests/bench_index.sh
```

Скрипт сам витягу╓ з логу пари `ключ=значення` (`files=25`,
`accepted=24`, `total_ms=51`, ...), раху╓ `sha256` логу ╕ в╕дмовля╓ться
писати запис без `series`, `methodology_id`, `commit` ╕ `raw`.

## Чого тут св╕домо нема╓

- **Автоматичного regression gate.** За
  [пол╕тикою](../performance/CPU-OPTIMIZATION-POLICY.md) п.8 пор╕г
  вводиться лише п╕сля стаб╕льно╖ бази на конкретному клас╕ runner'а.
  Поки база нестаб╕льна, gate перетворився б на флак╕-детектор.
- **Зведення вс╕х сер╕й в одне число.** kernel-bench, корпус К╕сточки й
  ф╕кстурн╕ A/B - р╕зн╕ питання; сп╕льний "загальний бал" зробив би ╖х
  непор╕внюваними м╕ж собою ╕ непридатними для р╕шень.
- **Python.** Р╕шення власника: нових `.py` не дода╓мо (див. `AGENTS.md`,
  бюджет `tools/python-budget.txt`). Harness - POSIX shell.
