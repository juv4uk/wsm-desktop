# Cuirass: збірка всередині Guix

<!-- SPDX-License-Identifier: LicenseRef-Volnist -->

- Історичний факт: **локальний WSL2 Cuirass 1.3.7 працював 2026-11-28** і зібрав wsm-tools.
- Поточний інтеграційний стан: **NOT_REGISTERABLE / NOT_RUN** для сучасного ISO jobset до завершення owner-signed WSM Channel Phase B.
- Файли: [`ci/cuirass/specs.scm`](../ci/cuirass/specs.scm), [`ci/cuirass/images.scm`](../ci/cuirass/images.scm), [`ci/cuirass/service.scm`](../ci/cuirass/service.scm)

## Поточний стан інтеграції (2026-12-14)

У дереві main Cuirass jobset для сучасного WSM ISO **не реєструється**. Специфікація використовує fail-closed placeholder OWNER_SIGNED_WSM_COMMIT_REQUIRED; він не є commit SHA. До owner-signed introduction, .guix-authorizations, публічного keyring і успішного звичайного guix git authenticate не реєструвати jobset та не обходити перевірку автентифікації.

Канонічний job обмежений одним custom Minimal Live ISO derivation для x86_64-linux. Broad build '(channels wsm)' та package job вимкнені до окремого рішення #367. Source/Guix evaluation лише знижує вираз до derivation; це не ISO build, registration, boot або hardware acceptance.


## Навіщо другий конвеєр

Cuirass — це власний CI GNU Guix. Він не замінює GitHub Actions і не дублює його: вони доводять різні речі.

| Що | Хто доводить |
| --- | --- |
| Образ збирається з зафіксованих каналів | **обидва** — і Cuirass, і workflow |
| Образ завантажується в BIOS і UEFI | **тільки** workflow (QEMU) |
| Інсталятор у носії запускається | **тільки** workflow |
| Локальна збірка derivation | **Cuirass** |
| Публічна видача substitutes | окремий guix publish, signing/trust/hosting policy |

Cuirass оцінює й будує Guix derivations у власному store. Сам факт успішної збірки **не означає**, що substitutes вже доступні іншим: для цього потрібен окремий guix publish endpoint, підписування NAR, правила довіри клієнтів, мережевий доступ, retention і custody ключа. Цей публічний сервіс тут не налаштований.

## ISO job і межі доказу

ci/cuirass/images.scm використовує pinned image->job API та iso9660-image, щоб згенерувати Cuirass job для того самого типу ISO, що очікується релізним процесом. Pinned Guix evaluation перевіряє module/service/job lowering до derivation; він **не будує** сам ISO. Реальний Cuirass build, QEMU BIOS/UEFI boot, робота інсталятора й фізичне H170 приймання — окремі етапи з окремими доказами.

## Host service

ci/cuirass/service.scm — фрагмент для окремого Guix build host, а не компонент desktop/live image. Він використовує pinned (gnu services cuirass), immutable local-file specs input та loopback localhost:8081. local-file резолвить шлях від робочого каталогу, тому evaluation фрагмента виконується з кореня checkout.

**Не запускайте production cuirass register із цим jobset до завершення Phase B.** Placeholder навмисно не є дійсним commit; це захист від випадкового підключення рухомої гілки. UI Cuirass не має вбудованої автентифікації: не відкривати 8081 публічно.

## Локальна build farm на Ubuntu 24.04 WSL2

Розгорнуто 2026-11-28 (EET) без Guix System, без `guix system reconfigure`, без remote builders.

### Фактичні компоненти

| Компонент | Стан |
| --- | --- |
| Ubuntu | 24.04.5 LTS, ядро `6.18.58.1-microsoft-standard-WSL2`, systemd `running` |
| Ресурси | 4 × Intel Core i5-6400, 16 GB RAM, 827 GB вільно на `/` |
| Системний GNU Guix | `/usr/local/bin/guix` → 1.5.0 (`guix` у PATH — з Nix, не використовується) |
| `guix pull` | Автентифікований канал `guix` на commit `4a10484454a376234d4f8603ba3bea93f51314e6` |
| `guix-daemon` | `active`, непривілейований `guix-daemon` (UID 999), socket `0666`, substitute-сервери Bordeaux + ci.guix.gnu.org |
| PostgreSQL | 16.15 з APT, cluster `16/main online`, Unix socket `/var/run/postgresql`, peer auth |
| Cuirass | **1.3.7** з офіційного Guix-каналу (pinned `4e5195be…`), профіль `/var/lib/cuirass/profile` |
| Сервісний користувач | `cuirass:cuirass`, home `/var/lib/cuirass`, shell `/usr/sbin/nologin` |
| Nix | `nix (Nix) 2.35.4`, не змінювався |

### systemd та шляхи

- `/etc/systemd/system/cuirass-register.service` — `cuirass register` із `-S /etc/cuirass/specifications.scm`, `-D 'dbname=cuirass host=/var/run/postgresql'`, `--interval=300`, `--threads=1`, `--parallel-evaluations=1`, `--fallback`, TTL 30d/60d/24m/4w (`24m` у Cuirass означає 24 місяці — у журналі `62208000s`).
- `/etc/systemd/system/cuirass-web.service` — `cuirass web` на `127.0.0.1:8081`, два потоки.
- Обидва: `User=Group=cuirass`, `CUIRASS_STATE_DIRECTORY=/var/lib/cuirass`, `XDG_CACHE_HOME=/var/cache/cuirass`, `Restart=on-failure`, journald.
- `/etc/cuirass/specifications.scm`, `/etc/cuirass/parameters.scm` (без секретів).
- `/var/lib/cuirass/profile` — стабільний профіль Cuirass; `/var/lib/cuirass/run/cuirass/bridge` — bridge до register.
- `/var/cache/cuirass/guix/checkouts` — Git-кеш каналів (Cuirass 1.3.7 бере `$XDG_CACHE_HOME/guix/checkouts`, а не `--cache-directory`).
- GC roots: `/var/guix/gcroots/profiles/per-user/cuirass/cuirass`.

### Специфікація історичного запуску (2026-11-28)

Наведений нижче jobset є **історичним** і відповідає саме тому локальному прогону, а не поточній production-специфікації. Він споживав гілку channel/wsm-guix і WSM commit bb51f4979c8fd9853f70755f6d23b4097c0b1157. Не використовувати цей старий приклад для реєстрації поточного jobset.

### Команди

```sh
# статус
systemctl status cuirass-register.service cuirass-web.service
curl -sS 'http://127.0.0.1:8081/api/evaluations?spec=wsm-tools&nr=10'
curl -sS 'http://127.0.0.1:8081/api/latestbuilds?nr=10'
curl -sS 'http://127.0.0.1:8081/api/queue?nr=10'

# ручний evaluation
curl -X POST http://127.0.0.1:8081/jobset/wsm-tools/hook/evaluate

# перезапуск і журнали
sudo systemctl restart cuirass-register.service cuirass-web.service
journalctl -u cuirass-register.service -f
journalctl -u cuirass-web.service -f

# база
sudo -u postgres psql -d cuirass -c 'SELECT id, specification, status FROM builds ORDER BY id DESC LIMIT 10;'
```

API 1.3.7 — Hydra-подібний: `/api/jobs`, `/api/evaluations?spec=…&nr=…`, `/api/latestbuilds?nr=…`, `/api/queue?nr=…` (параметр `nr` обов'язковий); окремий evaluation — `/api/evaluation?id=…`.

### Спостереження за сервісами

- Після старту `cuirass-register.service` написав `opening bridge socket at /var/lib/cuirass/run/cuirass/bridge`, `builds will be made via the local build daemon`, створив схему БД (13 таблиць) і зареєстрував jobset `wsm-tools`.
- `cuirass-web.service` слухає тільки `127.0.0.1:8081`; `curl http://127.0.0.1:8081` → `HTTP 200`.
- Під час одночасного перезапуску обох юнітів веб один раз вийшов із кодом 1, бо bridge register ще не був готовий. `Restart=on-failure` підняв його через 10 с; повторний `curl` знову дав `HTTP 200`. Це спостереження auto-recovery, а не ознака стабільності конфігурації.
- `cuirass register --check` до запуску дав `all good!` (з harmless warning про deprecated `load*`).

### Контрольний evaluation 2026-11-28 (EET)

- POST `/jobset/wsm-tools/hook/evaluate` о `10:42:17 EET` → `HTTP 200`; evaluation стартував після того, як Cuirass дістав checkout'и `guix 4e5195be20d9b124df8a8bb69213412236e4668e` і `wsm bb51f4979c8fd9853f70755f6d23b4097c0b1157` о `10:58:19 EET`.
- Evaluation `id=1` завершився `status=0` (`succeeded`) о `11:03:15 EET`; лог — `/var/lib/cuirass/log/cuirass/evaluations/1.gz` (3166 bytes).
- Він зареєстрував рівно 1 build і створив GC root `/var/guix/gcroots/profiles/per-user/cuirass/cuirass/amymd5gpav29pikml7wi6kqs8nyqp52v-wsm-tools-0.1.0-rc6.drv`.
- Build `id=1` (`wsm-tools.x86_64-linux`) завершився `status=0` о `11:03:41 EET`. У журналі register видно `build started` → `build succeeded` для `module-import-compiled` і `amymd5…wsm-tools-0.1.0-rc6.drv`.
- Output: `/gnu/store/j31f07cbvycl9a4byfz9mp2d52vhk8rm-wsm-tools-0.1.0-rc6`; у ньому є `bin/wsm-hwcheck`, `bin/wsm-install` і `LicenseRef-Volnist.txt`. `guix size` для цього output → 385.0 MiB (pinned Guix 4e5195b; попередній source-tree build під системним Guix 1.5.0 дав 452.3 MiB — це різні derivations, не суперечність).
- Лог складання: `/var/log/guix/drvs/am/ymd5gpav29pikml7wi6kqs8nyqp52v-wsm-tools-0.1.0-rc6.drv.gz`; він закінчується успішними фазами `install-license-files`, `reset-gzip-timestamps`, `compress-documentation`.
- GC roots після build: derivation, `module-import-compiled` і сам output — усі в `/var/guix/gcroots/profiles/per-user/cuirass/cuirass`.
- Після `systemctl restart cuirass-register.service cuirass-web.service` обидва сервіси знову `active`, `HTTP 200`, API повертає ті самі evaluation/build, а БД має `evaluations=1`, `builds=1`, `checkouts=2`, `jobs=1`. `/api/queue?nr=10` → `[]`.

### Резервні копії

Перед записом у `/etc` створено `/var/backups/cuirass-20261128-083405`. На момент встановлення `/etc/cuirass`, `/var/lib/cuirass`, `/var/cache/cuirass` і systemd-юнітів Cuirass не існувало, тому копіювати було нічого; каталог створено для майбутніх змін. Жодну наявну базу чи конфігурацію не перезаписано.

## Що це **не** доводить

- **Не завантажує образ.** У Cuirass немає кроку QEMU, тому зелений job означає «closure збирається», а не «носій стартує».
- **Не перевіряє інсталятор.** Маркер `WSM_INSTALLER_OK` друкує гостя, а гостя тут немає.
- **Не замінює приймання.** Вердикт релізу формується з BIOS/UEFI-свідчень, яких Cuirass не створює.

Тому в матриці вище й стоїть «тільки workflow»: спокуса назвати зелений Cuirass доказом завантаження — саме та підміна, від якої проєкт застерігає.

## Розділений статус доказів

- **Historical local Cuirass registration/evaluation/build:** PASS для wsm-tools на старому WSM commit bb51f497... 2026-11-28; деталі, logs, GC roots і output наведені вище.
- **Current-main authenticated WSM registration:** NOT_VERIFIED / NOT_REGISTERABLE до owner-signed Phase B та звичайного guix git authenticate.
- **Current Minimal Live ISO job registration/build:** NOT_RUN; pinned Guix evaluation перевіряє лише job/service lowering до derivation.
- **Public substitute serving:** NOT_ESTABLISHED; потрібен окремий guix publish дизайн і policy, підпис/ключі, client trust, мережа та retention.
- **QEMU BIOS/UEFI, installer і native H170/GP107:** окремі release/runtime acceptance gates.

Історичний зелений wsm-tools build не є доказом сучасного ISO jobset або release readiness. Вебінтерфейс Cuirass лише показує дані; build evidence — точні input commits, derivation, log і output у /gnu/store.

## Що було виправлено після звірки з посібником

Перша редакція цих файлів була написана «на віру» і містила чотири помилки, які виявила звірка з офіційними джерелами:

| Було | Стало |
| --- | --- |
| `(wsm ci images)` — модуль не резолвився, файл лежить у `ci/` | `(ci cuirass images)` — namespace збігається з шляхом |
| `(operating-system-image os #:target system)` — такої процедури немає | `(system-image image)` у монадичному store, без `#:target` |
| `(assq-ref arguments 'system)` — Cuirass передає `systems`, список | `(assq-ref arguments 'systems)` |
| `(gnu services ci)` — там Laminar і Forgejo | `(gnu services cuirass)` |

Плюс `use-substitutes?` — не поле `cuirass-configuration`, і `load` з `/run/current-system` не працює в пісочниці збірки, тому специфікації вбудовані як gexp.

Це і є причина, чому файли такого роду не можна писати без джерела: кожна з чотирьох помилок дала б збій лише в момент запуску, на машині, де Guix є, — тобто не в того, хто писав.

Це історія попередніх виправлень. Поточний source slice додатково переходить на pinned ISO job API та залишає production registration fail-closed до завершення Phase B.
