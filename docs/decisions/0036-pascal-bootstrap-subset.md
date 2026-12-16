# ADR 0036: Bootstrap-підмножина Pascal

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->
<!-- SPDX-FileCopyrightText: 2026 Vyshnia authors -->

- Статус: **запропоновано** (`proposed`); статус змінює власник.
- Дата: 2026-12-16
- Канонічне завдання: [#1803](https://github.com/juv4uk/wsm-desktop/issues/1803)
- Пов'язане: [ADR 0032](0032-fpc-kernel.md), [ADR 0033](0033-hardware-oriented-system.md), [FPC-ONLY-BUILD.md](../FPC-ONLY-BUILD.md)
- Базовий зріз аудиту: `main@d5b6753a4d3b1150a2bcbc4fe7e819eb00e98fa0`

## Контекст

FPC залишається основним компілятором системи. Мета цього дослідження — не замінити FPC і не реалізувати його заново, а зменшити довіру до bootstrap-ланцюжка та виділити вузьке ядро Pascal, яке можна незалежно розібрати, реалізувати й перевірити.

Треба розділяти три різні твердження:

1. **FPC-only build**: активні модулі зібрані Free Pascal із підготовленого toolchain.
2. **Compiler rebuild**: закріплений source tree FPC зібраний іншим, явно визначеним Stage 0.
3. **Bootstrap/self-hosting**: незалежний компілятор вузької підмножини збирає себе в наступному поколінні.

Перше вже має окремий build path. Воно саме по собі не доводить друге чи третє. Наявний [FPC-only build](../FPC-ONLY-BUILD.md) прямо називає себе assembly path, а не zero-to-bootstrap.

## Аудит toolchain

На базовому зрізі встановлено:

| Рівень | Фактичний стан | Межа доказу |
| --- | --- | --- |
| Stage 0 для native FPC | Workflow `.github/workflows/fpc-package.yml` встановлює Ubuntu-пакет `fp-compiler-3.2.2` та перевіряє `fpc -iV = 3.2.2`. | Версія перевірена; точна версія apt-пакета, походження конкретного бінарника й digest Stage 0 у workflow не закріплені. **NOT_VERIFIED** на рівні байтів seed. |
| FPC source | `tools/pascal/fpc-trunk.lock`: FPC 3.3.1, upstream commit `9f09d0a4273d3a5430196b8404a32978938af0c1`. | Source commit закріплений повним SHA; підпис/атестацію upstream commit окремо не доведено. |
| Stage 1 | `scripts/build-fpc-package.sh` виконує `make all` під Stage 0, отримує `src/compiler/ppcx64`, а потім використовує цей компілятор для `make install`. | Доведений build/install path. Це ще не окрема чиста Stage 2 перебудова compiler tree із порівнянням поколінь. |
| Stage 2 | Немає окремого кроку, який повторно будує той самий compiler source tree новим Stage 1 з чистого output і порівнює результат. | **NOT_VERIFIED / не реалізовано**. |
| Embedded FPC | `kernel/toolchain.lock`: compiler `3.3.1-22746-gd180d7182c`, source label `d180d7182c`, archive SHA-256 `e1c7a48b8ad96be20af74706418992b9a7cd379afe0e714e8153d482b35557f6`. | Archive digest pinned; source commit записаний лише коротким ідентифікатором. Це окремий artifact від native source lock вище. |
| Повна збірка системи | `scripts/build-fpc-system.sh` приймає native FPC та embedded compiler/RTL як явні входи. | Працездатний assembly path не дорівнює self-hosted bootstrap. |

Не можна мовчки прирівнювати native FPC source pin до embedded FPC: вони мають різні source identifiers і різні артефакти. Поточні lock-файли в межах цього ADR не змінюються. Так само не вводимо C/TCC, Mes або Guix у runtime активної системи.

## Аудит кандидатів на підмножину

Переглянуто реальні leaf-модулі ядра, UI та Bazar на базовому commit.

| Модуль | Спостережені конструкції | Висновок |
| --- | --- | --- |
| `kernel/src/wsm.memmap.pas` | `unit/interface/implementation`, `record`, скаляри, `PByte`, `PtrUInt`, арифметика, `while`, `case`, функції з `out`, явні перевірки меж. Немає `uses`, керованих рядків, класів чи винятків. | Найкращий перший кандидат. Але typed-pointer arithmetic, `High`, `Inc` та `Exit(value)` треба окремо формалізувати або переписати. |
| `kernel/src/wsm.cpu.pas` | `record`, фіксований масив `array[0..11] of Char`, цілочислові маски, функції, `for/while/if`, inline `asm` із clobber list. | Кандидат із target-specific асемблерним розширенням; сам `asm` не входить у першу переносиму граматику. |
| `ui/src/vy_frame.pas` | `record`, але також dynamic arrays `array of Byte`, `TRegion`, `SetLength`, `Copy`, `Math`, open array of strings. | Не належить до strict nucleus без окремої моделі пам'яті та рядків. |
| `ui/src/vy_blit.pas` | Записи, typed pointers, цикли, integer arithmetic; залежить від `vy_frame`. | Сам код близький до ядра, але його транзитивний dependency graph поки не є subset-clean. |
| `tools/pascal/bazar_sha256.pas` | Статичні масиви й цілочислова SHA-256 логіка; оболонка має `Classes`, `TStream`, `TMemoryStream` і `string`. | Можливий кандидат після відділення алгоритму від потокового I/O та hex/string API. |
| `tools/pascal/bazar_nar.pas` | `SysUtils/Classes`, `TStream`, dynamic strings, `TStringList`, `ENar = class(Exception)`, `raise`, `try..finally/except`, файловий I/O. | Не належить до strict nucleus; залишається FPC-рівнем. |

Цей список не доводить, що всі модулі UI або Bazar не можна буде адаптувати. Він лише показує, де проходить межа на перевірених прикладах.

### Наявний subset ratchet

`tools/pascal/wsm_pascal_subset.pas` уже запускається в FPC CI як `pascal-subset-selftest`. Він рахує входження п'яти підрядків (`string`, `array of`, `try`, `TStringList`, `class`) у безпосередніх `ui/src/*.pas` і забороняє перевищувати baseline.

Це корисний ratchet для зменшення технічного боргу, але **не лексер, не парсер і не перевірка граматики**: пошук підрядків також бачить коментарі й літерали, не розпізнає межі токенів та не аналізує `.pp/.lpr`, залежності або семантику типів. Його не можна називати доказом subset-conformance.

## Пропозиція: strict bootstrap nucleus v0

Наведений нижче профіль — робоча пропозиція для аудиту та тестового corpus, а не прийнятий мовний контракт.

### Дозволити

- Модулі `unit` з `interface` та `implementation`; граф `uses` ациклічний.
- `const`, `type`, `var`, звичайні `procedure` та `function`; параметри тільки для unmanaged типів.
- Скаляри з зафіксованою шириною: `Byte`, `Word`, `LongWord`, `QWord`, `LongInt`, `Int64`, `Boolean`, `Char`; `Pointer`, typed pointers і `PtrUInt` лише з узгодженою моделлю цілі.
- Переліки, прості `record`, масиви **фіксованої** довжини.
- Цілочислова арифметика, порівняння, `and/or/xor/not/shl/shr`.
- `begin/end`, `if/then/else`, `case`, `while`, `for/to/downto`, `repeat/until`.
- Явні процедури перевірки/помилок через Boolean або status enum; жодної прихованої обробки винятків.

### Заборонити в strict nucleus v0

- Класи, Object Pascal objects, interfaces, inheritance, virtual/dynamic methods, properties, constructors.
- Exceptions, `raise`, `try..except`, `try..finally`.
- Generics, helpers, operator overloading, overload resolution, RTTI, variants.
- Managed `string`, AnsiString, UnicodeString, dynamic/open arrays, `array of`, `set`.
- Float types, implicit heap allocation, `new/dispose`, closures і procedural variables.
- SysUtils/Classes/Math, `TStream`, `TStringList` та інші RTL I/O/runtime APIs.

### Поки не включати до граматики

Inline `asm`, typed-pointer arithmetic як неявне розширення, `Exit(value)`, неявний enum/record layout, calling conventions та compiler directives, що впливають на ABI. Для них спершу потрібні fixtures і точне зіставлення з FPC. Асемблер залишити окремою явно позначеною target-specific межею, а не прихованою частиною переносимого ядра.

## Семантика, яку треба закріпити перед code generation

- Точні ширини й signedness усіх скалярів, розмір `Pointer/PtrUInt` для кожної цілі.
- Розкладка `record`: alignment, padding, packing і порядок полів.
- Розмір та ordinal layout enum; enum не перетворювати на ABI тип без fixture.
- Виклик процедур: розміщення параметрів, `const/var/out`, результат функції, stack alignment, callee/caller-saved registers.
- Overflow, shift count, ділення на нуль, межі масивів, pointer provenance та арифметика адрес.
- Початкові значення глобальних і локальних змінних; локальна пам'ять не вважається нульовою без явної гарантії.
- Точний перелік compiler intrinsics: наприклад, `SizeOf`, `High/Low`, `Inc/Dec`; кожен має мати фіксовану семантику.

Сумісність із FPC означає, що fixtures компілюються тим самим source syntax і дають узгоджені результати. Вона **не** означає, що FPC не генерує додаткових інструкцій або runtime calls.

## Доказ відсутності непогодженого runtime

Для кожної цілі окремо потрібні:

1. exact compiler version/source pin та flags;
2. assembler/listing для fixtures;
3. object symbol table й список undefined symbols;
4. allowlist допустимих compiler/runtime symbols;
5. перевірка, що strict ядро не тягне memory manager, string manager, exception runtime або unit initialization поза оголошеним контрактом.

Заявляти «кожен рядок напряму відповідає інструкціям CPU» не можна без такого аналізу. Prologue/epilogue, перевірки й lowering є частиною коду компілятора; твердження стосується лише перевіреної конфігурації та точного артефакту.

## План реалізації

1. **Provenance gate:** закріпити точний Stage 0 package/version/digest, host, binutils, RTL, flags і source pins. Чинні FPC locks не змінювати без окремого рішення.
2. **Stage 1/2:** зібрати pinned FPC зі Stage 0; потім із чистого каталогу повторно зібрати той самий source tree через Stage 1. Спершу порівнювати compiler identity та semantic corpus; bit-for-bit equality вимагати лише після пояснення nondeterministic fields.
3. **Corpus:** позитивні fixtures для дозволених конструкцій і негативні fixtures для кожного забороненого класу; додати layout/calling-convention tests.
4. **Lexer/parser prototype:** окремий маленький parser, який приймає тільки формальну граматику, точно вказує byte/line/column і fail-closed відхиляє невідоме. На цьому етапі це parser, а не компілятор.
5. **Independent code generator:** тільки після узгодження AST, типів, layout, ABI й semantic corpus. Першою ціллю є один narrow kernel leaf module, а не FPC/Bazar цілком.
6. **Self-hosting:** дві послідовні незалежні генерації subset compiler на однакових fixtures; точні hashes, компіляторні ідентичності та межі evidence.

Кількість рядків майбутнього компілятора не задавати наперед: 2–4 тисячі — гіпотеза до вимірювання, а не критерій архітектури.

## Межі

- FPC залишається основним компілятором решти системи.
- Не змінювати `tools/pascal/fpc-trunk.lock` або `kernel/toolchain.lock` цим ADR.
- Не називати поточний subset ratchet парсером або доказом граматичної сумісності.
- Не додавати C/TCC/Mes/Guix у runtime активної системи; будь-який seed compiler є окремим pinned research input.
- Не змінювати статус цього ADR на `accepted`: це право власника.
- До виконання критеріїв Issue #1803 стан bootstrap-from-seed та self-hosting залишається **NOT_VERIFIED**.

## Прототип лексера: перший executable крок

У межах PR #1811 додано модуль tools/pascal/wsm_pascal_lexer.pas та самотест tools/pascal/wsm_pascal_lexer_selftest.pas. Це вузький FPC-прототип лексичного шару, а не parser чи compiler.

- Повертає типізовані токени: identifier, keyword, integer, string, symbol та eof; зберігає початковий lexeme.
- Координати — однобазові рядок і байтова колонка; CRLF рахується як один перехід рядка.
- Розпізнає ASCII-ідентифікатори, регістронезалежні ключові слова, десяткові й $-hex цілі числа, Pascal-рядки з подвоєною лапкою, //, brace та parenthesis comments.
- Fail-closed відхиляє compiler directives, вкладені/незакриті block comments, real literals, некоректні hex-літерали, newline/NUL у рядках, не-ASCII байти поза рядками та невідомі символи.
- Позитивний і негативний корпус запускається через make -C tools/pascal pascal-lexer-selftest у чинному workflow Free Pascal build.

Лексер навмисно не визначає типи, precedence, граматику декларацій, ABI або семантику пам'яті. Відповідність FPC синтаксису ще не заявляється: для цього потрібні окремі fixtures. Наступний крок — parser із fail-closed граматикою, не code generation.

## Прототип parser-а: вирази й оператори

Наступний executable шар додано в PR #1811:

- `tools/pascal/wsm_pascal_parser.pas` — recursive-descent parser поверх власного lexer-а;
- `tools/pascal/wsm_pascal_parser_selftest.pas` — позитивні й негативні тести;
- `make -C tools/pascal pascal-parser-selftest` — окрема ціль, підключена до workflow Free Pascal build.

Поточна граматика parser-прототипу охоплює вирази з базовими рівнями пріоритету (унарні, множення/ділення/AND/зсуви, додавання/OR/XOR, порівняння), виклики, індексацію, поля й розіменування; оператори `begin/end`, присвоєння, виклик процедури, `if/then/else`, `while/do`, `repeat/until`, `for/to/downto` та `case/of` із кількома мітками, `else` або `otherwise`.

Мітки `case` зараз синтаксично обмежені цілими, рядковими та ідентифікаторами констант, `true/false`; знак дозволено лише перед цілим літералом. Типову сумісність міток, їхню унікальність і згортання констант parser не перевіряє.

Це parser-перевірка синтаксису без AST/codegen і без аналізу типів. Він **ще не розбирає** заголовки `unit`, секції `interface/implementation`, декларації `const/type/var` і підпрограми; ці конструкції не можна вважати підтриманими. Непідтриманий statement відхиляється, а не пропускається. Усі діагностики мають однобазові рядок і байтову колонку.


