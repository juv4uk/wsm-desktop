<!-- SPDX-License-Identifier: LicenseRef-Volnist -->

# ОБОВ'ЯЗКОВА ЛІЦЕНЗІЙНА ПОЛІТИКА — ВОЛЬНІСТЬ

**Наша оригінальна робота — під ВОЛЬНІСТЮ. Чужі роботи — під їхніми власними ліцензіями.** Це постійне правило; агентам не потрібно повторно запитувати вибір ліцензії для кожного нового оригінального внеску.

- Канонічний текст — п'ять речень у LICENSE (і VOLNOST.md, якщо він є). Не змінювати й не розширювати його без прямого рішення власника.
- Новий оригінальний код, документація, тести, конфігурації, таблиці, схеми та інші матеріали, створені спеціально для авторського проєкту й права на які належать відповідним авторам, за замовчуванням поширюються під ВОЛЬНІСТЮ.
- Upstream, форки, дзеркала, імпортовані дерева, vendored-код, бібліотеки, залежності, сторонні тексти, дані, моделі й медіа зберігають свої первісні LICENSE, COPYING, NOTICE, SPDX, copyright та умови. Наявність у нашому акаунті чи локальний commit не робить їх нашою роботою.
- У змішаному репозиторії ВОЛЬНІСТЬ поширюється тільки на підтверджений і відокремлений авторський внесок. Сторонні або невідомі частини не перелiцензовувати; межу фіксувати у NOTICE/provenance.
- Переваги задуму: коротка людяна форма; легкість ознайомлення; акцент на вільному користуванні, вивченні, зміні й творенні нового; взаємність волі; свобода наступників; прагнення залишати більше можливостей і менше залежності; рівність автора й отримувача перед принципом.
- Не приписувати п'яти реченням не сформульовані окремо умови про комерційність, розповсюдження, субліцензування, патенти, copyleft, warranty, liability, termination або сумісність з MIT/GPL/Apache. Не заявляти SPDX-standard, OSI/FSF approval чи сумісність без офіційного підтвердження. LicenseRef-Volnist — лише локальне машинне позначення там, де його окремо визначено.
- Дослідницькі VEPL/HFL-чернетки не є чинною ліцензією. Повний опис принципів, переваг, меж і правил агентів: [VOLNOST-POLICY.md](https://github.com/juv4uk/pravda/blob/master/VOLNOST-POLICY.md).
- За невідомого походження або права на файл — BLOCKED: не видаляти notices, не змінювати ліцензію, не приписувати авторство.

# Інструкції для агентів WSM Desktop

Це точка входу для автоматизованих агентів і людей, які працюють у репозиторії. Цей файл не створює паралельного набору правил: канонічні політики залишаються у відповідних документах та acceptance-контрактах.


## Карта джерел

- [CONTRIBUTING.md](CONTRIBUTING.md) — внесок, тестування, exact-head CI, merge policy та мовна політика.
- [LESSONS-FROM-OMARCHY.md](docs/LESSONS-FROM-OMARCHY.md) — перевірені failure modes із Omarchy та WSM-запобіжники.
- [docs/REVIEW-2026-11-26.md](docs/REVIEW-2026-11-26.md) — зовнішній огляд стану репозиторію; історичний зріз, не контракт.
- [docs/ECOSYSTEM-PRINCIPLES.md](docs/ECOSYSTEM-PRINCIPLES.md) — критерії когерентності екосистеми: стек, evidence per claim, `fail safely`, антипатерни, Definition of Done.
- [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) — середовище розробки та Guix bring-up.
- [agents/skills/](agents/skills/) — task-specific процедури; для installer/provisioning читайте [installer-lifecycle.md](agents/skills/installer-lifecycle.md).
- [docs/](docs/) — архітектура та прийняті рішення. Зокрема [STATELESS-CONFIGURATION.md](docs/STATELESS-CONFIGURATION.md), [PARTITIONING.md](docs/PARTITIONING.md) і [INSTALLER-HANDOFF.md](docs/INSTALLER-HANDOFF.md) є власниками своїх контрактів.
- [schemas/](schemas/) і відповідні validators — машинно-читані контракти. Не змінюйте їхню версійну семантику мовчки.

Не підтримуйте другу копію списку команд, профілів, станів або acceptance-вимог. Інші документи мають посилатися на канонічного власника.

Новий документ без посилання з документа-власника не потрапить у `main`: `check-doc-ownership` вимагає, щоб кожен документ був досяжний від точки входу, кожен ADR — зареєстрований у `docs/DECISIONS.md`, а кожен переклад — прив'язаний до канонічного оригіналу.

## Який інструмент для якої роботи

Це маршрут, а не друга копія процедур: для кожної роботи названо канонічного власника, а команда наведена лише як вхід у нього. Кожна команда нижче існує в репозиторії; у дужках — файл, який її визначає.

### 1. Підготовка релізу

- Збірку запускає коміт у `main`, що змінює [RELEASE-REQUEST.txt](RELEASE-REQUEST.txt): рівно один непорожній рядок без `#` із tag форми `0.1.0-rcN-minimal-live`, решта — коментарі. Це тригер `.github/workflows/release-minimal-live.yml`.
- Перед пушем: `make check` (ціль `check` у [Makefile](Makefile); вимога — розділ «Перевірки» у [CONTRIBUTING.md](CONTRIBUTING.md)).
- Чернетку перевіряють read-back-ом завантажених assets: `python3 scripts/verify_release_assets.py --expected-dir DIR --downloaded-dir DIR` (`scripts/verify_release_assets.py`); походження — `gh attestation verify` (розділ «Криптографічне походження артефактів» у [docs/RELEASE-MINIMAL-LIVE.md](docs/RELEASE-MINIMAL-LIVE.md)).
- Пуш створює лише чернетку. Публікація — окремий ручний запуск того ж workflow із входом `publish_prerelease`, тобто рішення власника. Деталі: [docs/RELEASE-MINIMAL-LIVE.md](docs/RELEASE-MINIMAL-LIVE.md), [ISO-RELEASE.md](ISO-RELEASE.md).

### 2. Робота з каналом Guix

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

### 4. Робота над інсталятором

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

## Перед багатокроковою роботою

1. Прочитайте CONTRIBUTING.md, пов'язаний issue та відповідний task guide/ADR.
2. Звірте актуальний `main`, відкриті issue/PR і власника вже заявленої роботи; узгодьте одну canonical гілку та один PR на логічний результат.
3. Перевірте точні source refs і попередні напрацювання у власних репозиторіях, коли це доречно. Переносьте код або метод лише після перевірки семантики, API/contract, ліцензії й тестів; не переносіть claims без сирих доказів.
4. Відокремлюйте код, який написано, від того, що реально перевірено. Статичний тест, Guix evaluation/build, QEMU TCG/KVM та фізичне обладнання — різні рівні доказу.
5. Новий тест має ловити конкретну регресію: він має бути червоним без виправлення та зеленим із ним. Згадка імені файла або рядка у source не є поведінковим coverage; тестуйте справжній компонент, а не stub. Деталі й приклади — у CONTRIBUTING та `tests/`.

Детальні правила тестування, звітності, синхронізації та злиття визначає [CONTRIBUTING.md](CONTRIBUTING.md); не копіюйте їх сюди.

## Мова та безпека

Українська — канонічна мова документації й інженерних рішень WSM. Переклади, якщо вони потрібні, зберігаються поруч і не суперечать українському оригіналу.

Не запускайте APPLY, форматування, repartition, `guix system init` чи інші disk-writing дії на фізичному диску під час розробки. Для інсталяційного acceptance використовуйте disposable QEMU images. Не додавайте відомі паролі, секрети або приватні ключі в образи, source чи журнали. Preflight і звичайний hardware report мають залишатися read-only.

<!-- VOLNOST-AGENT-POLICY:BEGIN -->
## ВОЛЬНІСТЬ та походження — обов'язково перед роботою

**Наша підтверджена оригінальна авторська робота — під ВОЛЬНІСТЮ. Чужі твори — під власними ліцензіями їхніх правовласників.** Не проси власника повторювати це правило для кожного завдання.

Канон — п'ять речень у кореневому `LICENSE`. Цей текст не доповнювати й не переписувати без прямого рішення власника. Повне пояснення принципів, переваг, юридичних меж і процедур: [VOLNOST-POLICY.md](https://github.com/juv4uk/pravda/blob/master/VOLNOST-POLICY.md); міжрепозиторна політика: [VOLNOST-AND-AUTHORSHIP.md](https://github.com/juv4uk/ecosystem/blob/master/docs/policy/VOLNOST-AND-AUTHORSHIP.md).

**Переваги задуму:** коротка зрозуміла людська мова; пряме визнання користування, вивчення, зміни й творення нового; взаємність волі; свобода без панування; прагнення залишати наступникам більше можливостей і менше залежності; однаковий моральний принцип для автора й отримувача. Це переваги та цінності тексту, а не додаткові юридичні гарантії.

Кореневий `LICENSE` не означає, що кожен файл у дереві є авторським. Upstream, форки, дзеркала, vendor, бібліотеки, залежності, підмодулі, датасети, моделі, ваги, тексти, медіа й контент контриб'юторів зберігають власні LICENSE, SPDX, copyright, NOTICE та provenance. Не видаляй і не замінюй їх.

Не домислюй окремих умов щодо продажу чи форм комерційного розповсюдження, закритих похідних, субліцензування, атрибуції, патентів, гарантій, відповідальності, строку, території, припинення чи сумісності. П'ять речень не деталізують ці механізми. Не називай ВОЛЬНІСТЬ MIT/GPL/Apache, copyleft/non-copyleft, public domain, OSI-approved або стандартним SPDX license ID. `LicenseRef-Volnist` — custom SPDX LicenseRef, не стандартний ідентифікатор; використовуй його лише там, де він локально визначений і відповідає точному тексту LICENSE. Чернетки VEPL/HFL не є чинними умовами.

Перед копіюванням, перенесенням або релізом перевіряй походження конкретних файлів. Невідоме право чи джерело — `NOT_VERIFIED` / `BLOCKED`; не вгадуй і не перелiцензовуй. Ескалюй лише конкретну невирішену колізію авторства чи дозволу.

<!-- VOLNOST-AGENT-POLICY:END -->



## Ліцензія та походження — обов'язково

Канонічна політика власника: https://github.com/juv4uk/pravda/blob/master/docs/LICENSING-POLICY.md

- Наші підтверджено оригінальні авторські матеріали — під «ВОЛЬНІСТЮ». Сторонній код, upstream-файли, форки, імпортовані дерева, залежності, дані, моделі, ваги й інші запозичені матеріали залишаються під власними ліцензіями, copyright і NOTICE.
- Власник репозиторію або GitHub-акаунта, факт імпорту чи розміщення файла в нашому дереві не доводять авторство та право на переліцензування.
- Перед копіюванням встанови походження, версію джерела, точні умови LICENSE/NOTICE і межу авторської частини. У змішаному репозиторії не поширюй «ВОЛЬНІСТЬ» на все дерево автоматично.
- Зберігай upstream LICENSE, copyright, attribution, NOTICE та інші вимоги без змін. Не став LicenseRef-Volnist на сторонні файли.
- Невідоме походження або право = BLOCK. Не копіюй, не коміть і не публікуй, доки власник не вирішить питання.
- Канонічний LICENSE/VOLNOST.md незмінний без окремого прямого рішення. PACTA — етична філософія, не юридичний текст; VEPL 1.0 у pravda/license — не прийнятий експериментальний драфт, а не чинна ліцензія.
- Не заявляй OSI approval, SPDX listing чи автоматичну сумісність із GPL/MIT/Apache. Переваги «ВОЛЬНОСТІ» — короткість, зрозумілість, взаємність, свобода вивчати/змінювати/творити й недопущення панування; це етичні цінності, не гарантії неврегульованих юридичних умов.

### Особливе правило WSM Desktop

Застосовуй також docs/LICENSING.md та wsm/licenses.scm. LicenseRef-Volnist — власна локальна позначка для кореневого тексту, а не стандартний SPDX ID і не перекласифікація Guix, Calamares, Nonguix, Linux, драйверів, firmware або пакетів. Зберігай їхні власні ліцензії та notices.
