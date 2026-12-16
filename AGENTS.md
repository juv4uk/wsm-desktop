<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

# ОБОВ'ЯЗКОВА ЛІЦЕНЗІЙНА ПОЛІТИКА — ВОЛЬНОСТІ

**Єдина міжрепозиторна політика та повні правила застосування:** [VOLNOST-AND-AUTHORSHIP.md](https://github.com/juv4uk/ecosystem/blob/master/docs/policy/VOLNOST-AND-AUTHORSHIP.md).

**Наша підтверджена оригінальна робота власника — під ВОЛЬНОСТЯМИ. Чужі роботи — під їхніми власними ліцензіями. Змішане — розділити; невідоме — NOT_VERIFIED / BLOCK / ASK-OWNER.** Класифікуй кожний матеріал як OWNER_ORIGINAL / THIRD_PARTY / MIXED / NOT_VERIFIED. Це постійне правило; агентам не потрібно повторно запитувати власника про загальний вибір ліцензії.

- Канонічний текст — п'ять речень у LICENSE (і VOLNOST.md, якщо він є). Не змінювати й не розширювати його без прямого рішення власника.
- Оригінальні матеріали власника з підтвердженим правом ліцензування за замовчуванням поширюються під ВОЛЬНОСТЯМИ. Для зовнішнього контриб'ютора потрібна явна ліцензійна заява/умова внеску та підтверджене право надати її; не припускай автоматичної передачі прав.
- Upstream, форки, дзеркала, імпортовані дерева, vendored-код, бібліотеки, залежності, сторонні тексти, дані, моделі й медіа зберігають свої первісні LICENSE, COPYING, NOTICE, SPDX, copyright та умови. Наявність у нашому акаунті чи локальний commit не робить їх нашою роботою. Зовнішні внески й AI/service-generated матеріали не вважай автоматично власними: перевір умови внеску/сервісу та підтверджене право на ліцензування.
- У змішаному репозиторії ВОЛЬНОСТІ поширюються тільки на підтверджений і відокремлений авторський внесок. Сторонні або невідомі частини не перелiцензовувати; межу фіксувати у NOTICE/provenance.
- Переваги задуму: коротка людяна форма; легкість ознайомлення; акцент на вільному користуванні, вивченні, зміні й творенні нового; взаємність волі; недопущення панування над наступниками; прагнення залишати більше можливостей і менше залежності; рівність автора й отримувача; технологічна нейтральність. Це етичні та комунікаційні переваги, не додаткові юридичні гарантії.
- Не приписувати п'яти реченням не сформульовані окремо умови про комерційність, розповсюдження, субліцензування, патенти, copyleft, warranty, liability, termination або сумісність з MIT/GPL/Apache. Не заявляти SPDX-standard, OSI/FSF approval чи сумісність без офіційного підтвердження. LicenseRef-VOLNOSTI — локальний SPDX LicenseRef поза SPDX License List, не стандартний SPDX ID і не сертифікація.
- Дослідницькі VEPL/HFL-чернетки не є чинною ліцензією. Повний опис принципів, переваг, меж і правил агентів: [VOLNOST-AND-AUTHORSHIP.md](https://github.com/juv4uk/ecosystem/blob/master/docs/policy/VOLNOST-AND-AUTHORSHIP.md).
- За невідомого походження або права на файл — BLOCKED: не видаляти notices, не змінювати ліцензію, не приписувати авторство.

# Інструкції для агентів VOLNOSTI

Публічне ім'я проєкту — `VOLNOSTI`. Не повертай застарілі публічні назви чи попередні SPDX-ідентифікатори у текст, інтерфейс, copyright-атрибуції або метадані. Канонічний ідентифікатор ліцензії — лише `LicenseRef-VOLNOSTI`. Внутрішні простори імен `wsm_*`/`wsm.*`, шляхи, ABI та upstream-ідентифікатори лишаються незмінними до окремої технічної міграції.

Це точка входу для автоматизованих агентів і людей, які працюють у репозиторії. Цей файл не створює паралельного набору правил: канонічні політики залишаються у відповідних документах та acceptance-контрактах.


## Куди йде проєкт

Власна система «Вишня» на Free Pascal: власне ядро, ядро і є інтерфейс, кожна програма це вікно, пакети через `bazar`. GNU Guix, KDE, Calamares і Python-інсталятор це попередня лінія або риштування: не розвивай їх, якщо задача прямо цього не просить. Огляд: [README.md](README.md), [архітектура](docs/ARCHITECTURE.md), [дорожня карта](docs/ROADMAP.md).

**Активна лінія CI — FPC + Bazar.** Не додавай workflow/job, який встановлює Guix, запускає `guix-daemon`, `guix time-machine`, `guix system` чи публікує Guix substitutes. Пакетні перевірки мають бути в окремому `bazar.yml`; системна компіляція — у FPC workflows. FPC 3.2.2 допускається тільки як тимчасовий bootstrap; upstream FPC 3.3.1 збирається з commit у `tools/pascal/fpc-trunk.lock` і пакується через Bazar. Парсери/підписні модулі для сумісності з зовнішнім NAR/narinfo не роблять Guix runtime-залежністю.

**Заборона регресії обов'язкова, не рекомендаційна.**
- Не повертай Guix jobs/workflows, Guix daemon/time-machine/system/build на hosted runners або Python runner-команди. Історичні документи та парсинг зовнішнього формату — не дозвіл відновити runtime чи job.
- Пакетний job має бути **Bazar + FPC** у `.github/workflows/bazar.yml`; не перейменовуй його назад на Guix і не підміняй Bazar іншим менеджером.
- Не знижуй основний compiler/toolchain з FPC 3.3.1 до bootstrap 3.2.2. Bootstrap не є production target і не може ставати доказом релізної збірки.
- Не прибирай `-Futools/pascal` зі збірок, що використовують Bazar units.
- Не «лікуй» червоний CI послабленням тестів, видаленням перевірок або зміною їхніх очікувань на стару архітектуру. Виправляй джерело невідповідності та зберігай незалежні acceptance gates.
- Не допускай застарілого хибного латинського написання назви Вишні чи попереднього SPDX LicenseRef з іншим написанням. Канонічні форми — `Vyshnia` та `LicenseRef-VOLNOSTI`.
- Кожен PR проходить `bash scripts/check-integration-boundary.sh` через `profile-guard`. Не вимикай, не обходь і не послаблюй цей gate без прямого рішення власника.


## Карта джерел

- [CONTRIBUTING.md](CONTRIBUTING.md) — внесок, тестування, exact-head CI, merge policy та мовна політика.
- [LESSONS-FROM-OMARCHY.md](docs/LESSONS-FROM-OMARCHY.md) — перевірені failure modes із Omarchy та VOLNOSTI-запобіжники.
- [docs/REVIEW-2026-11-26.md](docs/REVIEW-2026-11-26.md) — зовнішній огляд стану репозиторію; історичний зріз, не контракт.
- [docs/ECOSYSTEM-PRINCIPLES.md](docs/ECOSYSTEM-PRINCIPLES.md) — критерії когерентності екосистеми: стек, evidence per claim, `fail safely`, антипатерни, Definition of Done.
- [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) — середовище розробки та Guix bring-up.
- [docs/WORKSTREAMS.md](docs/WORKSTREAMS.md) — смуги розвитку системи й правила оркестру: хто з агентів у якій смузі, контракти й гарячі точки конфліктів.
- **Не дублюй роботу.** Перед початком одним рядком перевір, чи така задача вже в роботі: `gh pr list --state all --search "<тема>"`. Якщо є відкритий PR, допиши в нього, а не відкривай новий. Статуси смуг у `docs/WORKSTREAMS.md` не правимо окремими однорядковими PR: код і `gh` показують правду точніше.
- **Без нового Python.** Рішення власника: Python прибираємо з проєкту. Нових `.py` не додавай (бюджет у `tools/python-budget.txt`, CI падає на перевищенні). Нове пиши на FPC (`tools/pascal`) або в shell. Зняв Python: зменш число в бюджеті.
- **Працюй глобально.** Не шліфуй окремі літери чи значки: українська «з» закрита (#1259), нових PR про неї не потрібно. Бери задачі з міткою `agent-task` або великі лінії системи (ядро, інтерфейс, bazar, картка пакета, MCP).
- [agents/skills/](agents/skills/) — task-specific процедури; для installer/provisioning читайте [installer-lifecycle.md](agents/skills/installer-lifecycle.md).
- [docs/](docs/) — архітектура та прийняті рішення. Зокрема [STATELESS-CONFIGURATION.md](docs/STATELESS-CONFIGURATION.md), [PARTITIONING.md](docs/PARTITIONING.md) і [INSTALLER-HANDOFF.md](docs/INSTALLER-HANDOFF.md) є власниками своїх контрактів.
- [schemas/](schemas/) і відповідні validators — машинно-читані контракти. Не змінюйте їхню версійну семантику мовчки.

Не підтримуйте другу копію списку команд, профілів, станів або acceptance-вимог. Інші документи мають посилатися на канонічного власника.

Новий документ без посилання з документа-власника не потрапить у `main`: `check-doc-ownership` вимагає, щоб кожен документ був досяжний від точки входу, кожен ADR — зареєстрований у `docs/DECISIONS.md`, а кожен переклад — прив'язаний до канонічного оригіналу.

## Який інструмент для якої роботи

Це маршрут, а не друга копія процедур: для кожної роботи названо канонічного власника, а команда наведена лише як вхід у нього. Кожна команда нижче існує в репозиторії; у дужках — файл, який її визначає.

### 1. Підготовка релізу

Конвеєр випуску старого Minimal Live ISO вилучено (рішення власника 2026-12-15: ISO будується інший, [ADR 0032](docs/decisions/0032-fpc-kernel.md)). Нового конвеєра ще нема; до його появи релізів немає. Перед пушем: `make check` (розділ «Перевірки» у [CONTRIBUTING.md](CONTRIBUTING.md)).

### 2. Робота з каналом Guix (спадок)

- Стан каналу звітує `python3 scripts/check_channel_auth.py .` (`scripts/check_channel_auth.py`; та сама команда в цілі `check-channel-artifacts`). Він друкує, які артефакти присутні, і навмисно не вирішує, чи канал автентифікований.
- Заблоковано на підписі власника: `.guix-authorizations`, підписаний introduction commit і keyring-гілка. Без них канал не можна називати authenticated чи вносити в release lock; агент не вигадує fingerprint, commit або ключ. Порядок кроків, включно з `guix git authenticate`, — [docs/GUIX-CHANNEL.md](docs/GUIX-CHANNEL.md), розділ «Автентифікація каналу».

### 3. Перший hardware profile для машини власника (Gigabyte GA-H170-Gaming 3)

Порядок обов'язковий: каталог профілю не створюють, доки немає звіту `wsm-hwcheck` з native Linux.

1. Завантажити саму машину в native Linux (не Windows/WSL) і зібрати read-only звіт: `python3 -m wsm_hwcheck --output ./hwcheck-report.json` ([docs/hardware/HWCHECK.md](docs/hardware/HWCHECK.md)).
2. Лише після цього створити `profiles/hardware/gigabyte/ga-h170-gaming3/` з `profile.scm` на основі `profiles/hardware/template.scm`.
3. `python3 scripts/draft_profile_evidence.py --report hwcheck-report.json --vendor GIGABYTE --model "GA-H170-Gaming 3" --slug gigabyte/ga-h170-gaming3 --out profiles/hardware/gigabyte/ga-h170-gaming3/evidence.json` (`scripts/draft_profile_evidence.py`). Генератор не створює `profile.scm`, не ставить `pass` і не перезаписує наявні файли.
4. Додати functional-test logs у `artifacts/` і заповнити `verified_functions`, `known_limitations` та непорожній `not_assessed`.
5. `python3 scripts/check_profile_evidence.py --dir profiles/hardware` (`scripts/check_profile_evidence.py`) або `make check-profile-evidence` ([Makefile](Makefile)).

Власники теми: [docs/HARDWARE-PROFILE-EVIDENCE.md](docs/HARDWARE-PROFILE-EVIDENCE.md) і [profiles/hardware/README.md](profiles/hardware/README.md).

### 4. Робота над старим інсталятором (спадок)

Карта «модуль → гарантія» — реєстр [docs/DECISIONS.md](docs/DECISIONS.md); контракт передавання — [docs/INSTALLER-HANDOFF.md](docs/INSTALLER-HANDOFF.md); обов'язкові фази — [agents/skills/installer-lifecycle.md](agents/skills/installer-lifecycle.md). Правте файл, який володіє гарантією, а не сусідній frontend:

| Файл | Гарантія |
| --- | --- |
| `wsm_install/partition.py` | layout як дані; жодного коду, що відкриває блочний пристрій |
| `wsm_install/install_steps.py` | порядок кроків і таблиця `TRUSTED_TOOLS` з абсолютними шляхами |
| `wsm_install/executor.py` | preview-only; runner, verifier і subprocess відсутні |
| `wsm_install/verify.py` | postcondition для кожного дозволеного кроку; невідомий крок лишається `unverified` |
| `wsm_install/disk_identity.py` | повторна ідентифікація цілі перед destructive-фазою |
| `wsm_install/consent.py` | згода на крок, прив'язана до плану й digest команди |
| `wsm_install/journal.py` | append-only журнал із fsync до і після кроку |
| `wsm_install/profile.py` | єдиний валідатор `evidence.json` |
| `wsm_install/preflight_env.py` | перевірки середовища до першого кроку |

Наявність інструментів у дереві, яке виконуватиме інсталятор, перевіряє `python3 scripts/check_tool_closure.py --root ROOT` (`scripts/check_tool_closure.py`). Він навмисно не входить у `make check`: шляхи `TRUSTED_TOOLS` сьогодні FHS, а Guix live image не має `/usr`.

## Кожна програма це вікно системи

Принцип системи ([ADR 0014](docs/decisions/0014-integral-system.md), [ADR 0015](docs/decisions/0015-no-terminal-gui-managed-system.md)): усе, чим користується людина, є частиною «Вишні» з вікном, меню й діалогами. Термінальних, псевдографічних і «лише командний рядок» програм не пишемо.

- Ядро і є інтерфейс: окремої «системи під віконною оболонкою» нема. Ядро одразу показує «Вишню», а меню, кнопки й програми в ньому мають працювати, а не лише бути намальованими.
- Задача, яка дає людині нову можливість, готова лише тоді, коли ця можливість доступна з вікна.
- Командний рядок припустимий тільки для самотестів і збірки; інструкція «відкрийте термінал і виконайте» не є способом користування.
- Логіку відокремлюйте в модуль, щоб вікно й самотест викликали той самий код.

## Перед багатокроковою роботою

1. Прочитайте CONTRIBUTING.md, пов'язаний issue та відповідний task guide/ADR.
2. Звірте актуальний `main`, відкриті issue/PR і власника вже заявленої роботи; узгодьте одну canonical гілку та один PR на логічний результат.
3. Перевірте точні source refs і попередні напрацювання у власних репозиторіях, коли це доречно. Переносьте код або метод лише після перевірки семантики, API/contract, ліцензії й тестів; не переносіть claims без сирих доказів.
4. Відокремлюйте код, який написано, від того, що реально перевірено. Статичний тест, Guix evaluation/build, QEMU TCG/KVM та фізичне обладнання — різні рівні доказу.
5. Новий тест має ловити конкретну регресію: він має бути червоним без виправлення та зеленим із ним. Згадка імені файла або рядка у source не є поведінковим coverage; тестуйте справжній компонент, а не stub. Деталі й приклади — у CONTRIBUTING та `tests/`.

Детальні правила тестування, звітності, синхронізації та злиття визначає [CONTRIBUTING.md](CONTRIBUTING.md); не копіюйте їх сюди.

## Мова та безпека

Українська — канонічна мова документації й інженерних рішень VOLNOSTI. Переклади, якщо вони потрібні, зберігаються поруч і не суперечать українському оригіналу.

Не запускайте APPLY, форматування, repartition, `guix system init` чи інші disk-writing дії на фізичному диску під час розробки. Для інсталяційного acceptance використовуйте disposable QEMU images. Не додавайте відомі паролі, секрети або приватні ключі в образи, source чи журнали. Preflight і звичайний hardware report мають залишатися read-only.



## Публічне джерело ліцензійної політики

Повні нормативні правила, переваги та правові межі ВОЛЬНОСТІ: [VOLNOST-AND-AUTHORSHIP.md](https://github.com/juv4uk/ecosystem/blob/master/docs/policy/VOLNOST-AND-AUTHORSHIP.md). Наші підтверджено оригінальні матеріали — під ВОЛЬНОСТЯМИ; сторонні матеріали зберігають власні ліцензії, copyright, attribution та NOTICE. Невідоме походження — BLOCK / ASK-OWNER.
