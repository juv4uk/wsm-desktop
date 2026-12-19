# Принципи спостереження

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **сп╕льний словник екосистеми**, застосову╓ться в артефактах WSM
- Джерело: [`ecosystem-observer`](https://github.com/juv4uk/ecosystem-observer) - `observation != judgement`, `unknown != false`, `status -> source -> evidence`
- Перев╕рка: `tests/test_observation_principles.py`

## Три твердження

**Спостереження != судження.** `wsm-hwcheck` бачить, що пристр╕й ╓ ╕ що драйвер
завантажений. В╕н не робить висновку "сум╕сний". Висновок - це окремий крок ╕з
окремою в╕дпов╕дальн╕стю.

**Нев╕доме != хибне.** Якщо даних нема╓, це не "не працю╓". Це "не перев╕рено".
Р╕зниця м╕ж цими двома станами - це р╕зниця м╕ж "ми не зна╓мо" ╕ "ми зна╓мо, що
н╕", ╕ плутати ╖х означа╓ викидати робоче зал╕зо.

**Статус -> джерело -> доказ.** Кожне твердження ма╓ вказувати, зв╕дки воно
взялося. Не "працю╓", а "працю╓, за `procfs:/cpuinfo`, зн╕мок 2026-11-26".

## Як це вигляда╓ в наших артефактах

| Артефакт | Нев╕доме | Джерело | Доказ |
| --- | --- | --- | --- |
| `wsm-hwcheck` зв╕т 1.0.0 | `discovery_status: unknown`, `functional_tests: not-run` | `evidence[].source` (`procfs:/cpuinfo`) | `evidence[].summary` |
| `wsm-cpu-isa/1` | `highest_supported: x86-64-v1` зам╕сть вигаданого р╕вня | `evidence.source` | `levels.*.missing` |
| `wsm-perf-baseline/1` | `storage_class: unknown` | `environment.*` | мед╕ана, p90, MAD |
| `wsm-profile-evidence/1` | `not_assessed` - обов'язковий ╕ непорожн╕й | `report_id` | `verified_functions[].status` |
| `wsm-release-verdict/1` | `not-run` | критер╕й `id` | `detail` |
| `wsm-install-preflight/1` | `not-run` | критер╕й `id` | `detail` |

## Чому `storage_class: unknown` - не л╕ннощ╕

У `measure_baseline.py` клас сховища завжди `unknown`, хоча його можна вгадати з
╕мен╕ пристрою (`nvme0n1` -> SSD). Вгадування тут порушило б друге твердження:
пристр╕й м╕г бути USB-SSD, а `sdX` - взагал╕ що завгодно. Краще чесно не знати.

## Правило, яке з цього виплива╓

**Кожен вердикт у про╓кт╕ ма╓ три стани, не два.** `pass`, `fail` ╕ `not-run`
(або `unknown`, або `not-assessed` - залежно в╕д артефакта). Двостанов╕
вердикти - це м╕сце, де "не перев╕рили" тихо ста╓ "перев╕рили й добре".

## Що це да╓ разом з ╕ншими репозитор╕ями

`ecosystem-observer` спостер╕га╓ за станом репозитор╕╖в ╕ контракт╕в;
`wsm-target-contract` ф╕ксу╓ ABI-ц╕ль; `wsm-os` збира╓ апаратн╕ спостереження;
`wsm-desktop` збира╓ докази й буду╓ систему. Сп╕льний словник означа╓, що
`unknown` у зв╕т╕ observer-а ╕ `not-assessed` у нашому bundle-╕ означають одне й
те саме, ╕ читач не мусить здогадуватись.
