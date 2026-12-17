# Інсталятор у системі «Вишня»

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- **Стан:** активна FPC/UI інтеграція; повного production installer lifecycle ще немає.
- **Власник UI:** `ui/src/vy_install*.pas`.
- **Власники системних утиліт:** `tools/pascal/wsm_install.pas`, `wsm_preflight.pas`,
  `wsm_partition.pas`, `wsm_classify.pas`, `wsm_profile.pas`, `wsm_hwcheck.pas`.
- **Збірка UI:** `make -C ui`; нативні перевірки — `make -C tools/pascal <target>-selftest`.
- **Destructive APPLY:** вимкнений. Немає дозволу запускати partition, mkfs, mount або
  запис boot entries на реальний диск.

## Поточний контракт

Інсталятор — системне вікно «Вишні», а не окремий Calamares/Qt/Python frontend.
UI може показувати стан обладнання, обраний target, preview плану й причини відмови.
Дані для UI надходять через FPC-модулі; GUI не має самостійно складати shell-рядки,
відкривати block devices або виконувати системні команди.

| Частина | Активний власник | Межа |
| --- | --- | --- |
| Hardware report | `tools/pascal/wsm_hwcheck.pas` | read-only; фізичну підтримку не вигадує |
| Preflight | `tools/pascal/wsm_preflight.pas` | перевіряє умови до планування |
| Класифікація | `tools/pascal/wsm_classify.pas` | діагностика; не є дозволом на APPLY |
| Розкладка | `tools/pascal/wsm_partition.pas` | повертає план як дані; не пише на диск |
| Profile evidence | `tools/pascal/wsm_profile.pas` | частковий reader; SHA-256 перевірку делеговано |
| UI | `ui/src/vy_install*.pas` | preview і віконна взаємодія, без writer callback |

## Що ще не реалізовано

FPC profile reader не є повним JSON Schema validator та не перевіряє digest артефактів
самостійно. Пакет доказів не дає дозволу на виконання Scheme-профілю. Немає
підтвердженого destructive executor, повного target-bound authorization, recovery
journal або QEMU end-to-end acceptance для встановлення.

Тому UI не може повідомляти «готово до встановлення» лише на підставі наявності
плану чи hardware report. Невідомі поля й непідтверджені можливості лишаються
`NOT_VERIFIED`; відмова безпечніша за припущення.

## Джерело пакетів (#1651)

Модуль `tools/pascal/bazar_source.pas` читає теку носія або теку `bazar/` у `main` (її публікує CI)
(`index.txt`, `<nix32>.narinfo`, `nar/<id>.nar` або `nar/<id>.nar.xz`) і перевіряє всі пакети
маніфеста до першого запису: NarHash/NarSize, прив'язку 7 hex ID до вмісту, `package.card` (якщо є),
точні залежності й апаратний клас. Розгортання (`BazarSourceDeploy`) іде лише в порожнє сховище, у
порядку залежностей, і при збої знімає вже поставлене. Це логіка без вікна: вікно інсталятора
підключає її окремим кроком (#1654), фізичні диски вона не чіпає.

`Compression: xz` розпаковує `tools/pascal/bazar_xz.pas` (LZMA2 на чистому FPC, перевірки
none/CRC32/CRC64, багатоблокові потоки, межа виводу = NarSize з narinfo, словник до 256 МіБ).
Розпакований NAR лежить у scratch-теці, яку задає викликач (поза текою-джерелом); після відмови
вона порожня, після успіху `BazarSourceCleanup` знімає файли. FileHash/FileSize narinfo
звіряються з самим `.xz`, NarHash/NarSize з розпакованим NAR. Пакет без `package.card` (так
виглядають пакети кешу: bazar, fpc, kernel…) ставиться як є: без залежностей і клас v1.
Перевірка вручну: `make -C tools/pascal bazar-source`, далі
`bazar-source deploy ТЕКА SCRATCH 1 СХОВИЩЕ`: без ID розгортається все покоління з `ТЕКА/system.manifest`
([ADR 0036](decisions/0036-bazar-system-manifest.md)), з ID лише вибрані пакети з `index.txt`.

## План установки (#1652)

Модуль `tools/pascal/bazar_install_plan.pas` складає план установки з маніфеста як дані: ціль
лише файл-образ (блоковий пристрій відхиляється), підтверджені ідентичність цілі, прошивка й
клас процесора, розкладка, пакети в порядку розгортання, запис kernel-. Однакові входи дають
байт-ідентичний план із SHA-256. Згода прив'язана до ідентичності цілі й digest плану, фази йдуть
строго observe, plan, consent, apply, verify, а `InstallPlanMayApply` це єдині ворота перед
будь-яким записом (#1653). Модуль нічого не відкриває й не пише; вікно підключається в #1654.
Старий `vy_install_plan` (розкладка для перегляду) лишається, нова логіка його не дублює, а
користується тими самими розмірами.

## Записувач образу: GPT (#1653, зріз 1)

`tools/pascal/wsm_gpt_image.pas` пише GPT у файл-образ і окремо перевіряє його структуру:
захисний MBR, основна й резервна таблиці (128 записів), CRC32 заголовків і таблиць, ESP з
1 МіБ і розділ `/bazar` до останнього корисного LBA. Пристрої (`/dev`, `/proc`, `/sys`,
`\\.\`) відхиляються до відкриття, ціль мусить не існувати (навіть як битий символьний
зв'язок), образ готується у приватній теці `<шлях>.partial/` (0700), прив'язаній
до відкритого дескриптора каталогу; довіряємо лише каталогам, що належать root або
поточному користувачеві. Спільний запис групи/інших без sticky bit відхиляється.
Файл відкривається з `O_EXCL`/`O_NOFOLLOW`, перевіряється через `fstat`,
а публікується через `linkat` без заміни наявної цілі; на інших платформах запис і
перевірка відмовляють, доки не буде реалізовано рівноцінний безпечний шлях. GUID виводяться
з SHA-256 від seed, тож ті самі входи дають побайтово той самий образ.

- Самотест `make -C tools/pascal wsm-gpt-image-selftest`: CRC32 і GUID за векторами, відмови
  шляхів і записів, кожне окреме пошкодження структури (MBR, обидва заголовки, обидві
  таблиці, CRC, GUID, межі) і некоректні таблиці з чинними CRC.
- `tests/test-gpt-image.sh` звіряє образ із незалежними `sfdisk` (і `sgdisk`, якщо є).
- Службовий вхід `wsm-gpt-image make|verify` лише для збірки й CI, не інтерфейс для людини.

Не входить, лишається в #1653: FAT на ESP із ядром FPC, ФС усередині `/bazar` (чекає на
вибір у #1328: один формат, не два), атомарне перемикання покоління, під'єднання до
`InstallPlanMayApply` і вікна. Розділ `/bazar` поки має тип Linux filesystem data;
власного GUID типу ми не вигадуємо. Завантаження такого образу в QEMU не перевірялося
(`NOT_VERIFIED`).

## Перевірки

```sh
make -C ui
make -C tools/pascal wsm-hwcheck-selftest
make -C tools/pascal wsm-preflight-selftest
make -C tools/pascal wsm-classify-selftest
make -C tools/pascal wsm-partition-selftest
make -C tools/pascal bazar-source-selftest
make -C tools/pascal bazar-xz-selftest
make -C tools/pascal bazar-install-plan-selftest
```

Повну компіляцію Pascal-джерел виконує workflow **Free Pascal build**. Ці самотести
не доводять фізичну сумісність обладнання чи успішне встановлення. Для будь-якого
майбутнього writer потрібні окреме рішення власника, disposable QEMU image, точна
ідентичність target і перевірка postconditions. Фізичний диск не є тестовою ціллю.

## Пакети покоління у вікні (#1654)

`ui/src/vy_install_pkgs.pas` дає вікну список пакетів покоління: ідентифікатор і розмір кожного, число
пакетів і суму. Вікно нічого не читає з файлів: джерело це процедурний тип `TPkgSource` (без класів і динамічних
масивів, щоб не збільшувати базу «простої підмножини»), тож той самий код збирається в host і в ядро.
Host підставляє читач кешу, ядро поки не підставляє нічого, і вікно тоді мовчить про пакети.

Звіт, що не пройшов перевірки (порожній, повтор ID, нульовий або завеликий розмір, хибне покоління),
показується як «Пакетів нема» з причиною, а не як список. Список показується під кроком «Згода» й
**не змінює** дозвіл на перехід: це лише показ, дозвіл на запис дають план і згода (#1652).
Самотест: `ui/tests/vy_install_pkgs_selftest.lpr` (ui-core CI). Еталонних кадрів цього кроку ще
нема: вони потребують сеансу `.replay` з підставленим провайдером, це наступний крок #1654.

**Host-читач.** `ui/src/vy_install_pkgs_host.pas` (поза графом ядра) читає теку з `system.manifest`
(checkout `bazar/` або носій) і через `BazarSourceSurveyDir` зводить її до звіту. Підключається
змінною середовища `WSM_BAZAR_SOURCE=ТЕКА` для `vyshnia-m0`; без неї вікно мовчить про пакети.
Це **огляд**, а не перевірка: звіряються манифест, `index.txt`, narinfo і файл передачі
(`FileHash`/`FileSize`), але NAR не розпаковується й `NarHash` не звіряється. Повну перевірку
з розпаковкою робить `BazarSourceVerify` перед розгортанням (для fpc це хвилини), вікно її не
запускає. Теку читаємо один раз за підключення. Самотест: `ui/tests/vy_install_pkgs_host_selftest.lpr`.

## Історія

Раніше планувались Python-модулі `wsm_install/`, `wsm_hwcheck/`, Guix-пакет
`wsm-tools`, shell launchers і Calamares job. Увесь цей runtime видалений.
Архітектурні нотатки про нього збережені як історія в [INSTALLER.md](INSTALLER.md),
але старі шляхи не є compatibility API й не повинні відновлюватися.
