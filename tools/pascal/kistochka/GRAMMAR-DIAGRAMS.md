# Синтаксичн╕ д╕аграми В╕рта для п╕дмножини К╕сточки

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Документ-власник: [README К╕сточки](README.md), розд╕л "Перший проф╕ль граматики".
Там само - та сама граматика в запис╕ EBNF. Тут вона ж, але д╕аграмами: у форм╕,
яку Н╕клаус В╕рт ув╕в для Pascal ╕ Oberon, де керування чита╓ться очима, а не
розбира╓ться з дужок.

Д╕аграму читають за рухом зл╕ва направо. Розгалуження - виб╕р, зворотна стр╕лка -
повтор, обх╕д зверху - необов'язкова частина.

## Джерело

```
source ──┬── program ──┬──->
         └── unit ─────┘
```

## Програма

```
program ──-> "program" ──-> identifier ──-> ";" ──┬─-> uses ─┬─-> declarations ──-> compound ──-> "." ──->
                                               └─────────┘
```

## Модуль

```
unit ──-> "unit" ──-> qualified-name ──-> ";" ──-> "interface" ──┬─-> uses ─┬─-> declarations ──->
                                                             └────────┘
     ──-> "implementation" ──┬─-> uses ─┬─-> declarations ──-> "end" ──-> "." ──->
                            └────────┘
```

## Список модул╕в

```
uses ──-> "uses" ──-> qualified-name ──┬──────────────────────┬──-> ";" ──->
                                     └─<-─ "," ── qualified-name <-─┘
```

## Оголошення

```
declarations ──┬──<-──┬─┬─ const-section ─┬─->
               │     │ ├─ type-section ──┤
               │     │ ├─ var-section ───┤
               │     │ └─ routine ───────┘
               └─────┘
```

Порожн╕ оголошення дозволен╕: стр╕лка повернення обходить ус╕ вар╕анти.

## Стал╕

```
const-section ──-> "const" ──-> identifier ──┬─-> ":" ──-> type-spec ─┬─-> "=" ──-> const-value ──-> ";" ──┬─->
                                           └─────────────────────┘                                   │
                              └─<-───────────────────────────────────────────────────────────────────┘
```

## Типи

```
type-section ──-> "type" ──-> identifier ──-> "=" ──-> type-spec ──-> ";" ──┬─->
                                                                       │
                    └─<-─────────────────────────────────────────────────┘
```

## Зм╕нн╕

```
var-section ──-> "var" ──-> identifier-list ──-> ":" ──-> type-spec ──┬─-> "=" ──-> expression ─┬─-> ";" ──┬─->
                                                                 └──────────────────────┘         │
                    └─<-───────────────────────────────────────────────────────────────────────────┘
```

## П╕дпрограма

```
routine ──-> ┬─ "procedure" ─┬─-> identifier ──┬─-> parameters ─┬─-> ┬─-> ":" ──-> type-spec ─┬─-> ";" ──->
            └─ "function" ──┘                └───────────────┘    └─────────────────────┘
     ──-> declarations ──-> compound ──-> ";" ──->
```

## Параметри

```
parameters ──-> "(" ──┬──────────────────────────────────────────┬──-> ")" ──->
                     └─-> parameter ──┬─────────────────────────┬─┘
                                     └─<-─ ";" ── parameter <-───┘

parameter ──┬─ "const" ─┬─-> identifier-list ──-> ":" ──-> type-spec ──->
            ├─ "var" ───┤
            ├─ "out" ───┤
            └───────────┘
```

## Тип

```
type-spec ──┬─ identifier ─────────────────────────────────────────────────┬─->
            ├─ builtin-type ───────────────────────────────────────────────┤
            ├─ "^" ──-> type-spec ──────────────────────────────────────────┤
            ├─┬─ "packed" ─┬─-> "array" ──-> "[" ──-> bound ──-> ".." ──-> bound ──-> "]" ──-> "of" ──-> type-spec ─┤
            │ └────────────┘                                                                                │
            ├─┬─ "packed" ─┬─-> "record" ──-> field-declarations ──-> "end" ───────────────────────────────────┤
            │ └────────────┘                                                                                │
            └─ "(" ──-> identifier ──┬───────────────────────────────┬──-> ")" ─────────────────────────────┘
                                    └─<-─ "," ── identifier <-─────────┘
```

## Складений оператор

```
compound ──-> "begin" ──┬───────────────────────────┬──-> "end" ──->
                       └─-> statement ──┬───────────┬┘
                                       └─ ";" ─<-───┘
```

## Оператор

```
statement ──┬─ compound ─────────┬─->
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
restricted-asm ──-> "asm" ──┬─────────────────────────────────────┬──-> "end" ──->
                            └─-> ┬─ simple-instruction ─┬─<-────────┘
                                └─ local-label ────────┘
```

## Спробуй-нарешт╕

```
try-statement ──-> "try" ──┬───────────────────────────┬──-> "finally" ──┬───────────────────────────┬──-> "end" ──->
                          └─-> statement ──┬───────────┬┘               └─-> statement ──┬───────────┬┘
                                         └─ ";" ─<-───┘                                 └─ ";" ─<-───┘
```

## Вираз

```
expression ──-> simple-expression ──┬───────────────────────────────────┬─->
                                   └─ relational-op ── simple-expression┘

simple-expression ──┬─ "+" ─┬─-> term ──┬───────────────────────────────────┬─->
                    ├─ "-" ─┤          └─<-─ ("+"|"-"|"or"|"xor") ── term <-──┘
                    └───────┘

term ──-> factor ──┬───────────────────────────────────────────────────────┬─->
                  └─<-─ ("*"|"div"|"mod"|"and"|"shl"|"shr") ── factor <-────┘

factor ──┬─ "not" ──-> factor ─────────────────────────────┬─->
         ├─ "@" ──-> designator ───────────────────────────┤
         ├─ designator ───────────────────────────────────┤
         ├─ integer ──────────────────────────────────────┤
         ├─ character ────────────────────────────────────┤
         ├─ boolean ──────────────────────────────────────┤
         ├─ "nil" ────────────────────────────────────────┤
         ├─ builtin-type ──-> "(" ──-> expression ──-> ")" ──┤
         └─ "(" ──-> expression ──-> ")" ───────────────────┘
```

## Джерело в код╕

Кожна продукц╕я ма╓ процедуру розбору. Якщо д╕аграма й код роз╕йдуться, правий код -
тому таблиця нижче ╕ ╓ справжня адреса правила. Перев╕ря╓ться `grammar_check.lpr`.

| продукц╕я | процедура | рядок |
|---|---|---|
| `Program` | `ParseProgram` | 1510 |
| `Unit` | `ParseUnit` | 1525 |
| `Uses` | `ParseUses` | 205 |
| `QualifiedName` | `ParseQualifiedName` | 195 |
| `Declarations` | `ParseDeclarations` | 1011 |
| `ConstSection` | `ParseConstSection` | 414 |
| `TypeSection` | `ParseTypeSection` | 454 |
| `VarSection` | `ParseVarSection` | 476 |
| `Routine` | `ParseRoutine` | 847 |
| `Parameters` | `ParseParameters` | 511 |
| `TypeSpec` | `ParseTypeSpec` | 262 |
| `RecordFields` | `ParseRecordFields` | 242 |
| `ArrayBounds` | `ParseArrayBounds` | 228 |
| `IdentifierList` | `ParseIdentifierList` | 218 |
| `Compound` | `ParseCompound` | 824 |
| `StatementSequence` | `ParseStatementSequence` | 1318 |
| `Statement` | `ParseStatement` | 1496 |
| `StatementBody` | `ParseStatementBody` | 1380 |
| `Expression` | `ParseExpression` | 1233 |
| `SimpleExpression` | `ParseSimpleExpression` | 1219 |
| `Term` | `ParseTerm` | 1205 |
| `Factor` | `ParseFactor` | 1191 |
| `FactorBody` | `ParseFactorBody` | 1092 |
| `Designator` | `ParseDesignator` | 1071 |
| `Selectors` | `ParseSelectors` | 1044 |
| `CallArguments` | `ParseCallArguments` | 1077 |
| `CaseStatement` | `ParseCaseStatement` | 1347 |
| `CaseLabel` | `ParseCaseLabel` | 1337 |
| `AssemblerStatement` | `ParseAssemblerStatement` | 669 |
| `AsmOperand` | `ParseAsmOperand` | 635 |
| `AsmMemoryOperand` | `ParseAsmMemoryOperand` | 600 |

## Що ц╕ д╕аграми не об╕цяють

Вони описують **синтаксис**, який К╕сточка прийма╓, а не семантику. Правило, яке
╓ в граматиц╕, але не ма╓ реал╕зац╕╖ в кодогенератор╕, все одно в╕дмовить - ╕
скаже, у якому рядку. Перел╕к таких м╕сць ведуть у README ╕ в [#2199](https://github.com/juv4uk/wsm-desktop/issues/2199).

Д╕аграми навмисно повторюють EBNF один-в-один: розб╕жн╕сть м╕ж ними - це вже
дефект документац╕╖, а не стиль.

---

# Друга частина: оператори й п╕дправила

Правила нижче README у EBNF **не розпису╓** - там `statement` лише перел╕чу╓
вар╕анти. Тому ц╕ д╕аграми знято **з коду розбору**
(`kistochka_parser.pas`, `ParseStatementBody`, рядки ~1379-1444), а не з граматики.
Де вони роз╕йдуться з кодом - правильною вважа╓ться повед╕нка коду, а граматику
треба дописати.

## Присво╓ння й виклик

```
assignment ──-> designator ──-> selectors? ──-> ":=" ──-> expression ──->
call       ──-> designator ──-> "(" ──-> arguments? ──-> ")" ──->
```

Розб╕р сп╕льний: спершу `designator`, дал╕ або `:=`, або дужки виклику. Якщо нема╓
н╕ того, н╕ того - це виклик без дужок (`akCallExpression`).

## Розгалуження

```
if ──-> "if" ──-> expression ──-> "then" ──-> statement ──┬─-> "else" ──-> statement ─┬─->
                                                      └─────────────────────────┘
```

## Цикл з передумовою

```
while ──-> "while" ──-> expression ──-> "do" ──-> statement ──->
```

## Цикл з л╕чильником

```
for ──-> "for" ──-> identifier ──-> ":=" ──-> expression ──-> ┬─ "to" ─────┬─->
                                                        └─ "downto" ─┘
    ──-> expression ──-> "do" ──-> statement ──->
```

## Цикл з п╕сляумовою

```
repeat ──-> "repeat" ──-> statement ──┬──────────────────────────┬──-> "until" ──-> expression ──->
                                    └─<-─ ";" ── statement <-────┘
```

## Виб╕р

```
case ──-> "case" ──-> expression ──-> "of" ──-> ┬─────────────────────────────────┬──-> "end" ──->
                                            └─-> case-label ──-> ":" ──-> statement ─┬─<-─
                                                                                 └─ ";" ─<-─

case-label ──-> const-value ──┬──────────────────────────────────────────┬─->
                             └─<-─ "," ── const-value <-──────────────────┘
```

## Позначення (designator)

```
designator ──-> qualified-name ──┬──────────────────────────────────────────┬─->
                                └─<-─ selector <-────────────────────────────┘

selector ──┬─ "." ──-> identifier ──────────┬─->
           ├─ "^" ─────────────────────────┤
           └─ "[" ──-> expression ──┬───────┴──-> "]" ──->
                                   └─<-─ "," <-─┘
```

## Др╕бн╕ правила

Перел╕к `builtin-type` зв╕рено з README (рядок про наб╕р тип╕в), а не з пам'ят╕.

```
qualified-name  ──-> identifier ──┬──────────────────────────────┬─->
                                 └─<-─ "." ── identifier <-───────┘

identifier-list ──-> identifier ──┬──────────────────────────────┬─->
                                 └─<-─ "," ── identifier <-───────┘

bound           ──-> expression | identifier ──->

builtin-type    ──-> "Byte" | "Word" | "LongWord" | "QWord" | "LongInt"
                  | "Int64" | "Boolean" | "Char" | "Pointer" | "PtrUInt" ──->

relational-op   ──-> "=" | "<>" | "<" | ">" | "<=" | ">=" | "in" ──->

const-value     ──-> expression ──┬──────────────────────────────────────────┬─->
                                 └─<-─ "," ── expression <-──────────────────┘

field-declarations ──-> identifier-list ──-> ":" ──-> type-spec ──-> ";" ──┬─<-─
                                                                       └─->
```

## Асемблер

```
simple-instruction ──-> мнемон╕ка ──-> операнд? ──┬─ "," ──-> операнд ─┬─->
                                                └─<-──────────────────┘

local-label ──-> "@" identifier ──-> ":" ──->
```

Операнди асемблера розбира╓ окремий шар, не ця граматика: рег╕стр, число,
`[base+index*scale+disp]` або символ╕чне ╕м'я. Точний перел╕к - у
`kistochka_codegen.pas`, ╕ в╕н ширший за те, що тут намальовано.

## Правила, знят╕ з коду

Ц╕ ╕мена ╓ в д╕аграмах, але не в EBNF README - ╖х знято з `kistochka_parser.pas`.
Вартовий `tests/grammar-diagrams.sh` дозволя╓ ╖м бути, лише поки вони перел╕чен╕ тут:
додав д╕аграму з коду - додай рядок сюди.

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
