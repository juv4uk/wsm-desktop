# Докази для профілю заліза

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **контракт `wsm-profile-evidence/2` реалізовано**, реальних профілів ще немає
- Задачі: [#171](https://github.com/juv4uk/wsm-desktop/issues/171) (профілі H170), [#8](https://github.com/juv4uk/wsm-desktop/issues/8) (матриця сумісності)
- Схема: [`schemas/profile-evidence.schema.json`](../schemas/profile-evidence.schema.json)
- Перевірка: `make check-profile-evidence`

## Різниця, яку фіксує цей формат

Формат спирається на спільний словник екосистеми — [OBSERVATION-PRINCIPLES.md](OBSERVATION-PRINCIPLES.md): `unknown ≠ false`, `status → source → evidence`.

Є два способи сказати «ця машина підтримується»:

1. «Ми написали конфігурацію для Gigabyte GA-H170-Gaming 3, має працювати.»
2. «Ми повторно ідентифікували Gigabyte GA-H170-Gaming 3 26 листопада, ось звіт `wsm-hwcheck`, ось що працює, ось що ні, ось що ми не перевіряли.»

Перше — гіпотеза. Друге — доказ. Формат нижче існує, щоб друге було дешевшим за перше.

## Що вимагається

| Поле | Навіщо |
| --- | --- |
| `report_id`, `report_schema_version` | доказ посилається на звіт, з якого він узятий, а не на пам'ять автора |
| `profile_source.path`, `profile_source.sha256` | точні байти `profile.scm`, які були перевірені; зміна декларації профілю анулює доказ |
| `isa_level` | обов'язковий рівень з `wsm-cpu-isa/1` або явне `unknown` |
| `verified_functions` | що саме перевірено: `pass`, `fail` або `not-assessed` |
| `known_limitations` | усе, що не працює |
| `not_assessed` | **непорожній** — жодна машина не перевірена повністю |
| `artifacts` | непорожній перелік файлів із `kind`, відносним `path` та SHA-256 реальних байтів |
Кожен `artifacts[].path` мусить починатися з `artifacts/`, бути безпечним POSIX-relative шляхом до звичайного **непорожнього** файла всередині теки профілю; SHA-256 перевіряється за фактичними байтами.

Bundle мусить містити **рівно один** `wsm-hwcheck-report` artifact. Він є provenance джерельного звіту, а не функціональним тестом. Решта функціональних артефактів мають тип `functional-test-log` і зберігаються під `artifacts/`.

## Строк дії доказів

`verified_on` — це **дата**, а не строк дії. Bundle засвідчує, що функції
працювали на конкретному ядрі, з конкретним firmware і з конкретними байтами
`profile.scm`. Тому доказ анулюється, коли змінюється будь-що з цього:

- байти `profile.scm` (інший SHA-256, ніж у `profile_source.sha256`);
- реліз ядра, на якому збирали звіт;
- firmware або мікрокод, названий у звіті.

Bundle без такого зв'язку — це історія, а не чинний доказ. Як саме строк дії
виражати в схемі (окреме поле чи похідна перевірка від `report_id`), ще не
вирішено: це зміна `wsm-profile-evidence` і належить власникам
[#171](https://github.com/juv4uk/wsm-desktop/issues/171)/[#5](https://github.com/juv4uk/wsm-desktop/issues/5).
Семантика рівнів і рішень — у [HARDWARE-COMPATIBILITY-VERDICTS.md](HARDWARE-COMPATIBILITY-VERDICTS.md).

## Правила, які перевіряються

JSON Schema перевіряє форму. Скрипт перевіряє те, що схема висловити не може:

- **хоча б одна функція має `pass`** — bundle, де все `not-assessed`, нічого не доводить;
- **кожен `fail` має бути в `known_limitations`** — інакше профіль читається як здоровий, поки він хворий;
- **`verified_by` — неперсональна роль**: `автори проєкту`, `local agent` або `web agent`;
- **`slug` збігається з текою** — профіль не можна перемістити й лишити таким, що вказує на іншу машину.

## Функціональні артефакти — окремо від hwcheck provenance

Кожен елемент `verified_functions` зі статусом `pass` або `fail` мусить містити `evidence` — список шляхів до артефактів у `artifacts`. Кожен шлях має точно збігатися з унікальним `artifacts[].path`, а кожен файл мусить бути непорожнім і лежати під `artifacts/`. Порожній список, невідомий шлях або посилання лише на артефакт типу `wsm-hwcheck-report` відхиляються.

Це навмисне розділення двох типів доказу:

- **`wsm-hwcheck-report`** — походження інвентаризації, PCI-ID, firmware/discovery та середовища збору;
- **functional-test-log / інший тестовий артефакт** — результат конкретного тесту, який підтверджує `pass` або `fail`.

Звіт апаратної інвентаризації сам по собі не доводить, що HDMI, графічна сесія, мережа або звук реально працюють. Усі файли артефактів прив'язуються до SHA-256; зміна байтів після створення bundle робить перевірку невалідною.

## Створення чернетки з реального звіту

```sh
python3 scripts/draft_profile_evidence.py \
  --report hwcheck-report.json \
  --vendor GIGABYTE \
  --model "GA-H170-Gaming 3" \
  --slug gigabyte/ga-h170-gaming3 \
  --out profiles/hardware/gigabyte/ga-h170-gaming3/evidence.json
```

Перед запуском у цільовій теці вже має існувати `profile.scm`. Генератор хешує його точні байти в `profile_source.sha256`, копіює **точні байти** source report у `artifacts/wsm-hwcheck-report.json` і додає його SHA-256. Він не створює `profile.scm`, не робить функціональних тестів і залишає всі функції `not-assessed`. Зміна `profile.scm` або source report після збору доказів анулює bundle. Перед повторним запуском не перезаписує наявні файли: обери нову теку або свідомо прибери попередню чернетку після перевірки.

Щоб завершити профіль, потрібно додати `profile.scm`, виконати реальні перевірки, зберегти їхні логи/результати у `artifacts/`, додати кожен файл у `artifacts` із SHA-256 і вказати відповідні шляхи в `verified_functions[].evidence`. Лише після цього можна змінити відповідні статуси на `pass` або `fail`.

## Чому `not_assessed` не може бути порожнім

Це головне правило, і воно навмисне незручне. Порожній список означає «ми перевірили все», а це майже завжди неправда: suspend/resume, HDMI-звук, Bluetooth-профілі, поведінка після трьох годин роботи — щось та лишається.

Краще чесно перелічити п'ять неперевірених речей, ніж отримати користувача, який вважав профіль гарантією.

## Зв'язок з інсталятором

Правило просте: **профіль без `evidence.json` не бере участі в інсталяції.** Інсталятор зупиняється з поясненням, а не «спробуємо».

Це і є та частина, яку варто взяти від Clear Linux: не «ми знаємо, на чому працюємо» як гасло, а як перевірювану умову. Формат `/2` є сумісно-несумісною зміною до початкового `/1`; реальних bundle `/1` не було, тому міграція даних не потрібна.

## Як правило працює в інсталяторі

`wsm_install/plan.py` приймає `profile_evidence` і поводиться так:

| Стан | Наслідок |
| --- | --- |
| bundle не передано | **попередження**, план лишається `diagnostic-only`; відсутність evidence не є hard blocker |
| bundle є, але невалідний | **blocker** — машина заявляє, що перевірена, а заявка не тримається |
| bundle валідний | план зберігає provenance: slug, report ID/schema та SHA-256 bundle |

Різниця між першим і другим навмисна. Більшість машин не перевірені — це
нормальний стан, і він не має виглядати як поломка. Але якщо профіль **заявляє**
підтримку й докази не сходяться, інсталяція зупиняється.

Правила й перевірка фактичних байтів живуть в `wsm_install/profile.py`; і планувальник, і `scripts/check_profile_evidence.py` викликають той самий валідатор. Без `artifact_root` bundle не може пройти перевірку.


### Передавання bundle до read-only preflight

CLI приймає явний параметр `--profile-evidence PATH`. Шлях має вказувати на `evidence.json`; локальні artifact paths рахуються від його батьківської теки. Planner перевіряє збіг `report_id` і `report_schema_version`, точний SHA-256 source-report bytes, і хеш `profile.scm` з його поточними байтами; крім того, перераховує SHA-256 кожного artifact. Цей аргумент не запускає Guix, не змінює диски та не виконує мережевих запитів.

```sh
wsm-install --preflight --report report.json --backend guix --dry-run \
  --profile-evidence profiles/hardware/vendor/model/evidence.json
```

Повний scanner `--dir` вимагає пару `profile.scm` і `evidence.json` у кожній **оголошеній** теці профілю `<vendor>/<model>`; якщо присутній будь-який із цих двох маркерів, другий обов'язковий. README-only research/reference каталоги (наприклад, Windows/WSL owner snapshot без `profile.scm` та `evidence.json`) ігноруються й не стають hardware profiles. Orphan evidence та profile source без bundle відхиляються. Ця перевірка входить у `make check`.

## Як інсталятор знаходить профіль

Профіль оголошує `hardware_signature` — набір пар `vendor:device`, за якими
машину можна впізнати:

```json
"hardware_signature": {"pci_ids": ["10de:1c82", "8086:a170"], "match": "all"}
```

`wsm_install/profile_match.py` порівнює їх з тим, що є у звіті `wsm-hwcheck`.

Правила навмисно строгі:

- **`match: all`** (типово) — потрібні всі пари; частковий збіг не рахується;
- **`match: any`** — досить однієї;
- **профіль без підпису не матчиться автоматично** — його можна застосувати
  руками, але інсталятор не заявлятиме, що він підходить;
- **два профілі на одну машину — це неоднозначність**, а не привід обрати
  перший.

Вгадувати тут означало б знищити сенс доказів: неправильний профіль гірший за
відсутній, бо він **виглядає** перевіреним.

## Чого тут ще немає

- **Жодного реального профілю.** Формат є, наповнення — робота власника (#171) на реальній машині. Вигадувати докази я не буду.
- **Перевірки, що `report_id` справді існує** в якомусь звіті. Для цього потрібне сховище звітів, якого поки немає.
- **Зв'язки матчера з планом.** PCI matcher є і покритий тестами, але `build_plan` його ще не викликає: автоматичний вибір відкладається до появи реального профілю й physical evidence.

## Driver/firmware manifests — окремий шар

[Профілі драйверів і firmware](drivers/PROFILES.md) описують кандидатні
package/kernel/firmware/runtime stages для конкретної апаратної цілі. Це
машиночитний каталог сумісності, а не evidence bundle і не дозвіл
інсталятору оголосити пристрій підтримуваним.

Зв'язок між форматами навмисно односторонньо-послідовний: driver manifest
може посилатися на фактичні результати package query, build та image
inspection; функціональні твердження `pass`/`fail` мають окремо
підтверджуватися `wsm-profile-evidence/2` bundle з точними bytes
hardware report, hash профілю та functional-test artifacts. Сам manifest
або Windows-observed PCI ID не доводить Linux binding, firmware у rootfs/
initrd чи працездатність desktop session. Поки ці артефакти відсутні,
H170 профілі залишаються `draft`, `not-assessed`, `unknown` та
`not-run` відповідно.

## Дослідницькі довідки — не hardware profiles

Датовані спостереження про машину власника з Windows/WSL зберігаються окремо:
[OWNER-HARDWARE-REFERENCE.md](hardware/OWNER-HARDWARE-REFERENCE.md). Це
посилання на джерело планування тестів, а не каталог профілю, `wsm-hwcheck`
report чи evidence bundle. Воно не створює `verified_functions` та не може
бути використане як доказ native Linux driver binding, firmware state,
Plasma/display, network/audio чи suspend/resume.

Ревізія плати залишається `unknown`; WSL ISA snapshot — лише input для
синтетичної перевірки класифікатора, а GTX 1050 Ti — Compatibility candidate,
не підтверджена робоча конфігурація. Доки немає native Linux report і окремих
function-test artifacts, такі функції мають лишатися `unknown` або
`not-assessed`.
## Межа довіри та майбутній APPLY

SHA-256 підтверджує лише збіг фактичних байтів із записаним digest. Він не засвідчує автора, code review, походження commit або підпис WSM. `profile.scm` є виконуваним Guile Scheme-кодом, тому контроль цілісності файлу не можна трактувати як дозвіл на його виконання.

Поточний `wsm_install/plan.py` лише перевіряє evidence та формує `diagnostic-only` план; він не запускає `profile.scm` і не передає його Guix. Будь-який майбутній APPLY має приймати профіль тільки з канонічного read-only catalog, прив'язаного до підписаного WSM release/source commit, із самостійною перевіркою підпису та review provenance. До реалізації такого trust gate довільний шлях `--profile-evidence` не є джерелом довіри, а валідний hash не є дозволом на виконання.
