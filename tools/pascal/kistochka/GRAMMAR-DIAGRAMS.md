# Синтаксичні діаграми Вірта для підмножини Кісточки

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Документ-власник: [README Кісточки](README.md), розділ "Перший профіль граматики".
Там само - та сама граматика в записі EBNF. Тут вона ж, але діаграмами: у формі,
яку Ніклаус Вірт увів для Pascal і Oberon, де керування читається очима, а не
розбирається з дужок.

Діаграму читають за рухом зліва направо. Розгалуження - вибір, зворотна стрілка -
повтор, обхід зверху - необов'язкова частина.

## Джерело

```
source ──┬── program ──┬──>
         └── unit ─────┘
```

## Програма

```
program ──> "program" ──> identifier ──> ";" ──┬─> uses ─┬─> declarations ──> compound ──> "." ──>
                                               └─────────┘
```

## Модуль

```
unit ──> "unit" ──> qualified-name ──> ";" ──> "interface" ──┬─> uses ─┬─> declarations ──>
                                                             └────────┘
     ──> "implementation" ──┬─> uses ─┬─> declarations ──> "end" ──> "." ──>
                            └────────┘
```

## Список модулів

```
uses ──> "uses" ──> qualified-name ──┬──────────────────────┬──> ";" ──>
                                     └─<─ "," ── qualified-name <─┘
```

## Оголошення

```
declarations ──┬──<──┬─┬─ const-section ─┬─>
               │     │ ├─ type-section ──┤
               │     │ ├─ var-section ───┤
               │     │ └─ routine ───────┘
               └─────┘
```

Порожні оголошення дозволені: стрілка повернення обходить усі варіанти.

## Сталі

```
const-section ──> "const" ──> identifier ──┬─> ":" ──> type-spec ─┬─> "=" ──> const-value ──> ";" ──┬─>
                                           └─────────────────────┘                                   │
                              └─<───────────────────────────────────────────────────────────────────┘
```

## Типи

```
type-section ──> "type" ──> identifier ──> "=" ──> type-spec ──> ";" ──┬─>
                                                                       │
                    └─<─────────────────────────────────────────────────┘
```

## Змінні

```
var-section ──> "var" ──> identifier-list ──> ":" ──> type-spec ──┬─> "=" ──> expression ─┬─> ";" ──┬─>
                                                                 └──────────────────────┘         │
                    └─<───────────────────────────────────────────────────────────────────────────┘
```

## Підпрограма

```
routine ──> ┬─ "procedure" ─┬─> identifier ──┬─> parameters ─┬─> ┬─> ":" ──> type-spec ─┬─> ";" ──>
            └─ "function" ──┘                └───────────────┘    └─────────────────────┘
     ──> declarations ──> compound ──> ";" ──>
```

## Параметри

```
parameters ──> "(" ──┬──────────────────────────────────────────┬──> ")" ──>
                     └─> parameter ──┬─────────────────────────┬─┘
                                     └─<─ ";" ── parameter <───┘

parameter ──┬─ "const" ─┬─> identifier-list ──> ":" ──> type-spec ──>
            ├─ "var" ───┤
            ├─ "out" ───┤
            └───────────┘
```

## Тип

```
type-spec ──┬─ identifier ─────────────────────────────────────────────────┬─>
            ├─ builtin-type ───────────────────────────────────────────────┤
            ├─ "^" ──> type-spec ──────────────────────────────────────────┤
            ├─┬─ "packed" ─┬─> "array" ──> "[" ──> bound ──> ".." ──> bound ──> "]" ──> "of" ──> type-spec ─┤
            │ └────────────┘                                                                                │
            ├─┬─ "packed" ─┬─> "record" ──> field-declarations ──> "end" ───────────────────────────────────┤
            │ └────────────┘                                                                                │
            └─ "(" ──> identifier ──┬───────────────────────────────┬──> ")" ─────────────────────────────┘
                                    └─<─ "," ── identifier <─────────┘
```

## Складений оператор

```
compound ──> "begin" ──┬───────────────────────────┬──> "end" ──>
                       └─> statement ──┬───────────┬┘
                                       └─ ";" ─<───┘
```

## Оператор

```
statement ──┬─ compound ─────────┬─>
            ├─ assignment ───────┤
            ├─ call ─────────────┤
            ├─ if ───────────────┤
            ├─ while ────────────┤
            ├─ for ──────────────┤
            ├─ repeat ───────────┤
            ├─ case ─────────────┤
            ├─ try-statement ────┤
            └─ restricted-asm ───┘
```

## Вставка асемблера

```
restricted-asm ──> "asm" ──┬─────────────────────────────────────┬──> "end" ──>
                            └─> ┬─ simple-instruction ─┬─<────────┘
                                └─ local-label ────────┘
```

## Спробуй-нарешті

```
try-statement ──> "try" ──┬───────────────────────────┬──> "finally" ──┬───────────────────────────┬──> "end" ──>
                          └─> statement ──┬───────────┬┘               └─> statement ──┬───────────┬┘
                                         └─ ";" ─<───┘                                 └─ ";" ─<───┘
```

## Вираз

```
expression ──> simple-expression ──┬───────────────────────────────────┬─>
                                   └─ relational-op ── simple-expression┘

simple-expression ──┬─ "+" ─┬─> term ──┬───────────────────────────────────┬─>
                    ├─ "-" ─┤          └─<─ ("+"|"-"|"or"|"xor") ── term <──┘
                    └───────┘

term ──> factor ──┬───────────────────────────────────────────────────────┬─>
                  └─<─ ("*"|"div"|"mod"|"and"|"shl"|"shr") ── factor <────┘

factor ──┬─ "not" ──> factor ─────────────────────────────┬─>
         ├─ "@" ──> designator ───────────────────────────┤
         ├─ designator ───────────────────────────────────┤
         ├─ integer ──────────────────────────────────────┤
         ├─ character ────────────────────────────────────┤
         ├─ boolean ──────────────────────────────────────┤
         ├─ "nil" ────────────────────────────────────────┤
         ├─ builtin-type ──> "(" ──> expression ──> ")" ──┤
         └─ "(" ──> expression ──> ")" ───────────────────┘
```

## Джерело в коді

Кожна продукція має процедуру розбору. Якщо діаграма й код розійдуться, правий код -
тому таблиця нижче і є справжня адреса правила. Перевіряється `grammar_check.lpr`.

| продукція | процедура | рядок |
|---|---|---|
| `Program` | `ParseProgram` | 1919 |
| `Unit` | `ParseUnit` | 1934 |
| `Uses` | `ParseUses` | 209 |
| `QualifiedName` | `ParseQualifiedName` | 199 |
| `Declarations` | `ParseDeclarations` | 1351 |
| `ConstSection` | `ParseConstSection` | 633 |
| `TypeSection` | `ParseTypeSection` | 678 |
| `VarSection` | `ParseVarSection` | 720 |
| `Routine` | `ParseRoutine` | 1142 |
| `Parameters` | `ParseParameters` | 755 |
| `TypeSpec` | `ParseTypeSpec` | 347 |
| `RecordFields` | `ParseRecordFields` | 307 |
| `ArrayBounds` | `ParseArrayBounds` | 236 |
| `IdentifierList` | `ParseIdentifierList` | 222 |
| `Compound` | `ParseCompound` | 1119 |
| `StatementSequence` | `ParseStatementSequence` | 1663 |
| `Statement` | `ParseStatement` | 1905 |
| `StatementBody` | `ParseStatementBody` | 1752 |
| `Expression` | `ParseExpression` | 1598 |
| `SimpleExpression` | `ParseSimpleExpression` | 1564 |
| `Term` | `ParseTerm` | 1550 |
| `Factor` | `ParseFactor` | 1536 |
| `FactorBody` | `ParseFactorBody` | 1432 |
| `Designator` | `ParseDesignator` | 1411 |
| `Selectors` | `ParseSelectors` | 1384 |
| `CallArguments` | `ParseCallArguments` | 1417 |
| `CaseStatement` | `ParseCaseStatement` | 1706 |
| `CaseLabel` | `ParseCaseLabel` | 1696 |
| `AssemblerStatement` | `ParseAssemblerStatement` | 950 |
| `AsmOperand` | `ParseAsmOperand` | 916 |
| `AsmMemoryOperand` | `ParseAsmMemoryOperand` | 878 |

## Що ці діаграми не обіцяють

Вони описують **синтаксис**, який Кісточка приймає, а не семантику. Правило, яке
є в граматиці, але не має реалізації в кодогенераторі, все одно відмовить - і
скаже, у якому рядку. Перелік таких місць ведуть у README і в [#2199](https://github.com/juv4uk/wsm-desktop/issues/2199).

Діаграми навмисно повторюють EBNF один-в-один: розбіжність між ними - це вже
дефект документації, а не стиль.

---

# Друга частина: оператори й підправила

Правила нижче README у EBNF **не розписує** - там `statement` лише перелічує
варіанти. Тому ці діаграми знято **з коду розбору**
(`kistochka_parser.pas`, `ParseStatementBody`, рядки ~1379-1444), а не з граматики.
Де вони розійдуться з кодом - правильною вважається поведінка коду, а граматику
треба дописати.

## Присвоєння й виклик

```
assignment ──> designator ──> selectors? ──> ":=" ──> expression ──>
call       ──> designator ──> "(" ──> arguments? ──> ")" ──>
```

Розбір спільний: спершу `designator`, далі або `:=`, або дужки виклику. Якщо немає
ні того, ні того - це виклик без дужок (`akCallExpression`).

## Розгалуження

```
if ──> "if" ──> expression ──> "then" ──> statement ──┬─> "else" ──> statement ─┬─>
                                                      └─────────────────────────┘
```

## Цикл з передумовою

```
while ──> "while" ──> expression ──> "do" ──> statement ──>
```

## Цикл з лічильником

```
for ──> "for" ──> identifier ──> ":=" ──> expression ──> ┬─ "to" ─────┬─>
                                                        └─ "downto" ─┘
    ──> expression ──> "do" ──> statement ──>
```

## Цикл з післяумовою

```
repeat ──> "repeat" ──> statement ──┬──────────────────────────┬──> "until" ──> expression ──>
                                    └─<─ ";" ── statement <────┘
```

## Вибір

```
case ──> "case" ──> expression ──> "of" ──> ┬─────────────────────────────────┬──> "end" ──>
                                            └─> case-label ──> ":" ──> statement ─┬─<─
                                                                                 └─ ";" ─<─

case-label ──> const-value ──┬──────────────────────────────────────────┬─>
                             └─<─ "," ── const-value <──────────────────┘
```

## Позначення (designator)

```
designator ──> qualified-name ──┬──────────────────────────────────────────┬─>
                                └─<─ selector <────────────────────────────┘

selector ──┬─ "." ──> identifier ──────────┬─>
           ├─ "^" ─────────────────────────┤
           └─ "[" ──> expression ──┬───────┴──> "]" ──>
                                   └─<─ "," <─┘
```

## Дрібні правила

Перелік `builtin-type` звірено з README (рядок про набір типів), а не з пам'яті.

```
qualified-name  ──> identifier ──┬──────────────────────────────┬─>
                                 └─<─ "." ── identifier <───────┘

identifier-list ──> identifier ──┬──────────────────────────────┬─>
                                 └─<─ "," ── identifier <───────┘

bound           ──> expression | identifier ──>

builtin-type    ──> "Byte" | "Word" | "LongWord" | "QWord" | "LongInt"
                  | "Int64" | "Boolean" | "Char" | "Pointer" | "PtrUInt" ──>

relational-op   ──> "=" | "<>" | "<" | ">" | "<=" | ">=" | "in" ──>

const-value     ──> expression ──┬──────────────────────────────────────────┬─>
                                 └─<─ "," ── expression <──────────────────┘

field-declarations ──> identifier-list ──> ":" ──> type-spec ──> ";" ──┬─<─
                                                                       └─>
```

## Асемблер

```
simple-instruction ──> мнемоніка ──> операнд? ──┬─ "," ──> операнд ─┬─>
                                                └─<──────────────────┘

local-label ──> "@" identifier ──> ":" ──>
```

Операнди асемблера розбирає окремий шар, не ця граматика: регістр, число,
`[base+index*scale+disp]` або символічне ім'я. Точний перелік - у
`kistochka_codegen.pas`, і він ширший за те, що тут намальовано.

## Правила, зняті з коду

Ці імена є в діаграмах, але не в EBNF README - їх знято з `kistochka_parser.pas`.
Вартовий `tests/grammar-diagrams.sh` дозволяє їм бути, лише поки вони перелічені тут:
додав діаграму з коду - додай рядок сюди.

- assignment
- call
- if
- while
- for
- repeat
- case
- case-label
- designator
- selector
- qualified-name
- identifier-list
- bound
- builtin-type
- relational-op
- const-value
- field-declarations
- simple-instruction
- local-label
