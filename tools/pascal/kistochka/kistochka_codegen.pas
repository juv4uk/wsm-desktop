{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Генератор коду Кісточки: з дерева програми одразу виконуваний ELF64 для
  Linux x86-64. Без асемблера, лінкера, RTL і libc.

  Приймає:
  - типи Byte, Word, LongWord, QWord, ShortInt, SmallInt, LongInt (Integer),
    Int64, Boolean, Char; const-секції з обчислюваними константами;
  - begin..end, присвоєння, if, while, for (to/downto), repeat, case із
    діапазонами та else, Halt, Exit, Inc, Dec;
  - вирази: + - * div mod, and or xor not shl shr, порівняння, Ord, Chr, Odd;
  - процедури й функції з параметрами (за значенням, const, var), локальними
    змінними, результатом через власне ім'я функції та рекурсією.

  Виклик свій: аргументи кладуться в стек зліва направо, rbp - рамка
  підпрограми, r15 - глобальні змінні, результат функції в rax. Кожна змінна
  займає 8 байтів; читається й пишеться шириною свого типу.

  Арифметика як у FPC на x86-64: цілі обчислюються в 64 бітах зі знаком, у
  змінну потрапляють молодші біти її типу. Виняток - shl/shr: FPC зсуває в
  розрядності типу, тому вони приймаються лише для 32- і 64-бітних операндів
  та сталих лічильників. Ділення на нуль завершує з кодом 200.

  Усе, що не перевірено проти FPC, відхиляється: краще відмова, ніж тихо
  неправильна програма.
}
{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}
unit kistochka_codegen;

interface

uses
  kistochka_ast;

const
  { Розмір образу, який кодогенератор будує в пам'яті: один байт на байт
    коду. TImage у драйвері - рівно цей масив, тож стала задає і статичний
    буфер kistochka.lpr.
    Було 262144 (256 КБ). Самозбір самого драйвера впирається саме в це
    число: образ сягає між 266240 і 268288 байтів (≈267 КБ, заміряно
    бісекцією на гілці вкладених підпрограм #2632 - з 268288 компіляція
    проходить, з 266240 ще відмовляє ceTooLarge на kistochka_codegen.pas).
    1048576 (1 МБ) - майже вчетверо більше за заміряне, щоб наступний ріст
    кодогенератора не впирався в ту саму межу знову. Ціна - 1 МБ статичної
    пам'яті драйвера; поруч уже лежить пул арен на 50331648 байтів, тож
    це не та величина, яку варто економити.
    Межа лишається явною: перевищення дає ceTooLarge, а не тихе обрізання. }
  KISTOCHKA_MAX_IMAGE = 1048576;
  { Глобальна таблиця спільна для всього замикання unit-ів. Вона містить не
    лише змінні, а й сталі та члени переліків. Трасування kernel corpus
    27.12.2026: межа 512 була досягнута в модулі 38 під час реєстрації
    першого члена TObjectKind у vy_drop.pas; інші таблиці мали запас
    (desc 207/512, user-types 126/256, pool-fixups 683/1024).
    1024 дає запас для повного UI/kernel замикання. Додаткові 512 записів
    TSymbol - близько 40 КіБ статичної пам'яті; семантика мови й ABI не змінюються. }
  KISTOCHKA_MAX_VARIABLES = 1024;
  { Межа підпрограм одного юніта. Саме одного: у таблиці лежать
    підпрограми всіх модулів (на них посилаються виклики), але
    рахуються вони окремо по модулю.
    Було 256. Самозбір драйвера впирається саме в це число: у
    kistochka_codegen.pas рівно 256 підпрограм (заміряно лічильником
    RoutineCount на свіжому main, 24.12.2026), тож будь-яка нова
    підпрограма в ньому - це ceTooLarge на самозбірі, а FPC такий самий
    юніт збирає. 512 дає запас на наступний ріст кодогенератора.
    Межа лишається явною: перевищення дає ceTooLarge, а не тихе обрізання. }
  KISTOCHKA_MAX_ROUTINES = 512;
  { Скільки підпрограм уміщає таблиця на весь прогін. Самозбір драйвера
    має 414 підпрограм у шести модулях (замір тим самим лічильником),
    а модулів у збірці до 32 - 2048 лишає запас під нову межу юніта й
    лишається явною межею, а не "скільки влізе". }
  KISTOCHKA_MAX_TOTAL_ROUTINES = 2048;
  { Слот тимчасового опису виклику через змінну: на один за останнім
    можливим індексом справжньої підпрограми (див. Routines). }
  KISTOCHKA_ROUTINE_SENTINEL = KISTOCHKA_MAX_TOTAL_ROUTINES;
  KISTOCHKA_MAX_LOCALS = 256;
  KISTOCHKA_MAX_PARAMETERS = 16;
  { Скільки аргументів System V передає в регістрах: rdi, rsi, rdx, rcx, r8, r9.
    Більше - уже стек, а його Кісточка для cdecl не розкладає. }
  KISTOCHKA_CDECL_MAX_REGISTERS = 6;
  { Скільки модулів уміщає таблиця на одну збірку. Було 32: самозбір
    драйвера (16 модулів) влазить, але звіт корпусу ядра на 32 модулях
    спинявся, не дійшовши до справжніх залежностей, і показував стінами
    Math/SysUtils там, де насправді першими стоять розбір ui/src. З 64
    звіт бачить глибше: deps «не розібрано 24, не знайдено 27» - це
    vy_krona (object), vy_clock (external), vy_ornament (межа вузлів AST),
    vy_editbuf (директива $IF FPC_FULLVERSION), vy_editor_host (overload) тощо. }
  KISTOCHKA_MAX_MODULES = 64;
  { Скільки рівнів вкладеності підпрограм Кісточка розрізняє. Глибше -
    відмова, а не тихо хибна ланка. }
  KISTOCHKA_MAX_STATIC_DEPTH = 8;
  { Скільки try..finally може бути вкладено: тіла "нарешті" потрібні
    Exit-у, щоб виконати їх зсередини назовні. Глибше - відмова. }
  KISTOCHKA_MAX_TRY_DEPTH = 32;
  { Арена тимчасових результатів: її розмір рахується під час генерації
    тіла, тож розмір рамки дописується в пролозі після тіла. Стеля тут -
    кількість місць виклику в ОДНІЙ підпрограмі, а не глибина рекурсії. }
  KISTOCHKA_MAX_TEMPS = 256;
  { Стеля арени в рамці: 256 ShortString-місць. Більше - відмова. }
  KISTOCHKA_MAX_TEMP_ARENA = 65536;
  { Арена головної програми лежить у .bss, тож її розмір сталий. Він мусить
    бути не менший за стелю AllocTemp: інакше переповнення арени тихо писало
    б у слоти .bss поруч (ExitCodeSlot, IoResultSlot, ArgvSlot). Було 4096 -
    і kernel_shortstring_value_ansistring після розширення H+-конкатенації
    почав виходити з кодом 55 замість 0. }
  KISTOCHKA_MAIN_TEMP_ARENA = KISTOCHKA_MAX_TEMP_ARENA;
  { Купа для SetLength над AnsiString: bump-арена в .bss, пам'ять не
    звільняється (її власник - сам рядок, лічильник посилань -1, як у
    сталої). У файлі .bss нічого не займає. 64 МБ покривають звіт
    kistochka_kernel_report.pas (цілий файл у AnsiString плюс залежності);
    переповнення - явний вихід із кодом 1, а не тихо обрізаний рядок. }
  KISTOCHKA_HEAP_ARENA = 67108864;

type
  TCodeError = (
    ceNone,
    ceNotProgram,
    ceUnsupported,
    ceUnknownName,
    ceDuplicateName,
    ceTypeMismatch,
    ceNumberRange,
    ceTooLarge
  );

  TImage = array[0..KISTOCHKA_MAX_IMAGE - 1] of Byte;

type
  TCodeTarget = (ctLinux, ctUefi);

  TModule = record
    Source: PChar;
    SourceLength: LongInt;
    Arena: PAstArena;
    Root: TAstNodeId;
  end;

  TModuleList = array[0..KISTOCHKA_MAX_MODULES - 1] of TModule;
  PModuleList = ^TModuleList;

{ Наступне ім'я з речення uses; Cursor - зсув у тексті, починати з 0.
  Повертає False, коли імен більше нема. }
function NextUsedUnit(Source: PChar; SourceLength: LongInt;
  var Cursor: LongInt; var NameOffset, NameLength: LongInt;
  var Qualified: Boolean): Boolean;

{ Ціль: Linux x86-64 (ELF, типово) чи UEFI x86-64 (PE32+ EFI-застосунок). }
procedure SetCodeTarget(Target: TCodeTarget);

{ Усі модулі: спершу units у порядку залежностей, останнім - program. }
function GenerateElfModules(var Modules: TModuleList; Count: LongInt;
  var Image: TImage; var ImageLength: LongInt; var Error: TCodeError;
  var ErrorOffset, ErrorModule: LongInt): Boolean;

function GenerateElf(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; Root: TAstNodeId; var Image: TImage;
  var ImageLength: LongInt; var Error: TCodeError;
  var ErrorOffset: LongInt): Boolean;

{ Лише для звіту kernel corpus: перша точка ceTooLarge + поточні лічильники. }
var
  KISTOCHKA_CODEGEN_TRACE: Boolean = False;

implementation

uses
  kistochka_lexer, kistochka_att;

const
  { Заголовок ELF плюс два описи сегментів: 64 + 2 x 56 = 176. Два
    сегменти потрібні, щоб код лишався R|X, а .bss був окремим R|W -
    один спільний сегмент змусив би зробити весь образ R|W|X. }
  LinuxHeaderSize = 176;
  UefiHeaderSize = $200;
  LoadAddress = QWord($400000);
  MaxCaseLabels = 256;
  MaxLoops = 64;
  MaxBreakJumps = 256;
  MaxDescs = 512;
  MaxFields = 1024;
  MaxUserTypes = 256;
  MaxSigs = 64;
  MaxAggregate = 4194304;
  { Межа статичного масиву - окремо від MaxAggregate. Глобальні змінні в
    Linux лежать у .bss образу, а не в рамці, тож 4 МБ тут не про стек.
    У файлі .bss не займає нічого (p_filesz = 0, нулі дає ядро), тому
    стеля - не розмір зображення, а лише те, що програма справді може
    дістати в пам'яті. 256 МБ покривають і пул арен драйвера
    (16 x 3 145 728 = 50 331 648 байтів), і пул арен звіту
    (32 x 3 670 028 = 117 440 896 байтів): саме через 64 МБ
    kistochka_kernel_report.pas не генерувався. Фікстура -
    kernel_static_aggregate_above_64m. }
  MaxStaticAggregate = 268435456;
  { Межа всіх глобальних змінних програми разом - те саме .bss. Було 256 МБ:
    KISTOCHKA_MAX_MODULES 32 -> 64 подвоїв пул арен звіту (64 x 3 670 028 =
    234 881 792 байти), і разом із рештою глобальних він перестав уміщатися -
    kistochka_kernel_report.pas падав ceTooLarge на `DepArenas`, через що
    червоний був увесь `make kistochka-selftest`. 512 МБ лишаються .bss:
    у файлі образу ці байти нічого не займають, а торкаються лише ті
    сторінки, які програма справді пише. }
  MaxGlobals = 536870912;
  MaxFrame = 4194304;
  MaxPoolBytes = 65536;
  { Межа адресних поправок для звернень до рядкового пулу. Кожен LEA
    [rip+disp32] додає позицію інструкції й зсув у пулі: два LongInt.
    Trace Bazar/FPC 3.2.2 на main@48b2b60: 1024/1024 при пулі
    19427..21794 байтів із 65536; бракувало записів fixup, не місця
    для рядків. 2048 додає 8192 байти .bss та зберігає явну відмову
    при вичерпанні таблиці. }
  MaxPoolFixups = 2048;
  MaxInitThunks = 256;
  { Скільки місць виходу можуть кликати блок фіналізації (по одному call на
    кожен EmitExit у програмі з секціями finalization). }
  MaxFinalCallFix = 1024;
  MaxCallFixups = 8192;
  { Асемблер: поля disp32 для [rip + змінна] на Linux. Адреса .bss відома
    лише після заголовка, тож поле дописується в кінці, як GlobalBaseFix. }
  MaxAsmRipFixups = 1024;
  { Нетипізований файл `file`: усе тіло файла лежить у самій змінній -
    дескриптор (fd+1, 0 - закритий), розмір запису й буфер шляху. У FPC
    це FileRec у купі, а купи в підмножині немає. }
  FileFdOffset = 0;
  FileRecSizeOffset = 8;
  FilePathOffset = 16;
  FilePathCapacity = 255;
  FileSize = FilePathOffset + FilePathCapacity + 1;
  { Розмір запису нетипізованого файла за замовчуванням, як у FPC. }
  FileDefaultRecSize = 128;
  { Код помилки, коли файл не відкрито (як у FPC для BlockRead). }
  FileNotOpenError = 103;

type
  TTypeId = (ttNone, ttByte, ttWord, ttLongWord, ttQWord, ttShortInt,
    ttSmallInt, ttLongInt, ttInt64, ttBoolean, ttChar);

  { Клас значення виразу: знакове ціле (у 64 бітах), QWord, Boolean, Char. }
  TClass = (ecS, ecU, ecB, ecC, ecP);

  TExpr = record
    Cls: TClass;
    { Розрядність типу; 0 для сталої без типу. }
    Bits: LongInt;
    { Беззнаковий чи малий тип: Byte, Word, LongWord, ShortInt, SmallInt. }
    Narrow: Boolean;
    IsConst: Boolean;
    Value: Int64;
    TypeId: TTypeId;
    { Для ecP - тип вказівника (-1 - nil, сумісний з будь-яким). }
    Desc: LongInt;
  end;

  { Де лежить значення: глобальне [r15], рамка [rbp], адреса в рамці або
    рамка обвідної підпрограми (статична ланка; скільки кроків - Level). }
  TPlace = (plGlobal, plFrame, plReference, plStatic);

  TSymbol = record
    { Адреса імені в тексті свого модуля. }
    Offset: PtrInt;
    Length: LongInt;
    { Модуль, у якому ім'я оголошено: те саме ім'я в іншому модулі - інше
      ім'я, як у FPC. }
    Module: LongInt;
    IsConst: Boolean;
    Place: TPlace;
    Displacement: LongInt;
    { Скільки статичних ланок пройти до рамки, де лежить значення:
      0 - власна рамка, 1 - рамка безпосереднього батька. }
    Level: LongInt;
    TypeId: TTypeId;
    ReadOnly: Boolean;
    ConstExpr: TExpr;
    Desc: LongInt;
  end;

  TRoutine = record
    Offset: PtrInt;
    Length: LongInt;
    { Модуль, у якому підпрограму оголошено. }
    Module: LongInt;
    Position: LongInt;
    IsFunction: Boolean;
    ResultType: TTypeId;
    ResultDesc: LongInt;
    ParameterCount: LongInt;
    { Register ABI: assembler/cdecl use System V registers and return values in rax. }
    IsAsm: Boolean;
    IsCdecl: Boolean;
    { ms_abi_default / ms_abi_cdecl: Microsoft x64 - перші чотири аргументи
      в rcx, rdx, r8, r9, п'ятий на стеку за тіньовим блоком 32 байти. }
    IsMsAbi: Boolean;
    HasPublicName: Boolean;
    PublicNameOffset, PublicNameLength: LongInt;
    PublicNameSource: PChar;
    PublicNameSourceLength: LongInt;
    PublicNameStringOffset: LongWord;
    { Оголошена forward, тіла ще нема: Position = -1, виклики чекають на виправлення. }
    IsForward: Boolean;
    { Заголовок зареєстрував прохід заголовків; тіло ще не згенероване.
      Тримає вузол-власника, щоб прохід тіл упізнав свій запис, а справжній
      дубль імені - ні. }
    StubNode: TAstNodeId;
    { Результат-запис повертається через прихований вказівник }
    ResultByRef: Boolean;
    ByReference: array[0..KISTOCHKA_MAX_PARAMETERS - 1] of Boolean;
    { Нетипізований var-параметр (`var X` без типу): приймається лише в
      асемблерній підпрограмі, тож викликач передає адресу будь-якої
      змінної, а перевірку типу на виклику вимкнено. }
    ParamUntyped: array[0..KISTOCHKA_MAX_PARAMETERS - 1] of Boolean;
    { Параметр оголошено const: передати далі можна, писати - ні. }
    ParamReadOnly: array[0..KISTOCHKA_MAX_PARAMETERS - 1] of Boolean;
    { Запис-параметр за значенням (`procedure P(E: TRec)`): викликач робить
      копію й передає її адресу, тож підпрограма працює з копією, як у FPC. }
    ParamByValueRecord: array[0..KISTOCHKA_MAX_PARAMETERS - 1] of Boolean;
    ParameterDesc: array[0..KISTOCHKA_MAX_PARAMETERS - 1] of LongInt;
    { Відкритий масив у параметрі: номер прихованого слота з довжиною, -1
      якщо параметр не відкритий масив. }
    HiddenOf: array[0..KISTOCHKA_MAX_PARAMETERS - 1] of LongInt;
    { Скільки параметрів оголошено в заголовку; ParameterCount більший на
      кількість прихованих довжин відкритих масивів. }
    NamedCount: LongInt;
    { Вкладеність: 0 - підпрограма модуля, 1 - вкладена в підпрограму
      модуля тощо. Вкладена бачить рамку батька через статичну ланку. }
    Level: LongInt;
    ParentRoutine: LongInt;
    { Слот рамки, де лежить вказівник на рамку батька (0 - ланки нема). }
    StaticLinkSlot: LongInt;
  end;

  { Локальні змінні обвідної підпрограми на час компіляції вкладеної:
    глобальний Locals тоді належить тій, що компілюється зараз. }
  TStaticFrame = record
    Locals: array[0..KISTOCHKA_MAX_LOCALS - 1] of TSymbol;
    Count: LongInt;
    Routine: LongInt;
  end;

  TKind = (dkScalar, dkEnum, dkArray, dkRecord, dkPointer, dkSet, dkAnsiStr,
    dkUnicodeStr, dkFile);

  { Опис типу. Скалярні типи мають індекс Ord(TTypeId). }
  TDesc = record
    Kind: TKind;
    Scalar: TTypeId;
    Size, Align: LongInt;
    Lo, Hi: Int64;
    Elem: LongInt;
    FirstField, FieldCount: LongInt;
    Target: LongInt;
    { Процедурний тип: індекс сигнатури в SigRoutines, інакше -1. Це вказівник
      (Target = -1) із підписом для непрямого виклику. }
    Sig: LongInt;
    { ShortString: Capacity + 1 байтів, [0] - довжина, [1..Capacity] - байти.
      За розкладкою це масив Char, але довжину треба знати окремо. }
    ShortStr: Boolean;
  end;

  TField = record
    NameOffset: PtrInt;
    NameLength, Offset, Desc: LongInt;
    { Поле-властивість: `property Name: T read F;` читає поле F, але
      записувати в нього через ім'я властивості не можна. }
    ReadOnly: Boolean;
  end;

  TUserType = record
    NameOffset: PtrInt;
    NameLength, Desc: LongInt;
    { Модуль, у якому тип названо. }
    Module: LongInt;
    { Тип названо раніше, ніж оголошено: `PRec = ^TRec` перед
      `TRec = record ...`. Місце в Descs уже виділене, вміст
      допишеться, коли оголошення з'явиться. }
    IsForward: Boolean;
  end;

  TLoopVariable = record
    Place: TPlace;
    Displacement: LongInt;
  end;

var
  { Пул рядкових літералів: байти з кінцевим нулем, дописуються після коду;
    звернення - lea reg, [rip + пул] з виправленням у кінці. }
  PoolData: array[0..MaxPoolBytes - 1] of Byte;
  PoolLength: LongInt;
  { Зсув сталої порожнього AnsiString у пулі; -1 - ще не створена. Порожній
    рядок у FPC - це nil, а читати з nil довжину не можна, тож підставляємо
    цю саму сталу. }
  EmptyAnsiOffset: LongInt = -1;
  { Опис TMemoryManager для цієї компіляції; -1 - ще не побудований.
    Скидається в InitDescs, як і решта стану типів. }
  MemoryManagerDescCache: LongInt = -1;
  { Опис PEventState/PRTLEvent (вказівник на порожній запис); -1 - ще нема. }
  OpaquePointerDescCache: LongInt = -1;
  { Ініціалізатори глобальних змінних: шматки коду, що викликаються на старті. }
  InitThunk: array[0..MaxInitThunks - 1] of LongInt;
  InitCount: LongInt;
  { Секції initialization/finalization модулів: адреса thunk-блоку (код із
    ret), -1 - секції немає. Ініціалізація йде в порядку модулів (залежності
    першими), фіналізація - у зворотному. }
  ModuleInitThunk, ModuleFinalThunk: array[0..KISTOCHKA_MAX_MODULES - 1] of LongInt;
  { Виклики фіналізації в місцях виходу: поле rel32 дописується після того,
    як усі модулі скомпільовано й відома адреса спільного блоку. }
  FinalCallFix: array[0..MaxFinalCallFix - 1] of LongInt;
  FinalCallFixCount: LongInt;
  FinalizerThunk: LongInt;
  HasFinalization: Boolean;
  { Слот у .bss: блок фіналізації вже виконано (Halt усередині фіналізації
    не запускає його вдруге). Лише Linux. }
  FinalizedSlot: LongInt;
  { Виклики підпрограм, що ще не мають тіла (forward). }
  CallFixPosition, CallFixRoutine: array[0..MaxCallFixups - 1] of LongInt;
  CallFixCount: LongInt;
  PoolFixPosition, PoolFixOffset: array[0..MaxPoolFixups - 1] of LongInt;
  PoolFixCount: LongInt;
  HeaderSize: LongInt = LinuxHeaderSize;
  Target: TCodeTarget = ctLinux;
  { Підпрограма - чистий асемблер (assembler; nostackframe). }
  AsmRoutine: Boolean;
  Text: PChar;
  TextLength: LongInt;
  { Модуль увімкнув довгі рядки (директива H+): тоді `string` - це AnsiString.
    Рахується раз на модуль, коли виставляється Text. }
  ModuleLongStrings: Boolean;
  Tree: PAstArena;
  { Модуль, який зараз збирається: його власні імена видно першими. }
  CompilingModule: LongInt;
  Buffer: ^TImage;
  Size: LongInt;
  { Дескриптор, у який пише поточний Write/WriteLn: 1 - StdOut, 2 - StdErr.
    Обидва - Text-змінні RTL, яких у підмножині немає, тож ім'я файлу
    розпізнається в місці виклику, а не як звичайний вираз. }
  WriteFd: LongInt = 1;
  { Зсув у буфері, де стоїть 8-байтова адреса кінця .bss (mov r15, imm64).
    Адреса відома лише після заголовка, тож поле дописується в кінці.
    -1 - полів немає (ціль UEFI або глобальних змінних не було). }
  GlobalBaseFix: LongInt;
  { Асемблер: [rip + змінна] на Linux - справжня rip-відносна адреса.
    RipFixPosition - місце поля disp32, RipFixDisp - зсув змінної від кінця
    .bss (той самий, що дає r15-адресація). Обидва дописуються в кінці. }
  RipFixPosition, RipFixDisp, RipFixEnd: array[0..MaxAsmRipFixups - 1] of LongInt;
  RipFixCount: LongInt;
  { Номер поля disp32, чия інструкція ще не скінчилася: кінець інструкції
    (від нього рахується rip-зсув) відомий аж після її безпосереднього
    операнда. -1 - таких полів немає. }
  RipFixPending: LongInt;
  Failure: TCodeError;
  FailureOffset: LongInt;
  { Останній запис у пам'ять: де він скінчився в буфері і що саме записано.
    Якщо між ним і поточним місцем нічого не емітовано й не поставлено
    мітки переходу, то читання того самого слота зайве: значення вже в rax. }
  LastStoreEnd: LongInt;
  LastStorePlace: TPlace;
  LastStoreDisp: LongInt;
  LastStoreType: TTypeId;
  Globals: array[0..KISTOCHKA_MAX_VARIABLES - 1] of TSymbol;
  GlobalCount: LongInt;
  GlobalSlots: LongInt;
  ArgvSlot: LongInt;
  { Останній результат файлових операцій (IOResult): один слот у .bss,
    як ArgvSlot. Читання IOResult скидає його в нуль. }
  IoResultSlot: LongInt;
  { Код виходу процесу - системна змінна FPC ExitCode (LongInt). Слот у
    .bss, як ArgvSlot; лише Linux: у UEFI-цілі імені немає, і воно
    відмовляє, а не пише в чуже місце. }
  ExitCodeSlot: LongInt;
  { Адреса помилки часу виконання - системна змінна FPC ErrorAddr
    (Pointer). Слот у .bss, як ArgvSlot; лише Linux. }
  ErrorAddrSlot: LongInt;
  { Встановлений менеджер купи - TMemoryManager (104 байти) у глобальних
    слотах. Linux розміщує їх у .bss, UEFI - у стековій рамці глобальних
    слотів; обидві цілі адресують їх через r15. Слот починається нульовим. }
  MemoryManagerSlot: LongInt;
  { Останній елемент - тимчасовий опис для виклику через змінну. Він
    лежить ПОЗА індексами справжніх підпрограм (0..RoutineCount-1).
    Раніше це був індекс KISTOCHKA_MAX_ROUTINES (256): щойно сумарна
    кількість підпрограм перевищувала 256, виклик через змінну затирав
    запис справжньої підпрограми №256, і наступний виклик неї давав
    ceUnknownName (фікстура kernel_routines_above_256). }
  Routines: array[0..KISTOCHKA_MAX_TOTAL_ROUTINES] of TRoutine;
  SigRoutines: array[0..MaxSigs - 1] of TRoutine;
  SigCount: LongInt;
  { Виклик через змінну: Invoke бере адресу з цього символу замість call rel32. }
  ViaActive: Boolean;
  { Для поля запису обчислена адреса виклику збережена на стеку. }
  ViaValueActive: Boolean;
  ViaSymbol: TSymbol;
  RoutineCount: LongInt;
  { RoutineCount на вході в поточний модуль: межа юніта рахується від нього. }
  ModuleRoutineStart: LongInt;
  Locals: array[0..KISTOCHKA_MAX_LOCALS - 1] of TSymbol;
  LocalCount: LongInt;
  { Модулі, видимі з поточного: сам і всі, що вже скомпільовані (uses
    іде першим). Потрібні, щоб упізнати `Модуль.Ім'я`. }
  ModulesNow: PModuleList;
  ModulesVisible: LongInt;
  { Кеш імені модуля для ModuleIndexByName: зсув і довжина імені в тексті
    модуля (з крапковими частинами, як у `unit wsm.memmap;`). Ім'я модуля
    під час компіляції не змінюється, а ModuleIndexByName кличеться на кожне
    кваліфіковане ім'я й доти лексив початок КОЖНОГО видимого модуля заново.
    ModuleNameReady скидається на початок кожного GenerateElfModules. }
  ModuleNameOff: array[0..KISTOCHKA_MAX_MODULES - 1] of LongInt;
  ModuleNameLen: array[0..KISTOCHKA_MAX_MODULES - 1] of LongInt;
  ModuleNameReady: array[0..KISTOCHKA_MAX_MODULES - 1] of Boolean;
  { Стек лексичних областей: StaticFrames[I] - локальні підпрограми рівня I. }
  StaticFrames: array[0..KISTOCHKA_MAX_STATIC_DEPTH - 1] of TStaticFrame;
  { Рівень підпрограми, яку компілюємо зараз. }
  NestingLevel: LongInt;
  { -1 - головна програма. }
  Current: LongInt;
  { Скільки try-тіл зараз генерується. `exit` усередині них виконує
    блоки "нарешті" зсередини назовні, як FPC. }
  TryDepth: LongInt;
  { Тіла блоків "нарешті" активних try..finally: Exit мусить виконати
    їх, перш ніж повернутися. }
  TryFinallyBody: array[0..KISTOCHKA_MAX_TRY_DEPTH - 1] of TAstNodeId;
  ResultSlot: LongInt;
  { Викликач уже поклав адресу призначення для результату-запису }
  ResultDestPending: Boolean;
  { Тимчасові буфери для викликів із результатом-агрегатом у позиції
    значення. Арена - у рамці підпрограми (адреса від rbp) або в .bss для
    головної програми (адреса від r15); розкладається вона під час
    генерації коду, тож у циклі нічого не накопичується. }
  TempArenaDisp: LongInt;
  TempArenaInFrame: Boolean;
  TempUsed: LongInt;
  { Купа SetLength: HeapUsedSlot - слот зі зсувом наступного вільного
    байта (0 - купу ще не заводили), HeapArenaDisp - база арени в .bss
    (0 - ще не заведена, тоді її й не видно в образі). }
  HeapUsedSlot: LongInt;
  HeapArenaDisp: LongInt;
  { Наступний Designator обчислює ціль запису: тоді елемент AnsiString
    робить copy-on-write перед записом. }
  DesignatorWrite: Boolean;
  { Адреси тимчасових буферів у рамці: зсув рахується лише після тіла,
    коли відомий розмір арени, тож поля disp32 дописуються тоді ж. }
  TempFixPosition: array[0..KISTOCHKA_MAX_TEMPS - 1] of LongInt;
  TempFixOffset: array[0..KISTOCHKA_MAX_TEMPS - 1] of LongInt;
  TempFixCount: LongInt;
  { Поле розміру рамки в пролозі поточної підпрограми. }
  FrameFixPosition: LongInt;
  ProgramName: TAstNodeId;
  Loops: array[0..MaxLoops - 1] of TLoopVariable;
  LoopCount: LongInt;
  { Вкладеність циклів для break/continue: на кожен цикл - адреса
    початку наступної ітерації та межа у списку стрибків виходу. }
  LoopNest: LongInt;
  ContinueTarget: array[0..MaxLoops - 1] of LongInt;
  BreakStart: array[0..MaxLoops - 1] of LongInt;
  BreakJumps: array[0..MaxBreakJumps - 1] of LongInt;
  BreakCount: LongInt;
  { continue у for стрибає вперед, до кроку лічильника, який ще не
    згенерований, тож його стрибки теж патчаться пізніше. }
  ContinueJumps: array[0..MaxBreakJumps - 1] of LongInt;
  ContinueCount: LongInt;
  ContinueStart: array[0..MaxLoops - 1] of LongInt;
  Descs: array[0..MaxDescs - 1] of TDesc;
  { Дескриптор описує параметр `array of T`: вказівник на елемент плюс
    прихована довжина в сусідньому слоті рамки. }
  IsOpenArrayDesc: array[0..MaxDescs - 1] of Boolean;
  { Дескриптор описує динамічний масив `array of T` (тип, а не параметр):
    вказівник на дані, а довжина лежить у заголовку за вказівником ([ptr-8]). }
  IsDynArrayDesc: array[0..MaxDescs - 1] of Boolean;
  DescCount: LongInt;
  Fields: array[0..MaxFields - 1] of TField;
  FieldCount: LongInt;
  UserTypes: array[0..MaxUserTypes - 1] of TUserType;
  UserTypeCount: LongInt;

procedure Fail(Code: TCodeError; Node: TAstNodeId);
begin
  if Failure <> ceNone then
    Exit;
  Failure := Code;
  if Node >= 0 then
    FailureOffset := Tree^.Nodes[Node].StartOffset
  else
    FailureOffset := 0;
  if KISTOCHKA_CODEGEN_TRACE and (Code = ceTooLarge) then
    WriteLn('KISTOCHKA_CODEGEN_LIMITS module=', CompilingModule,
      ' node=', Node, ' offset=', FailureOffset,
      ' globals=', GlobalCount, '/', KISTOCHKA_MAX_VARIABLES,
      ' global-slots=', GlobalSlots,
      ' pool=', PoolLength, '/', MaxPoolBytes,
      ' pool-fixups=', PoolFixCount, '/', MaxPoolFixups,
      ' desc=', DescCount, '/', MaxDescs,
      ' fields=', FieldCount, '/', MaxFields,
      ' user-types=', UserTypeCount, '/', MaxUserTypes,
      ' signatures=', SigCount, '/', MaxSigs,
      ' routines=', RoutineCount, '/', KISTOCHKA_MAX_TOTAL_ROUTINES,
      ' locals=', LocalCount, '/', KISTOCHKA_MAX_LOCALS,
      ' image=', Size, '/', KISTOCHKA_MAX_IMAGE,
      ' temp=', TempUsed, '/', KISTOCHKA_MAX_TEMP_ARENA,
      ' temp-fixups=', TempFixCount, '/', KISTOCHKA_MAX_TEMPS,
      ' init=', InitCount, '/', MaxInitThunks,
      ' calls=', CallFixCount, '/', MaxCallFixups,
      ' rip-fixups=', RipFixCount, '/', MaxAsmRipFixups);
end;

{ ---------- байти ---------- }

procedure Emit(Value: Byte);
begin
  if Size >= KISTOCHKA_MAX_IMAGE then
  begin
    Fail(ceTooLarge, -1);
    Exit;
  end;
  Buffer^[Size] := Value;
  Inc(Size);
end;

procedure Emit2(A, B: Byte);
begin
  Emit(A);
  Emit(B);
end;

procedure Emit3(A, B, C: Byte);
begin
  Emit(A);
  Emit(B);
  Emit(C);
end;

procedure Emit4(A, B, C, D: Byte);
begin
  Emit(A);
  Emit(B);
  Emit(C);
  Emit(D);
end;

procedure EmitNumber(Value: QWord; Bytes: LongInt);
var
  I: LongInt;
begin
  for I := 0 to Bytes - 1 do
    Emit(Byte((Value shr (8 * I)) and $FF));
end;

{ Межа всіх глобальних змінних залежить від цілі: у Linux вони лежать у
  .bss образу, в UEFI - на стеку прошивки, де стеля - MaxFrame. }
function GlobalLimit: LongInt;
begin
  if Target = ctUefi then
    GlobalLimit := MaxFrame
  else
    GlobalLimit := MaxGlobals;
end;

procedure Patch(Position: LongInt; Value: LongInt);
var
  I: LongInt;
  Bits: LongWord;
begin
  if Failure <> ceNone then
    Exit;
  Bits := LongWord(Value);
  for I := 0 to 3 do
    Buffer^[Position + I] := Byte((Bits shr (8 * I)) and $FF);
end;

{ Те саме для 64-бітової адреси: mov r15, imm64 несе повну адресу .bss. }
procedure Patch16(Position: LongInt; Value: Word);
begin
  if Failure <> ceNone then
    Exit;
  Buffer^[Position] := Byte(Value and $FF);
  Buffer^[Position + 1] := Byte((Value shr 8) and $FF);
end;

procedure Patch64(Position: LongInt; Value: QWord);
var
  I: LongInt;
begin
  if Failure <> ceNone then
    Exit;
  for I := 0 to 7 do
    Buffer^[Position + I] := Byte((Value shr (8 * I)) and $FF);
end;

{ rel32 до підпрограми: відома - одразу, forward - з виправленням згодом. }
procedure EmitCallTarget(Routine: LongInt);
begin
  if Routines[Routine].Position >= 0 then
    EmitNumber(LongWord(Routines[Routine].Position - (Size + 4)), 4)
  else if CallFixCount >= MaxCallFixups then
  begin
    if Failure = ceNone then
      Failure := ceTooLarge;
    EmitNumber(0, 4);
  end
  else
  begin
    CallFixPosition[CallFixCount] := Size;
    CallFixRoutine[CallFixCount] := Routine;
    Inc(CallFixCount);
    EmitNumber(0, 4);
  end;
end;

{ Перехід уперед; повертає місце, куди потім записати відстань. }
function Jump(Opcode1, Opcode2: Byte): LongInt;
begin
  Emit(Opcode1);
  if Opcode2 <> 0 then
    Emit(Opcode2);
  Jump := Size;
  EmitNumber(0, 4);
end;

function JumpIfFalse: LongInt;
begin
  Emit3($48, $85, $C0);        { test rax, rax }
  JumpIfFalse := Jump($0F, $84);    { jz }
end;

function JumpIfTrue: LongInt;
begin
  Emit3($48, $85, $C0);
  JumpIfTrue := Jump($0F, $85);    { jnz }
end;

procedure Land(Position: LongInt);
begin
  Patch(Position, Size - (Position + 4));
  { Сюди може прийти перехід, минаючи попередній запис у пам'ять: вікно
    "запис -> читання" більше не діє. }
  LastStoreEnd := -1;
end;

procedure JumpBack(Opcode1, Opcode2: Byte; Target: LongInt);
begin
  Emit(Opcode1);
  if Opcode2 <> 0 then
    Emit(Opcode2);
  EmitNumber(LongWord(Target - (Size + 4)), 4);
end;

procedure EmitExit;
var
  CallPos: LongInt;
begin
  if Target = ctUefi then
  begin
    { Статус у rax; відновлюємо регістри, збережені входом, і вертаємося у
      прошивку. }
    Emit3($4C, $89, $FC);        { mov rsp, r15 }
    Emit2($41, $5F);             { pop r15 }
    Emit2($5E, $5F);             { pop rsi; pop rdi }
    Emit($C3);                   { ret }
    Exit;
  end;
  if HasFinalization then
  begin
    { Як FPC: код виходу (аргумент Halt, RunError, ExitCode чи 200 у пастці)
      лягає в ExitCode, далі виконується фіналізація, яка може його змінити,
      і аж тоді образ виходить із фінальним ExitCode. }
    Emit3($49, $89, $87);        { mov [r15+ExitCodeSlot], rax }
    EmitNumber(LongWord(ExitCodeSlot), 4);
    if FinalCallFixCount >= MaxFinalCallFix then
      Fail(ceTooLarge, -1)
    else
    begin
      Emit($E8);                 { call спільного блоку фіналізації }
      CallPos := Size;
      EmitNumber(0, 4);
      FinalCallFix[FinalCallFixCount] := CallPos;
      Inc(FinalCallFixCount);
    end;
    Emit3($49, $8B, $87);        { mov rax, [r15+ExitCodeSlot] }
    EmitNumber(LongWord(ExitCodeSlot), 4);
  end;
  Emit3($48, $89, $C7);          { mov rdi, rax }
  Emit($B8);                     { mov eax, 231 (exit_group) }
  EmitNumber(231, 4);
  Emit2($0F, $05);               { syscall }
end;

procedure LoadImmediate(Register: Byte; Value: Int64);
begin
  { Найкоротше подання сталої. Повний mov r64, imm64 - 10 байтів,
    а для малих чисел досить 5 або 7. Це третина коду в простих
    операторах (R := R + 1). }
  if (Register < 8) and (Value >= 0) and (Value <= $FFFFFFFF) then
  begin
    Emit($B8 + Register);                { mov r32, imm32 - 5 байтів }
    EmitNumber(QWord(Value), 4);
  end
  else if (Register < 8) and (Value >= -2147483648) and (Value < 0) then
  begin
    Emit3($48, $C7, $C0 + Register);     { mov r64, imm32 - 7 байтів }
    EmitNumber(QWord(Value), 4);
  end
  else
  begin
    Emit2($48, $B8 + Register);          { mov r64, imm64 }
    EmitNumber(QWord(Value), 8);
  end;
end;

{ ---------- імена й типи ---------- }

{ LowerChar кличеться з WordIs і SameName - по одному разу на кожен
  порівнюваний символ імені. Імена порівнюються на кожен пошук у таблицях
  типів, локальних, глобальних і підпрограм, тож у згенерованому asm
  kistochka_codegen.s було три call-сайти: один у WordIs і два в SameName.
  FPC 3.2.2 не вбудовує його сам, а тіло коротке - одна перевірка діапазону
  й одне додавання. Hint inline знімає call, пролог і ret; саме порівняння
  лишилося тим самим, жодна гілка не змінилася. Call-сайтів стало 0, а
  розмір зібраної Кісточки не зріс (183 680 Б до і після).
  Міряно тісним циклом на wsm.memmap (повний прогін, 40 повторів у парі):
  695 -> 684 мкс на запуск. CORPUS_BENCH цього не розрізняє - у ньому на
  один запуск припадає близько 0,8 мс власних витрат харнеса й старту. }
function LowerChar(C: Char): Char; inline;
begin
  if (C >= 'A') and (C <= 'Z') then
    LowerChar := Chr(Ord(C) + 32)
  else
    LowerChar := C;
end;

{ Перше ім'я - за адресою в тексті будь-якого модуля, друге - зсув у тексті
  поточного.
  SameName - найгарячіша функція кодогенерації: FindOwnRoutine, FindGlobal,
  FindLocal і пошук полів кличуть її в циклі по всьому списку, тож на одну
  компіляцію припадає близько 100 тисяч викликів, а більшість з них одразу
  відсіюється незбігом довжини. FPC 3.2.2 не вбудовував її сам, і кожен такий
  виклик платив за call, пролог і епілог. Hint inline знімає саме виклик:
  тіло, порядок перевірок і результат ті самі. Мікровимір GenerateElf на
  kernel_routines_256 (2000 прогонів у процесі): 658 -> 590 мкс на
  компіляцію (-10 %). CORPUS_BENCH full_total_median_ns - у межах шуму:
  харнес додає ~0.5 мс на кожен виклик date, тож 10 % кодогенерації там
  не видно. }
function SameName(FirstAddress: PtrInt; FirstLength, SecondOffset,
  SecondLength: LongInt): Boolean; inline;
var
  I: LongInt;
  First: PChar;
begin
  SameName := False;
  if FirstLength <> SecondLength then
    Exit;
  First := PChar(FirstAddress);
  for I := 0 to FirstLength - 1 do
    if LowerChar(First[I]) <> LowerChar(Text[SecondOffset + I]) then
      Exit;
  SameName := True;
end;

function NodeLength(Node: TAstNodeId): LongInt;
begin
  NodeLength := Tree^.Nodes[Node].EndOffset - Tree^.Nodes[Node].StartOffset;
end;

function WordIs(Offset, Length: LongInt; Spelling: PChar): Boolean;
var
  I: LongInt;
begin
  WordIs := False;
  for I := 0 to Length - 1 do
    if (Spelling[I] = #0) or (LowerChar(Text[Offset + I]) <> Spelling[I]) then
      Exit;
  WordIs := Spelling[Length] = #0;
end;

{ Перша лексема після вузла. Дерево не зберігає селектори лівої частини,
  тому перевіряємо текст: інакше A[1] := 2 тихо стало б A := 2. }
function TokenAfter(Node: TAstNodeId): TTokenKind;
var
  Lexer: TLexer;
  Token: TToken;
  Start: LongInt;
begin
  Start := Tree^.Nodes[Node].EndOffset;
  LexerInit(Lexer, Text + Start, TextLength - Start);
  Token := LexerNext(Lexer);
  TokenAfter := Token.Kind;
end;


{ Дужки розширюють межі вузла: для (B) ім'я - лише B. }
procedure NameSpan(Node: TAstNodeId; var Offset, Length: LongInt);
var
  Lexer: TLexer;
  Token: TToken;
  Start, I: LongInt;
  C: Char;
begin
  Start := Tree^.Nodes[Node].StartOffset;
  { Швидкий шлях: вузол зазвичай починається просто з імені, без дужок.
    Тоді повний лексер не потрібен - межа імені є пробігом літер імені від
    Start, і саме такий span повернув би LexerNext: SkipTrivia на літері
    імені нічого не з'їдає, а ReadIdentifier читає той самий пробіг. Дужки,
    пробіли й коментарі лишаються на повільному шляху нижче. }
  if (Text <> nil) and (Start >= 0) and (Start < TextLength) then
  begin
    C := Text[Start];
    if ((C >= 'a') and (C <= 'z')) or ((C >= 'A') and (C <= 'Z')) or
       (C = '_') then
    begin
      I := Start + 1;
      while (I < TextLength) and
            (((Text[I] >= 'a') and (Text[I] <= 'z')) or
             ((Text[I] >= 'A') and (Text[I] <= 'Z')) or
             ((Text[I] >= '0') and (Text[I] <= '9')) or
             (Text[I] = '_')) do
        I := I + 1;
      Offset := Start;
      Length := I - Start;
      Exit;
    end;
  end;
  LexerInit(Lexer, Text + Start, TextLength - Start);
  repeat
    Token := LexerNext(Lexer);
  until Token.Kind <> tkLParen;
  Offset := Start + Token.Offset;
  Length := Token.Length;
end;

procedure NameAddress(Node: TAstNodeId; var Address: PtrInt;
  var Length: LongInt);
var
  Offset: LongInt;
begin
  NameSpan(Node, Offset, Length);
  Address := PtrInt(Text) + Offset;
end;

function NameIs(Node: TAstNodeId; Spelling: PChar): Boolean;
var
  Offset, Length: LongInt;
begin
  NameSpan(Node, Offset, Length);
  NameIs := WordIs(Offset, Length, Spelling);
end;

{ Вбудоване ім'я діє, лише коли своєї підпрограми з таким іменем нема. }
function BuiltinIs(Node: TAstNodeId; Spelling: PChar): Boolean; forward;

function TypeByName(Offset, Length: LongInt): TTypeId;
var
  First: Char;
begin
  TypeByName := ttNone;
  { Спершу відсіюємо за першою літерою й довжиною, як KeywordKind лексера.
    Раніше це був ланцюжок із 17 викликів WordIs: кожен виклик платив за
    call, пролог і прохід по слову, а до збігу доходили одиниці. Тепер
    літера вибирає гілку одним переходом, а довжина - другим, тож до
    порівняння літер доходять лише кандидати тієї самої довжини.
    Набір слів, їхні типи й підсумковий ttNone для решти імені ті самі:
    17 кандидатів звірено побітово з попередньою версією на кожному імені
    корпусу. Length <= 0 і раніше давало ttNone (WordIs вимагає
    Spelling[Length] = #0), тож і тут дає його саме вираз. }
  if Length <= 0 then
    Exit;
  First := LowerChar(Text[Offset]);
  case First of
    'a': if WordIs(Offset, Length, 'ansichar') then TypeByName := ttChar;
    'b':
      case Length of
        4: if WordIs(Offset, Length, 'byte') then TypeByName := ttByte;
        7: if WordIs(Offset, Length, 'boolean') then TypeByName := ttBoolean;
      end;
    'c':
      case Length of
        4: if WordIs(Offset, Length, 'char') then TypeByName := ttChar;
        8: if WordIs(Offset, Length, 'cardinal') then TypeByName := ttLongWord;
      end;
    'd': if WordIs(Offset, Length, 'dword') then TypeByName := ttLongWord;
    'i':
      case Length of
        5: if WordIs(Offset, Length, 'int64') then TypeByName := ttInt64;
        7: if WordIs(Offset, Length, 'integer') then TypeByName := ttLongInt;
      end;
    'l':
      case Length of
        7: if WordIs(Offset, Length, 'longint') then TypeByName := ttLongInt;
        8: if WordIs(Offset, Length, 'longword') then TypeByName := ttLongWord;
      end;
    'p':
      case Length of
        6: if WordIs(Offset, Length, 'ptrint') then TypeByName := ttInt64;
        7: if WordIs(Offset, Length, 'ptruint') then TypeByName := ttQWord;
      end;
    'q': if WordIs(Offset, Length, 'qword') then TypeByName := ttQWord;
    's':
      case Length of
        7: if WordIs(Offset, Length, 'sizeint') then TypeByName := ttInt64;
        8: if WordIs(Offset, Length, 'shortint') then TypeByName := ttShortInt
           else if WordIs(Offset, Length, 'smallint') then TypeByName := ttSmallInt;
      end;
    't': if WordIs(Offset, Length, 'tsystemcodepage') then TypeByName := ttWord;
    'u': if WordIs(Offset, Length, 'unicodechar') then TypeByName := ttWord;
    'w':
      case Length of
        4: if WordIs(Offset, Length, 'word') then TypeByName := ttWord;
        8: if WordIs(Offset, Length, 'widechar') then TypeByName := ttWord;
      end;
  end;
end;

{ Тип з вузла akNamedType; ttNone, якщо це не простий вбудований тип. }
function TypeOfNode(Node: TAstNodeId): TTypeId;
var
  Offset, Length: LongInt;
begin
  TypeOfNode := ttNone;
  if (Node < 0) or (Tree^.Nodes[Node].Kind <> akNamedType) then
    Exit;
  Offset := Tree^.Nodes[Node].StartOffset;
  Length := NodeLength(Node);
  { Межі вузла можуть містити пробіл після імені. }
  while (Length > 0) and (Text[Offset + Length - 1] <= ' ') do
    Dec(Length);
  TypeOfNode := TypeByName(Offset, Length);
end;

function TypeBits(T: TTypeId): LongInt;
begin
  case T of
    ttByte, ttShortInt, ttBoolean, ttChar: TypeBits := 8;
    ttWord, ttSmallInt: TypeBits := 16;
    ttLongWord, ttLongInt: TypeBits := 32;
  else
    TypeBits := 64;
  end;
end;

function TypeClass(T: TTypeId): TClass;
begin
  case T of
    ttQWord: TypeClass := ecU;
    ttBoolean: TypeClass := ecB;
    ttChar: TypeClass := ecC;
  else
    TypeClass := ecS;
  end;
end;

function TypeNarrow(T: TTypeId): Boolean;
begin
  TypeNarrow := T in [ttByte, ttWord, ttLongWord, ttShortInt, ttSmallInt];
end;

function IsInteger(T: TTypeId): Boolean;
begin
  IsInteger := not (T in [ttNone, ttBoolean, ttChar]);
end;

function TypeMin(T: TTypeId): Int64;
begin
  case T of
    ttShortInt: TypeMin := -128;
    ttSmallInt: TypeMin := -32768;
    ttLongInt: TypeMin := -2147483648;
    ttInt64: TypeMin := -9223372036854775807 - 1;
  else
    TypeMin := 0;
  end;
end;

function TypeMax(T: TTypeId): Int64;
begin
  case T of
    ttByte, ttChar: TypeMax := 255;
    ttBoolean: TypeMax := 1;
    ttWord: TypeMax := 65535;
    ttLongWord: TypeMax := 4294967295;
    ttShortInt: TypeMax := 127;
    ttSmallInt: TypeMax := 32767;
    ttLongInt: TypeMax := 2147483647;
  else
    TypeMax := 9223372036854775807;
  end;
end;

function ExprOfType(T: TTypeId): TExpr;
begin
  ExprOfType.Cls := TypeClass(T);
  ExprOfType.Bits := TypeBits(T);
  ExprOfType.Narrow := TypeNarrow(T);
  ExprOfType.IsConst := False;
  ExprOfType.Value := 0;
  ExprOfType.TypeId := T;
  ExprOfType.Desc := -1;
end;

function ConstExprOf(Cls: TClass; Value: Int64): TExpr;
begin
  ConstExprOf.Cls := Cls;
  ConstExprOf.Bits := 0;
  ConstExprOf.Narrow := False;
  ConstExprOf.IsConst := True;
  ConstExprOf.Value := Value;
  ConstExprOf.TypeId := ttNone;
  ConstExprOf.Desc := -1;
end;

function TypeSize(T: TTypeId): LongInt;
begin
  TypeSize := TypeBits(T) div 8;
end;

procedure InitDescs;
var
  T: TTypeId;
begin
  DescCount := Ord(High(TTypeId)) + 1;
  MemoryManagerDescCache := -1;
  OpaquePointerDescCache := -1;
  for T := Low(TTypeId) to High(TTypeId) do
  begin
    Descs[Ord(T)].Kind := dkScalar;
    Descs[Ord(T)].Scalar := T;
    Descs[Ord(T)].Size := TypeSize(T);
    Descs[Ord(T)].Align := TypeSize(T);
    Descs[Ord(T)].Lo := 0;
    Descs[Ord(T)].Hi := 0;
    Descs[Ord(T)].Elem := -1;
    Descs[Ord(T)].FirstField := 0;
    Descs[Ord(T)].FieldCount := 0;
    Descs[Ord(T)].Target := -1;
    Descs[Ord(T)].ShortStr := False;
  end;
end;

function NewDesc(Kind: TKind; Node: TAstNodeId): LongInt;
begin
  if DescCount >= MaxDescs then
  begin
    Fail(ceTooLarge, Node);
    Exit(-1);
  end;
  NewDesc := DescCount;
  Inc(DescCount);
  Descs[NewDesc] := Descs[0];
  Descs[NewDesc].Kind := Kind;
  Descs[NewDesc].Scalar := ttNone;
  Descs[NewDesc].Elem := -1;
  Descs[NewDesc].Target := -1;
  Descs[NewDesc].Sig := -1;
  Descs[NewDesc].ShortStr := False;
end;

function ScalarOf(D: LongInt): TTypeId;
begin
  if (D >= 0) and (Descs[D].Kind in [dkScalar, dkEnum, dkSet]) then
    ScalarOf := Descs[D].Scalar
  else
    ScalarOf := ttNone;
end;

function IsPointerDesc(D: LongInt): Boolean;
begin
  IsPointerDesc := (D >= 0) and (Descs[D].Kind = dkPointer);
end;

function IsEnumerationDesc(D: LongInt): Boolean;
begin
  IsEnumerationDesc := (D >= 0) and (Descs[D].Kind = dkEnum);
end;

{ Множина - окремий вид типу, хоч і зберігається як LongWord. Без цієї
  ознаки `S := LongWord` і `LongWord := S` компілювалися б, а + - * над
  множинами пішли б у цілу арифметику. }
function IsSetDesc(D: LongInt): Boolean;
begin
  IsSetDesc := (D >= 0) and (Descs[D].Kind = dkSet);
end;

{ AnsiString у підмножині: вказівник на дані, довжина в заголовку перед ними.
  Окремий вид типу, а не dkPointer: інакше `PChar := AnsiString` і `^S`
  проходили б як звичайні вказівники, а розкладка в них інша. }
function IsAnsiDesc(D: LongInt): Boolean;
begin
  IsAnsiDesc := (D >= 0) and (Descs[D].Kind = dkAnsiStr);
end;

{ UnicodeString (і WideString на x86_64-linux) - теж вісім байтів - вказівник
  на дані з заголовком перед ними, але елемент 16-бітний, а довжина в
  заголовку - в БАЙТАХ (удвічі більша за Length). Тому це окремий вид типу,
  а не dkAnsiStr: інакше Length і SetLength поводились би як для
  однобайтового рядка й мовчки давали б неправильне число. Поки що Кісточка
  вміє лише саме ім'я типу (оголошення, параметри, SizeOf) - усі операції
  над ним відмовляють. Стіна - kernel/src/wsm.rtlboot.pas:101
  (KernelAnsiToUnicode: `var Dest: UnicodeString`). }
function IsUnicodeDesc(D: LongInt): Boolean;
begin
  IsUnicodeDesc := (D >= 0) and (Descs[D].Kind = dkUnicodeStr);
end;

{ Опис множини: маска на 32 елементи. Один опис на базовий тип, щоб
  `S := T` і `S = T` бачили той самий тип, а не два однакові. }
function SetDesc(Target: LongInt; Node: TAstNodeId): LongInt;
var
  I: LongInt;
begin
  for I := DescCount - 1 downto Ord(High(TTypeId)) + 1 do
    if (Descs[I].Kind = dkSet) and (Descs[I].Target = Target) then
      Exit(I);
  SetDesc := NewDesc(dkSet, Node);
  if SetDesc < 0 then
    Exit;
  Descs[SetDesc].Scalar := ttLongWord;
  Descs[SetDesc].Size := 4;
  Descs[SetDesc].Align := 4;
  Descs[SetDesc].Target := Target;
end;

function PointerTo(Target: LongInt; Node: TAstNodeId): LongInt;
var
  I: LongInt;
begin
  { Відкритий масив `array of T` - теж вказівник на T (dkPointer,
    Target = T, Sig = -1), але з позначкою IsOpenArrayDesc: виклик мусить
    додати приховану довжину. Без цієї перевірки `PQWord = ^QWord`, що
    оголошений ПІСЛЯ рутини з `array of QWord`, діставав той самий опис,
    і звичайний параметр `P: PQWord` починали передавати як відкритий
    масив: аргумент-приведення `PQWord(...)` ішов у Designator і падав
    ceUnsupported. Стіна - kernel/src/wsm.kernel_virtio.pas: у його
    замиканні wsm_komora_commit (там `array of QWord` у TreeGeometry)
    стоїть перед wsm.kernel_hw (`PQWord` у wsm_mmio_map), і
    wsm.kernel_hw.pas:165 відмовляв, хоч сам по собі збирався. }
  for I := 0 to DescCount - 1 do
    if (Descs[I].Kind = dkPointer) and (Descs[I].Target = Target) and
       (Descs[I].Sig < 0) and (not IsOpenArrayDesc[I]) then
      Exit(I);
  PointerTo := NewDesc(dkPointer, Node);
  if PointerTo >= 0 then
  begin
    Descs[PointerTo].Target := Target;
    Descs[PointerTo].Size := 8;
    Descs[PointerTo].Align := 8;
  end;
end;

{ ShortString - розкладка FPC: Capacity + 1 байтів, перший байт - довжина.
  Окремий опис потрібен для кожної межі string[N]. }
function ShortStringDesc(Node: TAstNodeId; Capacity: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to DescCount - 1 do
    if (Descs[I].Kind = dkArray) and Descs[I].ShortStr and
       (Descs[I].Hi = Capacity) then
      Exit(I);
  ShortStringDesc := NewDesc(dkArray, Node);
  if ShortStringDesc < 0 then
    Exit;
  Descs[ShortStringDesc].Elem := Ord(ttChar);
  Descs[ShortStringDesc].Lo := 0;
  Descs[ShortStringDesc].Hi := Capacity;
  Descs[ShortStringDesc].Size := Capacity + 1;
  Descs[ShortStringDesc].Align := 1;
  Descs[ShortStringDesc].ShortStr := True;
end;

{ Опис AnsiString: вісім байтів - вказівник на дані, довжина лежить у
  заголовку перед ними (розкладка FPC для x86-64). Один опис на компіляцію,
  щоб `S := T` бачило той самий тип, а не два однакові. }
function AnsiStringDesc(Node: TAstNodeId): LongInt;
var
  I: LongInt;
begin
  for I := DescCount - 1 downto Ord(High(TTypeId)) + 1 do
    if Descs[I].Kind = dkAnsiStr then
      Exit(I);
  AnsiStringDesc := NewDesc(dkAnsiStr, Node);
  if AnsiStringDesc < 0 then
    Exit;
  Descs[AnsiStringDesc].Size := 8;
  Descs[AnsiStringDesc].Align := 8;
end;

{ Опис UnicodeString: вісім байтів - вказівник на 16-бітні дані. Один опис на
  компіляцію, як в AnsiString. Розмір елемента тут не зберігається: поки що
  жодна операція над цим типом не підтримується (див. IsUnicodeDesc). }
function UnicodeStringDesc(Node: TAstNodeId): LongInt;
var
  I: LongInt;
begin
  for I := DescCount - 1 downto Ord(High(TTypeId)) + 1 do
    if Descs[I].Kind = dkUnicodeStr then
      Exit(I);
  UnicodeStringDesc := NewDesc(dkUnicodeStr, Node);
  if UnicodeStringDesc < 0 then
    Exit;
  Descs[UnicodeStringDesc].Size := 8;
  Descs[UnicodeStringDesc].Align := 8;
end;

{ Опис нетипізованого файла `file`: дескриптор, розмір запису й буфер шляху
  лежать у самій змінній (купі тут немає). Один опис на компіляцію, як в
  AnsiString, щоб `var F: file` у двох місцях було тим самим типом. }
function FileDesc(Node: TAstNodeId): LongInt;
var
  I: LongInt;
begin
  for I := DescCount - 1 downto Ord(High(TTypeId)) + 1 do
    if Descs[I].Kind = dkFile then
      Exit(I);
  FileDesc := NewDesc(dkFile, Node);
  if FileDesc < 0 then
    Exit;
  Descs[FileDesc].Size := FileSize;
  Descs[FileDesc].Align := 8;
end;

{ Межі скалярного типу: High(T) і Low(T) для типу, а не масиву. }
function TypeLimit(D: LongInt; Upper: Boolean): Int64;
var
  T: TTypeId;
begin
  TypeLimit := 0;
  if D < 0 then
    Exit;
  T := ScalarOf(D);
  if IsEnumerationDesc(D) then
  begin
    if Upper then
      TypeLimit := Descs[D].Hi
    else
      TypeLimit := Descs[D].Lo;
    Exit;
  end;
  case T of
    ttByte: if Upper then TypeLimit := 255 else TypeLimit := 0;
    ttShortInt: if Upper then TypeLimit := 127 else TypeLimit := -128;
    ttWord: if Upper then TypeLimit := 65535 else TypeLimit := 0;
    ttSmallInt: if Upper then TypeLimit := 32767 else TypeLimit := -32768;
    ttLongWord: if Upper then TypeLimit := 4294967295 else TypeLimit := 0;
    ttLongInt: if Upper then TypeLimit := 2147483647 else TypeLimit := -2147483648;
    ttQWord: if Upper then TypeLimit := -1 else TypeLimit := 0;
    ttInt64: if Upper then TypeLimit := $7FFFFFFFFFFFFFFF else TypeLimit := 0;
  end;
end;

function ExprOfDesc(D: LongInt): TExpr;
begin
  if IsPointerDesc(D) or IsAnsiDesc(D) or IsUnicodeDesc(D) then
  begin
    ExprOfDesc := ExprOfType(ttInt64);
    ExprOfDesc.Cls := ecP;
    ExprOfDesc.TypeId := ttNone;
    ExprOfDesc.Desc := D;
  end
  else
  begin
    ExprOfDesc := ExprOfType(ScalarOf(D));
    if IsEnumerationDesc(D) or IsSetDesc(D) then
      ExprOfDesc.Desc := D;
  end;
end;

{ Ширина зберігання значення: скаляр за типом, вказівник - вісім байтів. }
{ Беззнаковий скаляр: старший біт - частина значення, а не знак. }
function IsUnsignedScalar(T: TTypeId): Boolean;
begin
  IsUnsignedScalar := T in [ttByte, ttWord, ttLongWord, ttQWord];
end;

function StoreType(D: LongInt): TTypeId;
begin
  if IsPointerDesc(D) or IsAnsiDesc(D) or IsUnicodeDesc(D) then
    StoreType := ttInt64
  else
    StoreType := ScalarOf(D);
end;

function FindOwnUserType(Offset, Length: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to UserTypeCount - 1 do
    if (UserTypes[I].Module = CompilingModule) and
       SameName(UserTypes[I].NameOffset, UserTypes[I].NameLength, Offset,
         Length) then
      Exit(I);
  FindOwnUserType := -1;
end;

{ Ім'я типу: спершу власне, потім з інших уже зібраних модулів - від
  останнього до першого. Так само FPC бере ім'я з останнього модуля в uses. }
function FindUserType(Offset, Length: LongInt): LongInt;
var
  I: LongInt;
begin
  I := FindOwnUserType(Offset, Length);
  if I >= 0 then
    Exit(I);
  for I := UserTypeCount - 1 downto 0 do
    if (UserTypes[I].Module <> CompilingModule) and
       SameName(UserTypes[I].NameOffset, UserTypes[I].NameLength, Offset,
         Length) then
      Exit(I);
  FindUserType := -1;
end;

{ Чи можна присвоїти значення E змінній типу T. }
function Assignable(T: TTypeId; const E: TExpr): Boolean;
begin
  Assignable := False;
  case T of
    ttBoolean: Assignable := E.Cls = ecB;
    ttChar: Assignable := E.Cls = ecC;
    ttNone: ;
  else
    if (E.Cls = ecS) or (E.Cls = ecU) then
    begin
      Assignable := True;
      if E.IsConst then
      begin
        if T = ttQWord then
          Assignable := (E.Cls = ecU) or (E.Value >= 0)
        else if E.Cls = ecU then
          Assignable := False
        else
          Assignable := (E.Value >= TypeMin(T)) and (E.Value <= TypeMax(T));
      end;
    end;
  end;
end;

function AssignableDesc(D: LongInt; const E: TExpr): Boolean;
begin
  if IsSetDesc(D) or IsSetDesc(E.Desc) then
    { Множина приймає множину того самого базового типу, а все інше
      перевіряється тими самими правилами, що для LongWord: маска може бути
      сталою, обчисленою чи діапазоном у конструкторі. Множину в число не
      пускаємо - це різні типи. }
    AssignableDesc := (D = E.Desc) or
      (IsSetDesc(D) and Assignable(ttLongWord, E))
  else if IsEnumerationDesc(D) then
    AssignableDesc := E.Desc = D
  else if IsEnumerationDesc(E.Desc) then
    AssignableDesc := False
  else if IsAnsiDesc(D) then
    { AnsiString приймає рівно AnsiString: інший тип - інша розкладка, і
      мовчки покласти туди PChar означало б читати довжину з чужих байтів. }
    AssignableDesc := (E.Cls = ecP) and (E.Desc = D)
  else if IsUnicodeDesc(D) then
    { UnicodeString приймає рівно UnicodeString - із тієї самої причини. }
    AssignableDesc := (E.Cls = ecP) and (E.Desc = D)
  else if IsPointerDesc(D) then
    { FPC mode: будь-який вказівник сумісний з будь-яким іншим вказівником.
      Це не послаблення: вказівник завжди вісім байтів, тож образ той самий,
      а тип цілі задає ліва частина. Саме на цьому тримався
      `PChar := @ByteArray[0]` у kistochka_kernel_report.pas: FPC приймав,
      Кісточка відмовляла ceTypeMismatch. }
    AssignableDesc := (E.Cls = ecP) and ((E.Desc = -1) or (E.Desc = D) or
      (Descs[D].Target = -1) or ((E.Desc >= 0) and
       ((Descs[E.Desc].Kind = dkPointer) or (Descs[E.Desc].Target = -1))))
  else
    AssignableDesc := Assignable(ScalarOf(D), E);
end;

{ ---------- таблиці символів ---------- }

function FindLocal(Offset, Length: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := LocalCount - 1 downto 0 do
    if SameName(Locals[I].Offset, Locals[I].Length, Offset, Length) then
      Exit(I);
  FindLocal := -1;
end;

function FindOwnGlobal(Offset, Length: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to GlobalCount - 1 do
    if (Globals[I].Module = CompilingModule) and
       SameName(Globals[I].Offset, Globals[I].Length, Offset, Length) then
      Exit(I);
  FindOwnGlobal := -1;
end;

function FindGlobal(Offset, Length: LongInt): LongInt;
var
  I: LongInt;
begin
  I := FindOwnGlobal(Offset, Length);
  if I >= 0 then
    Exit(I);
  for I := GlobalCount - 1 downto 0 do
    if (Globals[I].Module <> CompilingModule) and
       SameName(Globals[I].Offset, Globals[I].Length, Offset, Length) then
      Exit(I);
  FindGlobal := -1;
end;

function FindOwnRoutine(Offset, Length: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to RoutineCount - 1 do
    if (Routines[I].Module = CompilingModule) and
       SameName(Routines[I].Offset, Routines[I].Length, Offset, Length) then
      Exit(I);
  FindOwnRoutine := -1;
end;

function FindRoutine(Offset, Length: LongInt): LongInt;
var
  I: LongInt;
begin
  I := FindOwnRoutine(Offset, Length);
  if I >= 0 then
    Exit(I);
  for I := RoutineCount - 1 downto 0 do
    if (Routines[I].Module <> CompilingModule) and
       SameName(Routines[I].Offset, Routines[I].Length, Offset, Length) then
      Exit(I);
  FindRoutine := -1;
end;

function InFunction: Boolean;
begin
  InFunction := (Current >= 0) and Routines[Current].IsFunction;
end;

{ Змінна обвідної підпрограми: ім'я лексично видиме, але лежить у чужій
  рамці. Два різновиди місця тут прийнятні:

  - plFrame - звичайна змінна чи параметр за значенням: у рамці батька
    лежить саме значення, тож із статичної ланки воно стає plStatic;
  - plReference - параметр var/out (і const-агрегат): у рамці батька
    лежить вказівник на місце викликача. Його читає й пише вже наявний
    MemoryInstruction (гілка plReference + Level > 0), тож місце
    лишається plReference, а Level показує, скільки ланок пройти.

  Решта місць (глобальне, константа) до цієї гілки не доходить: глобальне
  знаходить FindGlobal, а константа відмовляє вище, у Designator. }
function FindOuterSymbol(Node: TAstNodeId; Offset, Length: LongInt;
  var Symbol: TSymbol): Boolean;
var
  I, K: LongInt;
begin
  FindOuterSymbol := False;
  for I := NestingLevel - 1 downto 0 do
    for K := StaticFrames[I].Count - 1 downto 0 do
      if SameName(StaticFrames[I].Locals[K].Offset,
         StaticFrames[I].Locals[K].Length, Offset, Length) then
      begin
        { Найближче лексичне ім'я затінює дальші області навіть тоді,
          коли його різновид поки не підтриманий. Не перескакуємо через
          непідтримане місце до однойменної змінної старшої області: це
          дало б тихо неправильне прив'язування. }
        if StaticFrames[I].Locals[K].Place = plFrame then
        begin
          Symbol := StaticFrames[I].Locals[K];
          Symbol.Place := plStatic;
          Symbol.Level := NestingLevel - I;
          Exit(True);
        end
        else if StaticFrames[I].Locals[K].Place = plReference then
        begin
          Symbol := StaticFrames[I].Locals[K];
          Symbol.Level := NestingLevel - I;
          Exit(True);
        end
        else
        begin
          Fail(ceUnsupported, Node);
          Exit(False);
        end;
      end;
end;

{ Ім'я модуля I: перший ідентифікатор після `unit` разом із крапковими
  частинами (wsm.memmap - як одне ім'я). Порахувати його треба один раз на
  компіляцію - далі його бере кеш ModuleNameOff/ModuleNameLen. Результат
  той самий, що й при обчисленні щоразу: текст модуля й межа ModulesVisible
  між викликами не змінюються, а ModuleNameReady скидається на початку
  GenerateElfModules. }
procedure ModuleNameSpan(I: LongInt; var NameOff, NameLen: LongInt);
var
  Lexer: TLexer;
  Token: TToken;
begin
  if not ModuleNameReady[I] then
  begin
    LexerInit(Lexer, ModulesNow^[I].Source, ModulesNow^[I].SourceLength);
    Token := LexerNext(Lexer);
    Token := LexerNext(Lexer);
    NameOff := Token.Offset;
    NameLen := Token.Length;
    repeat
      Token := LexerNext(Lexer);
      if Token.Kind <> tkDot then
        Break;
      Token := LexerNext(Lexer);
      if Token.Kind <> tkIdentifier then
        Break;
      NameLen := Token.Offset + Token.Length - NameOff;
    until False;
    ModuleNameOff[I] := NameOff;
    ModuleNameLen[I] := NameLen;
    ModuleNameReady[I] := True;
  end;
  NameOff := ModuleNameOff[I];
  NameLen := ModuleNameLen[I];
end;

{ Чи ім'я за адресою - назва модуля серед видимих. Повертає індекс модуля
  або -1. Ім'я модуля читаємо з його тексту: перший ідентифікатор після
  `unit`, крапкові імена (wsm.memmap) - як одне ім'я; сам зсув імені дає
  кешований ModuleNameSpan. }
function ModuleIndexByName(Offset, Length: LongInt): LongInt;
var
  I, NameOff, NameLen: LongInt;
begin
  ModuleIndexByName := -1;
  if ModulesNow = nil then
    Exit;
  for I := 0 to ModulesVisible - 1 do
    if ModulesNow^[I].Arena^.Nodes[ModulesNow^[I].Root].Kind = akUnit then
    begin
      ModuleNameSpan(I, NameOff, NameLen);
      if SameName(PtrInt(ModulesNow^[I].Source) + NameOff, NameLen, Offset,
        Length) then
        Exit(I);
    end;
end;

{ `Модуль.Ім'я` для глобальної змінної чи сталої того модуля. FPC так
  дозволяє назвати модуль явно - і самозбір цього вживає:
  `kistochka_codegen.Target := Target`. Беремо лише глобальне: поле запису
  й підпрограму розбирають інші гілки. }
function QualifiedGlobal(Node: TAstNodeId; var Symbol: TSymbol): Boolean;
var
  Base, Field, Offset, Length, Module, I: LongInt;
begin
  QualifiedGlobal := False;
  { Ліворуч від `:=` парсер може обгорнути вираз у akExpression. }
  while (Node >= 0) and (Tree^.Nodes[Node].Kind = akExpression) do
    Node := Tree^.Nodes[Node].LastChild;
  if (Node < 0) or (Tree^.Nodes[Node].Kind <> akFieldExpression) then
    Exit;
  Base := Tree^.Nodes[Node].FirstChild;
  Field := Tree^.Nodes[Node].LastChild;
  if (Base < 0) or (Field < 0) or (Field = Base) then
    Exit;
  if (Tree^.Nodes[Base].Kind <> akIdentifier) or
     (Tree^.Nodes[Field].Kind <> akIdentifier) then
    Exit;
  NameSpan(Base, Offset, Length);
  Module := ModuleIndexByName(Offset, Length);
  if Module < 0 then
    Exit;
  NameSpan(Field, Offset, Length);
  for I := GlobalCount - 1 downto 0 do
    if (Globals[I].Module = Module) and
       SameName(Globals[I].Offset, Globals[I].Length, Offset, Length) then
    begin
      Symbol := Globals[I];
      Exit(True);
    end;
end;

{ Ціль присвоєння `Модуль.Ім'я := ...`: парсер дає два ідентифікатори
  підряд, а не akFieldExpression. Приймаємо, коли перше ім'я - назва
  видимого модуля, а друге - його глобальна змінна. }
function QualifiedTarget(Node: TAstNodeId; var Symbol: TSymbol): Boolean;
var
  First, Second, Offset, Length, Module, I: LongInt;
begin
  QualifiedTarget := False;
  if (Node < 0) or (Tree^.Nodes[Node].Kind <> akAssignment) then
    Exit;
  First := Tree^.Nodes[Node].FirstChild;
  if First < 0 then
    Exit;
  Second := Tree^.Nodes[First].NextSibling;
  if Second < 0 then
    Exit;
  if (Tree^.Nodes[First].Kind <> akIdentifier) or
     (Tree^.Nodes[Second].Kind <> akIdentifier) then
    Exit;
  { За полем одразу `:=`, інакше це не просте ім'я цілі. }
  if TokenAfter(Second) <> tkAssign then
    Exit;
  NameSpan(First, Offset, Length);
  Module := ModuleIndexByName(Offset, Length);
  if Module < 0 then
    Exit;
  NameSpan(Second, Offset, Length);
  for I := GlobalCount - 1 downto 0 do
    if (Globals[I].Module = Module) and
       SameName(Globals[I].Offset, Globals[I].Length, Offset, Length) then
    begin
      Symbol := Globals[I];
      Exit(True);
    end;
end;

{ Ім'я у змінну чи сталу: локальна, змінна обвідної підпрограми, QualifiedTarget,
  потім глобальна. }
{ Режим модуля встановлено парсером у AST після початкових директив.
  Backend не сканує вихідний текст і не здогадується про режим. }
function SourceUsesFpcMode: Boolean;
begin
  SourceUsesFpcMode := (Tree <> nil) and Tree^.FpcMode;
end;

{ У чистому FPC mode неявного імені Result немає; результат задається ім'ям функції. }
function ResultNameAvailable: Boolean;
begin
  ResultNameAvailable := not SourceUsesFpcMode;
end;

{ Чи вмикає текст модуля довгі рядки директивою H+. Тоді `string` - це
  AnsiString, а AnsiString поза підмножиною Кісточки. Без H+ (типово для
  FPC mode) те саме ім'я - ShortString[255], як у FPC.

  Сканування йде по всьому тексту, але повз коментарі, рядкові літерали й
  початкову букву самої директиви: згадка H+ у коментарі режим не міняє.
  Коментарі ⟨ ⟩ і ⟨* *⟩ розпізнаються так само, як у лексері (лише ⟨* *⟩
  вкладається), // - до кінця рядка. Знайдена директива - відмова: безпечніше
  відмовити, ніж тихо підмінити AnsiString на ShortString. }
function SourceDeclaresLongStrings(Source: PChar; Length: LongInt): Boolean;
var
  I, Depth: LongInt;
  Ch: Char;
begin
  SourceDeclaresLongStrings := False;
  if (Source = nil) or (Length < 5) then
    Exit;
  I := 0;
  while I < Length do
  begin
    Ch := Source[I];
    if Ch = '''' then
    begin
      Inc(I);
      while I < Length do
        if Source[I] = '''' then
        begin
          if (I + 1 < Length) and (Source[I + 1] = '''') then
            Inc(I, 2)                    { подвоєна лапка всередині літерала }
          else
          begin
            Inc(I);
            Break;
          end;
        end
        else
          Inc(I);
    end
    else if (Ch = '/') and (I + 1 < Length) and (Source[I + 1] = '/') then
    begin
      while (I < Length) and (Source[I] <> #10) do
        Inc(I);
    end
    else if (Ch = '(') and (I + 1 < Length) and (Source[I + 1] = '*') then
    begin
      Inc(I, 2);
      Depth := 1;
      while (I < Length) and (Depth > 0) do
        if (Source[I] = '(') and (I + 1 < Length) and (Source[I + 1] = '*') then
        begin
          Inc(I, 2);
          Inc(Depth);
        end
        else if (Source[I] = '*') and (I + 1 < Length) and (Source[I + 1] = ')') then
        begin
          Inc(I, 2);
          Dec(Depth);
        end
        else
          Inc(I);
    end
    else if Ch = '{' then
    begin
      if (I + 4 < Length) and (Source[I + 1] = '$') and
         ((Source[I + 2] = 'H') or (Source[I + 2] = 'h')) and
         (Source[I + 3] = '+') and (Source[I + 4] = '}') then
      begin
        SourceDeclaresLongStrings := True;
        Exit;
      end;
      Inc(I);
      while (I < Length) and (Source[I] <> '}') do
        Inc(I);
      if I < Length then
        Inc(I);
    end
    else
      Inc(I);
  end;
end;

function FindSymbol(Node: TAstNodeId; var Symbol: TSymbol): Boolean;
var
  Index, Offset, Length: LongInt;
begin
  FindSymbol := False;
  if QualifiedGlobal(Node, Symbol) then
    Exit(True);
  NameSpan(Node, Offset, Length);
  Index := FindLocal(Offset, Length);
  if Index >= 0 then
  begin
    Symbol := Locals[Index];
    Exit(True);
  end;
  if FindOuterSymbol(Node, Offset, Length, Symbol) then
    Exit(True);
  if Failure <> ceNone then
    Exit(False);
  { У тілі функції її власне ім'я - те саме, що FindSymbol: FPC дозволяє і
    `F := 1`, і `Descs[F] := ...` з читанням результату. Без цієї гілки
    читання імені в індексі відмовляло ceTypeMismatch. }
  { WordIs перевіряє зарезервоване ім'я; режим модуля вже збережено в AST,
    тому тут немає повторного читання чи сканування вихідного тексту. }
  if InFunction and (Routines[Current].ResultDesc > 0) and
     (SameName(Routines[Current].Offset, Routines[Current].Length,
        Offset, Length) or
      (WordIs(Offset, Length, 'result') and ResultNameAvailable)) then
  begin
    Symbol.Offset := PtrInt(Text) + Offset;
    Symbol.Length := Length;
    Symbol.IsConst := False;
    Symbol.Level := 0;
    if Routines[Current].ResultByRef then
    begin
      { Результат-запис: читаємо через прихований вказівник, який
        лежить одразу за звичайними аргументами. }
      Symbol.Place := plReference;
      Symbol.Displacement := 16 + 8 * Routines[Current].ParameterCount;
    end
    else
    begin
      Symbol.Place := plFrame;
      Symbol.Displacement := ResultSlot;
    end;
    Symbol.TypeId := ScalarOf(Routines[Current].ResultDesc);
    Symbol.Desc := Routines[Current].ResultDesc;
    Symbol.ReadOnly := False;
    Exit(True);
  end;
  Index := FindGlobal(Offset, Length);
  if Index >= 0 then
  begin
    Symbol := Globals[Index];
    FindSymbol := True;
    Exit;
  end;
  { ExitCode - системна змінна FPC (LongInt): код виходу процесу. У
    підмножині в неї власний слот; програма повертає його при завершенні,
    тож `ExitCode := 7` дає той самий код виходу, що у FPC. }
  if WordIs(Offset, Length, 'exitcode') and (Target = ctLinux) then
  begin
    Symbol.Offset := PtrInt(Text) + Offset;
    Symbol.Length := Length;
    Symbol.Module := CompilingModule;
    Symbol.IsConst := False;
    Symbol.Place := plGlobal;
    Symbol.Displacement := ExitCodeSlot;
    Symbol.Level := 0;
    Symbol.TypeId := ttLongInt;
    Symbol.ReadOnly := False;
    Symbol.Desc := Ord(ttLongInt);
    FindSymbol := True;
  end;
  { ErrorAddr - системна змінна FPC (Pointer): адреса помилки часу
    виконання. У підмножині в неї власний слот у .bss; лише Linux: у
    UEFI-цілі імені немає, і воно відмовляє, а не пише в чуже місце. }
  if WordIs(Offset, Length, 'erroraddr') and (Target = ctLinux) then
  begin
    Symbol.Offset := PtrInt(Text) + Offset;
    Symbol.Length := Length;
    Symbol.Module := CompilingModule;
    Symbol.IsConst := False;
    Symbol.Place := plGlobal;
    Symbol.Displacement := ErrorAddrSlot;
    Symbol.Level := 0;
    Symbol.TypeId := ttNone;
    Symbol.ReadOnly := False;
    Symbol.Desc := PointerTo(-1, Node);
    FindSymbol := True;
  end;
end;

function IsLoopVariable(Place: TPlace; Displacement: LongInt): Boolean;
var
  I: LongInt;
begin
  IsLoopVariable := False;
  for I := 0 to LoopCount - 1 do
    if (Loops[I].Place = Place) and (Loops[I].Displacement = Displacement) then
      Exit(True);
end;

{ ---------- доступ до змінних ---------- }

{ r10 := вказівник на рамку підпрограми Level рівнів вище поточної.
  Ланцюг ланок: кожна рамка тримає батьківську у своєму слоті. }
procedure EmitStaticFrame(Level: LongInt);
var
  I, R: LongInt;
begin
  Emit3($49, $89, $EA);                  { mov r10, rbp }
  R := Current;
  for I := 1 to Level do
  begin
    Emit3($4D, $8B, $92);                { mov r10, [r10+d32] }
    EmitNumber(LongWord(Routines[R].StaticLinkSlot), 4);
    R := Routines[R].ParentRoutine;
  end;
end;

{ Команда з операндом пам'яті [r15+d], [rbp+d], [[rbp+d]] або [[r10+d]].
  Регістр - завжди rax (поле reg = 0), інші випадки задають Reg. }
procedure MemoryInstruction(Prefix66, Wide: Boolean; Opcode1, Opcode2: Byte;
  Reg: Byte; Place: TPlace; Displacement: LongInt; Level: LongInt);
var
  Rex: Byte;
begin
  if Level > 0 then
    EmitStaticFrame(Level);
  if Place = plReference then
  begin
    if Level > 0 then
    begin
      Emit3($49, $8B, $8A);              { mov rcx, [r10+d32] }
      EmitNumber(LongWord(Displacement), 4);
    end
    else
    begin
      Emit3($48, $8B, $8D);              { mov rcx, [rbp+d32] }
      EmitNumber(LongWord(Displacement), 4);
    end;
  end;
  if Prefix66 then
    Emit($66);
  Rex := 0;
  if Wide then
    Rex := $48;
  if Place in [plGlobal, plStatic] then
    Rex := Rex or $41;
  if Rex <> 0 then
    Emit(Rex);
  Emit(Opcode1);
  if Opcode2 <> 0 then
    Emit(Opcode2);
  case Place of
    plGlobal: Emit($87 or (Reg shl 3));
    plFrame: Emit($85 or (Reg shl 3));
    plReference: Emit($01 or (Reg shl 3));
    plStatic: Emit($82 or (Reg shl 3));
  end;
  if Place <> plReference then
    EmitNumber(LongWord(Displacement), 4);
end;

procedure EmitLoad(T: TTypeId; Place: TPlace; Displacement: LongInt;
  Level: LongInt);
begin
  { Запис і читання того самого слота поспіль: значення вже в rax, тож
    читати пам'ять зайве - лишається тільки розширити його до розрядності
    читання. Знакові вузькі типи розширюються аж до 64 бітів (Rex.W):
    інакше SmallInt 32767 + 1 після склеювання став би додатним. Вікно
    скидають будь-яка емісія (Size зростає), мітка переходу (Land), запис
    в інше місце і вхід у цикл, тому "поспіль" тут означає справді поспіль. }
  if (LastStoreEnd = Size) and (LastStoreType = T) and
     (LastStorePlace = Place) and (LastStoreDisp = Displacement) and
     ((Place = plGlobal) or (Place = plFrame)) then
  begin
    LastStoreEnd := -1;
    case T of
      ttByte, ttBoolean, ttChar: Emit3($0F, $B6, $C0);   { movzx eax, al }
      ttShortInt: Emit4($48, $0F, $BE, $C0);             { movsx rax, al }
      ttWord: Emit3($0F, $B7, $C0);                      { movzx eax, ax }
      ttSmallInt: Emit4($48, $0F, $BF, $C0);             { movsx rax, ax }
      ttLongWord: Emit2($89, $C0);                       { mov eax, eax }
      ttLongInt: Emit3($48, $63, $C0);                   { movsxd rax, eax }
    else
      begin
        { 64-бітне читання: rax не змінився - читати нічого. }
      end;
    end;
    Exit;
  end;
  case T of
    ttByte, ttBoolean, ttChar:
      MemoryInstruction(False, False, $0F, $B6, 0, Place, Displacement, Level);
    ttShortInt:
      MemoryInstruction(False, True, $0F, $BE, 0, Place, Displacement, Level);
    ttWord:
      MemoryInstruction(False, False, $0F, $B7, 0, Place, Displacement, Level);
    ttSmallInt:
      MemoryInstruction(False, True, $0F, $BF, 0, Place, Displacement, Level);
    ttLongWord:
      MemoryInstruction(False, False, $8B, 0, 0, Place, Displacement, Level);
    ttLongInt:
      MemoryInstruction(False, True, $63, 0, 0, Place, Displacement, Level);
  else
    MemoryInstruction(False, True, $8B, 0, 0, Place, Displacement, Level);
  end;
end;

procedure EmitStore(T: TTypeId; Place: TPlace; Displacement: LongInt;
  Level: LongInt);
begin
  case T of
    ttByte, ttBoolean, ttChar, ttShortInt:
      MemoryInstruction(False, False, $88, 0, 0, Place, Displacement, Level);
    ttWord, ttSmallInt:
      MemoryInstruction(True, False, $89, 0, 0, Place, Displacement, Level);
    ttLongWord, ttLongInt:
      MemoryInstruction(False, False, $89, 0, 0, Place, Displacement, Level);
  else
    MemoryInstruction(False, True, $89, 0, 0, Place, Displacement, Level);
  end;
  LastStoreEnd := Size;
  LastStorePlace := Place;
  LastStoreDisp := Displacement;
  LastStoreType := T;
end;

procedure EmitAddress(Place: TPlace; Displacement: LongInt;
  Level: LongInt);
begin
  if Level > 0 then
    EmitStaticFrame(Level);
  case Place of
    plGlobal: Emit3($49, $8D, $87);      { lea rax, [r15+d32] }
    plFrame: Emit3($48, $8D, $85);       { lea rax, [rbp+d32] }
    plReference:
      { Вказівник на місце викликача лежить або в своїй рамці, або -
        для параметра обвідної підпрограми - у рамці, до якої вже
        дійшли статичною ланкою. }
      if Level > 0 then
        Emit3($49, $8B, $82)             { mov rax, [r10+d32] }
      else
        Emit3($48, $8B, $85);            { mov rax, [rbp+d32] }
    plStatic: Emit3($49, $8D, $82);      { lea rax, [r10+d32] }
  end;
  EmitNumber(LongWord(Displacement), 4);
end;

{ Занулити Slots восьмибайтових слотів, що лежать нижче бази. }
procedure EmitZeroSlots(Place: TPlace; Slots: LongInt);
begin
  if Slots <= 0 then
    Exit;
  if Place = plGlobal then
    Emit3($49, $8D, $BF)                 { lea rdi, [r15+d32] }
  else
    Emit3($48, $8D, $BD);                { lea rdi, [rbp+d32] }
  EmitNumber(LongWord(-8 * Slots), 4);
  Emit($B9);                             { mov ecx, slots }
  EmitNumber(Slots, 4);
  Emit2($31, $C0);                       { xor eax, eax }
  Emit3($F3, $48, $AB);                  { rep stosq }
end;

procedure EmitZeroFrameSlotsAt(Displacement, Slots: LongInt);
begin
  if Slots <= 0 then
    Exit;
  Emit3($48, $8D, $BD);                  { lea rdi, [rbp+d32] }
  EmitNumber(LongWord(Displacement), 4);
  Emit($B9);                             { mov ecx, slots }
  EmitNumber(Slots, 4);
  Emit2($31, $C0);                       { xor eax, eax }
  Emit3($F3, $48, $AB);                  { rep stosq }
end;

{ rax указує на місце призначення; занулити рівно Bytes байтів. }
procedure EmitZeroAddressBytes(Bytes: LongInt);
begin
  if Bytes <= 0 then
    Exit;
  Emit($FC);                             { cld }
  Emit3($48, $89, $C7);                  { mov rdi, rax }
  Emit($B9);                             { mov ecx, bytes }
  EmitNumber(Bytes, 4);
  Emit2($31, $C0);                       { xor eax, eax }
  Emit2($F3, $AA);                       { rep stosb }
end;

{ Прочитати значення за адресою в rax. }
procedure EmitLoadAtRax(T: TTypeId);
begin
  case T of
    ttByte, ttBoolean, ttChar: Emit3($0F, $B6, $00);
    ttShortInt: Emit4($48, $0F, $BE, $00);
    ttWord: Emit3($0F, $B7, $00);
    ttSmallInt: Emit4($48, $0F, $BF, $00);
    ttLongWord: Emit2($8B, $00);
    ttLongInt: Emit3($48, $63, $00);
  else
    Emit3($48, $8B, $00);
  end;
end;

{ Записати rax за адресою в rcx. }
procedure EmitStoreAtRcx(T: TTypeId);
begin
  case T of
    ttByte, ttBoolean, ttChar, ttShortInt: Emit2($88, $01);
    ttWord, ttSmallInt: Emit3($66, $89, $01);
    ttLongWord, ttLongInt: Emit2($89, $01);
  else
    Emit3($48, $89, $01);
  end;
end;

procedure EmitReturn;
begin
  if InFunction then
  begin
    if Routines[Current].ResultByRef then
      EmitLoad(ttInt64, plFrame, 16 + 8 * Routines[Current].ParameterCount, 0)
    else
      EmitLoad(StoreType(Routines[Current].ResultDesc), plFrame, ResultSlot, 0);
  end;
  Emit3($48, $89, $EC);                  { mov rsp, rbp }
  Emit2($5D, $C3);                       { pop rbp; ret }
end;

{ ---------- сталі ---------- }

function ClassIsInt(Cls: TClass): Boolean;
begin
  ClassIsInt := (Cls = ecS) or (Cls = ecU);
end;

{ Клас результату арифметики двох цілих; False, якщо поєднання не перевірене. }
function CombineInts(const L, R: TExpr; var Cls: TClass;
  AllowMixed: Boolean): Boolean;
begin
  CombineInts := True;
  Cls := ecS;
  if (L.Cls = ecU) and (R.Cls = ecU) then
    Cls := ecU
  else if (L.Cls = ecU) and R.IsConst and (R.Value >= 0) then
    Cls := ecU
  else if (R.Cls = ecU) and L.IsConst and (L.Value >= 0) then
    Cls := ecU
  { QWord із 32-бітним операндом (LongWord, Byte, Word, LongInt або
    стала) FPC рахує в беззнаковому 64: QWord(0) + LongInt(-1) =
    High(QWord), 0 + (-1) >= 0 - істина, і ділення беззнакове
    (High(QWord) div LongInt(-1) = 1). Тому така арифметика - ecU, а не
    ecS. Стіна: ui/src/vy_fat.pas:196, `Table + At div SectorBytes >=
    DiskSectors` (Table, DiskSectors: QWord; At: LongWord) - Кісточка
    відмовляла ceUnsupported. QWord з Int64 (64 біти) лишається
    знаковим: 0 + Int64(-1) >= 0 - хибне. }
  else if (L.Cls = ecU) and (R.Cls = ecS) and (R.Bits <= 32) then
    Cls := ecU
  else if (R.Cls = ecU) and (L.Cls = ecS) and (L.Bits <= 32) then
    Cls := ecU
  else if (L.Cls = ecU) or (R.Cls = ecU) then
  begin
    { Змішане знаково-беззнакове з 64-бітним знаковим (Int64). У
      ПОРІВНЯННІ воно лишається забороненим: незрозуміло, чи Q > I
      знакове, чи беззнакове - на це є refuse_mixed_unsigned. В
      АРИФМЕТИЦІ FPC дає знаковий результат (перевірено:
      QWord(10) + Int64(-1) = 9, не 2^64-1), тож там зводимо до ecS. }
    if AllowMixed then
      Cls := ecS
    else
      CombineInts := False;
  end;
end;

function FoldBinary(Op: LongInt; const L, R: TExpr; var Res: TExpr;
  Node: TAstNodeId): Boolean;
var
  Cls: TClass;
  A, B, V: Int64;
  Unsigned: Boolean;
begin
  FoldBinary := False;
  A := L.Value;
  B := R.Value;
  if ClassIsInt(L.Cls) and ClassIsInt(R.Cls) then
  begin
    if not CombineInts(L, R, Cls, (Op <> Ord(tkEqual)) and
       (Op <> Ord(tkNotEqual)) and (Op <> Ord(tkLess)) and
       (Op <> Ord(tkGreater)) and (Op <> Ord(tkLessEqual)) and
       (Op <> Ord(tkGreaterEqual))) then
      Exit;
    Unsigned := Cls = ecU;
    if Op = Ord(tkPlus) then Res := ConstExprOf(Cls, A + B)
    else if Op = Ord(tkMinus) then Res := ConstExprOf(Cls, A - B)
    else if Op = Ord(tkStar) then Res := ConstExprOf(Cls, A * B)
    else if (Op = Ord(tkDiv)) or (Op = Ord(tkMod)) then
    begin
      if B = 0 then
      begin
        Fail(ceNumberRange, Node);
        Exit(True);
      end;
      if Unsigned then
      begin
        if Op = Ord(tkDiv) then V := Int64(QWord(A) div QWord(B))
        else V := Int64(QWord(A) mod QWord(B));
      end
      else if Op = Ord(tkDiv) then
        V := A div B
      else
        V := A mod B;
      Res := ConstExprOf(Cls, V);
    end
    else if Op = Ord(tkAnd) then Res := ConstExprOf(Cls, A and B)
    else if Op = Ord(tkOr) then Res := ConstExprOf(Cls, A or B)
    else if Op = Ord(tkXor) then Res := ConstExprOf(Cls, A xor B)
    else if Op = Ord(tkShl) then
    begin
      { Межа зсуву 63 для обох класів, але клас лишається свій: беззнакове
        `QWord(1) shl 63` - це QWord 9223372036854775808 (так ядро будує
        маски, WSM_PAGING_NO_EXEC), а нетипізоване `1 shl 63` FPC рахує в
        Int64 і друкує як -9223372036854775808. Біти ті самі, різниця лише в
        класі, тож і клас не підміняємо. }
      if (B < 0) or (B > 63) or (A < 0) then
        Exit;
      if B = 63 then
        Res := ConstExprOf(Cls, Int64(QWord(A) shl B))
      else
        Res := ConstExprOf(Cls, A shl B);
    end
    else if Op = Ord(tkShr) then
    begin
      { Беззнакове зсувається логічно: A < 0 тут означає «біт 63 стоїть»,
        а не «число від'ємне». }
      if (B < 0) or (B > 63) then
        Exit;
      if Unsigned then
        Res := ConstExprOf(Cls, Int64(QWord(A) shr B))
      else if (A < 0) or (B > 62) then
        Exit
      else
        Res := ConstExprOf(Cls, A shr B);
    end
    else
    begin
      if Unsigned then
      begin
        if Op = Ord(tkEqual) then V := Ord(QWord(A) = QWord(B))
        else if Op = Ord(tkNotEqual) then V := Ord(QWord(A) <> QWord(B))
        else if Op = Ord(tkLess) then V := Ord(QWord(A) < QWord(B))
        else if Op = Ord(tkLessEqual) then V := Ord(QWord(A) <= QWord(B))
        else if Op = Ord(tkGreater) then V := Ord(QWord(A) > QWord(B))
        else if Op = Ord(tkGreaterEqual) then V := Ord(QWord(A) >= QWord(B))
        else Exit;
      end
      else
      begin
        if Op = Ord(tkEqual) then V := Ord(A = B)
        else if Op = Ord(tkNotEqual) then V := Ord(A <> B)
        else if Op = Ord(tkLess) then V := Ord(A < B)
        else if Op = Ord(tkLessEqual) then V := Ord(A <= B)
        else if Op = Ord(tkGreater) then V := Ord(A > B)
        else if Op = Ord(tkGreaterEqual) then V := Ord(A >= B)
        else Exit;
      end;
      Res := ConstExprOf(ecB, V);
    end;
    Exit(True);
  end;

  if (L.Cls = ecB) and (R.Cls = ecB) then
  begin
    if Op = Ord(tkAnd) then Res := ConstExprOf(ecB, A and B)
    else if Op = Ord(tkOr) then Res := ConstExprOf(ecB, A or B)
    else if Op = Ord(tkXor) then Res := ConstExprOf(ecB, A xor B)
    else if Op = Ord(tkEqual) then Res := ConstExprOf(ecB, Ord(A = B))
    else if Op = Ord(tkNotEqual) then Res := ConstExprOf(ecB, Ord(A <> B))
    else Exit;
    Exit(True);
  end;

  if (L.Cls = ecC) and (R.Cls = ecC) then
  begin
    if Op = Ord(tkEqual) then V := Ord(A = B)
    else if Op = Ord(tkNotEqual) then V := Ord(A <> B)
    else if Op = Ord(tkLess) then V := Ord(A < B)
    else if Op = Ord(tkLessEqual) then V := Ord(A <= B)
    else if Op = Ord(tkGreater) then V := Ord(A > B)
    else if Op = Ord(tkGreaterEqual) then V := Ord(A >= B)
    else Exit;
    Res := ConstExprOf(ecB, V);
    FoldBinary := True;
  end;
end;

{ Значення сталого виразу. False - вираз не стала (але й не помилка). }
{ Значення, обрізане до розрядності типу T з розширенням за його знаком. }
function WrapToType(T: TTypeId; Value: Int64): Int64;
begin
  case T of
    ttByte, ttChar: WrapToType := Byte(Value);
    ttWord: WrapToType := Word(Value);
    ttLongWord: WrapToType := LongWord(Value);
    ttShortInt: WrapToType := ShortInt(Value);
    ttSmallInt: WrapToType := SmallInt(Value);
    ttLongInt: WrapToType := LongInt(Value);
  else
    WrapToType := Value;
  end;
end;

function IsCastTarget(T: TTypeId): Boolean;
begin
  IsCastTarget := (T <> ttNone) and (T <> ttBoolean);
end;

function IsComparison(Op: LongInt): Boolean; forward;
function IsSetLiteralNode(Node: TAstNodeId): Boolean; forward;
function IsStringLiteralNode(Node: TAstNodeId): Boolean; forward;
function LiteralLength(Node: TAstNodeId): LongInt; forward;

{ Тип позначення (designator) без емісії коду: ім'я, поле запису, елемент
  масиву, розіменування вказівника. Потрібен там, де тип треба знати до
  коду - `SizeOf(S.Reserved)` (розмір поля запису) у згортанні констант.
  Це не заміна Designator: той самий шлях, але без жодного Emit. }
function DesignatorDesc(Node: TAstNodeId): LongInt;
var
  D, I, Offset, Length: LongInt;
  Symbol: TSymbol;
  Field: TAstNodeId;
begin
  DesignatorDesc := -1;
  if (Node < 0) or (Tree = nil) then
    Exit;
  case Tree^.Nodes[Node].Kind of
    akIdentifier:
      if FindSymbol(Node, Symbol) and not Symbol.IsConst then
        DesignatorDesc := Symbol.Desc;
    akFieldExpression:
      begin
        D := DesignatorDesc(Tree^.Nodes[Node].FirstChild);
        if (D < 0) or (Descs[D].Kind <> dkRecord) then
          Exit;
        Field := Tree^.Nodes[Node].LastChild;
        NameSpan(Field, Offset, Length);
        for I := Descs[D].FirstField to Descs[D].FirstField + Descs[D].FieldCount - 1 do
          if SameName(Fields[I].NameOffset, Fields[I].NameLength, Offset, Length) then
          begin
            DesignatorDesc := Fields[I].Desc;
            Exit;
          end;
      end;
    akIndexExpression:
      begin
        D := DesignatorDesc(Tree^.Nodes[Node].FirstChild);
        if D < 0 then
          Exit;
        if IsAnsiDesc(D) then
          DesignatorDesc := Ord(ttChar)
        else if IsPointerDesc(D) and (Descs[D].Target >= 0) then
          DesignatorDesc := Descs[D].Target
        else if Descs[D].Kind = dkArray then
          DesignatorDesc := Descs[D].Elem;
      end;
    akDereferenceExpression:
      begin
        D := DesignatorDesc(Tree^.Nodes[Node].FirstChild);
        if (D >= 0) and IsPointerDesc(D) and (Descs[D].Target >= 0) then
          DesignatorDesc := Descs[D].Target;
      end;
  end;
end;

{ Кодові сторінки FPC (System): CP_UTF8, CP_NONE, CP_ACP, CP_ASCII - сталі
  TSystemCodePage. Без них `SetCodePage(R, CP_UTF8, False)` у
  ui/src/vy_fat.pas:350 відмовляв ceUnknownName. }
function CodePageConst(Node: TAstNodeId; var E: TExpr): Boolean;
var
  Offset, Length: LongInt;
begin
  CodePageConst := True;
  NameSpan(Node, Offset, Length);
  if WordIs(Offset, Length, 'cp_utf8') then E := ConstExprOf(ecS, 65001)
  else if WordIs(Offset, Length, 'cp_none') then E := ConstExprOf(ecS, 65535)
  else if WordIs(Offset, Length, 'cp_ascii') then E := ConstExprOf(ecS, 20127)
  else if WordIs(Offset, Length, 'cp_acp') then E := ConstExprOf(ecS, 0)
  else CodePageConst := False;
end;

{ Цілі сталі FPC з System (у режимі fpc): MaxInt 32767 (так у FPC на всіх
  платформах), MaxSmallInt 32767, MaxLongInt 2147483647. Стіна:
  ui/src/vy_faily_view.pas:220 `FailyMove(-MaxInt div 2)`. }
function IntConstIdent(Node: TAstNodeId; var E: TExpr): Boolean;
var
  Offset, Length: LongInt;
begin
  IntConstIdent := True;
  NameSpan(Node, Offset, Length);
  if WordIs(Offset, Length, 'maxint') or
     WordIs(Offset, Length, 'maxsmallint') then
    E := ConstExprOf(ecS, 32767)
  else if WordIs(Offset, Length, 'maxlongint') then
    E := ConstExprOf(ecS, 2147483647)
  else
    IntConstIdent := False;
end;

function TryConst(Node: TAstNodeId; var E: TExpr): Boolean;
var
  Operand, Callee, Argument: TAstNodeId;
  L, R, X: TExpr;
  Symbol: TSymbol;
  Op, Offset, Length, D: LongInt;
  Mask: Int64;
  Bit: Int64;
  AllConst: Boolean;
begin
  TryConst := False;
  if (Failure <> ceNone) or (Node < 0) then
    Exit;
  Op := Tree^.Nodes[Node].OperatorCode;
  case Tree^.Nodes[Node].Kind of
    akExpression:
      if Tree^.Nodes[Node].OperatorCode = Ord(tkLBracket) then
      begin
        { Стала множина [a, b, ...]: бітова маска. }
        Mask := 0;
        AllConst := True;
        Operand := Tree^.Nodes[Node].FirstChild;
        while Operand >= 0 do
        begin
          { Діапазон lo..hi у конструкторі множини - це всі біти від lo до hi. }
          if (Tree^.Nodes[Operand].Kind = akBinaryExpression) and
             (Tree^.Nodes[Operand].OperatorCode = Ord(tkRange)) and
             TryConst(Tree^.Nodes[Operand].FirstChild, L) and
             TryConst(Tree^.Nodes[Operand].LastChild, R) and
             (L.Value >= 0) and (R.Value < 32) and (L.Value <= R.Value) then
          begin
            Bit := L.Value;
            while Bit <= R.Value do
            begin
              Mask := Mask or (Int64(1) shl Bit);
              Inc(Bit);
            end;
          end
          else if TryConst(Operand, L) and (L.Value >= 0) and (L.Value < 32) then
            Mask := Mask or (Int64(1) shl L.Value)
          else
            AllConst := False;
          Operand := Tree^.Nodes[Operand].NextSibling;
        end;
        if AllConst then
        begin
          { Маска - значення LongWord: біт 31 ще додатний, тож клас
            знаковий. З ecU присвоєння множині відхилялося б:
            Assignable не пускає беззнакову сталу в жоден тип, крім QWord. }
          E := ConstExprOf(ecS, Mask);
          TryConst := True;
        end;
      end
      else
        TryConst := TryConst(Tree^.Nodes[Node].LastChild, E);

    akSetLiteral:
      begin
        { Стала множина: бітова маска зі сталих елементів. }
        Mask := 0;
        Operand := Tree^.Nodes[Node].FirstChild;
        AllConst := True;
        while Operand >= 0 do
        begin
          { Діапазон lo..hi у конструкторі множини - це всі біти від lo до hi. }
          if (Tree^.Nodes[Operand].Kind = akBinaryExpression) and
             (Tree^.Nodes[Operand].OperatorCode = Ord(tkRange)) and
             TryConst(Tree^.Nodes[Operand].FirstChild, L) and
             TryConst(Tree^.Nodes[Operand].LastChild, R) and
             (L.Value >= 0) and (R.Value < 32) and (L.Value <= R.Value) then
          begin
            Bit := L.Value;
            while Bit <= R.Value do
            begin
              Mask := Mask or (Int64(1) shl Bit);
              Inc(Bit);
            end;
          end
          else if TryConst(Operand, L) and (L.Value >= 0) and (L.Value < 32) then
            Mask := Mask or (Int64(1) shl L.Value)
          else
            AllConst := False;
          Operand := Tree^.Nodes[Operand].NextSibling;
        end;
        if AllConst then
        begin
          { Маска - значення LongWord: біт 31 ще додатний, тож клас
            знаковий. З ecU присвоєння множині відхилялося б:
            Assignable не пускає беззнакову сталу в жоден тип, крім QWord. }
          E := ConstExprOf(ecS, Mask);
          TryConst := True;
        end;
      end;

    akIntegerLiteral:
      begin
        if Tree^.Nodes[Node].Value > QWord(9223372036854775807) then
          E := ConstExprOf(ecU, Int64(Tree^.Nodes[Node].Value))
        else
          E := ConstExprOf(ecS, Int64(Tree^.Nodes[Node].Value));
        TryConst := True;
      end;

    { Дійсного літерала кодогенератор не знає: Double у ньому немає
      взагалі. Згортати його в ціле було б мовчазною помилкою, тож
      відмова - тут, однакова для виразу, сталої й масиву сталої. }
    akRealLiteral:
      Fail(ceUnsupported, Node);

    akCharacterLiteral:
      begin
        E := ConstExprOf(ecC, Int64(Tree^.Nodes[Node].Value));
        TryConst := True;
      end;

    akBooleanLiteral:
      begin
        E := ConstExprOf(ecB, Int64(Tree^.Nodes[Node].Value));
        TryConst := True;
      end;

    akNilLiteral:
      begin
        E := ConstExprOf(ecP, 0);
        TryConst := True;
      end;

    akIdentifier:
      if FindSymbol(Node, Symbol) and Symbol.IsConst then
      begin
        E := Symbol.ConstExpr;
        TryConst := True;
      end
      else if CodePageConst(Node, E) then
        TryConst := True
      else if IntConstIdent(Node, E) then
        TryConst := True;

    akUnaryExpression:
      begin
        Operand := Tree^.Nodes[Node].FirstChild;
        if not TryConst(Operand, X) then
          Exit;
        if Op = Ord(tkMinus) then
        begin
          if X.Cls <> ecS then
            Exit;
          E := ConstExprOf(ecS, -X.Value);
          TryConst := True;
        end
        else if Op = Ord(tkPlus) then
        begin
          if not ClassIsInt(X.Cls) then
            Exit;
          E := X;
          TryConst := True;
        end
        else if Op = Ord(tkNot) then
        begin
          if X.Cls = ecB then
            E := ConstExprOf(ecB, X.Value xor 1)
          else if X.Cls = ecS then
          begin
            { `not` лишається в типі сталої, як у FPC: `const C: Byte = 5`
              дає `not C` = 250, а не -6. Без цього згорнуте -6 не проходило
              перевірку меж при присвоєнні в Byte - ceNumberRange на
              коректній програмі. }
            Mask := not X.Value;
            if (X.TypeId <> ttNone) and (TypeBits(X.TypeId) < 64) then
            begin
              Mask := Mask and ((Int64(1) shl TypeBits(X.TypeId)) - 1);
              if X.TypeId = ttShortInt then
                Mask := Int64(ShortInt(Mask))
              else if X.TypeId = ttSmallInt then
                Mask := Int64(SmallInt(Mask));
            end;
            E := ConstExprOf(ecS, Mask);
            E.Bits := X.Bits;
            E.Narrow := X.Narrow;
            E.TypeId := X.TypeId;
          end
          else
            Exit;
          TryConst := True;
        end;
      end;

    akBinaryExpression:
      begin
        { Конструктор множини праворуч чи ліворуч: + - * дали б цілу
          арифметику. Хай це вирішує Binary, а не згортка. }
        if ((Op = Ord(tkPlus)) or (Op = Ord(tkMinus)) or
            (Op = Ord(tkStar))) and
           (IsSetLiteralNode(Tree^.Nodes[Node].FirstChild) or
            IsSetLiteralNode(Tree^.Nodes[Node].LastChild)) then
          Exit;
        if not TryConst(Tree^.Nodes[Node].FirstChild, L) then
          Exit;
        if not TryConst(Tree^.Nodes[Node].LastChild, R) then
          Exit;
        if IsEnumerationDesc(L.Desc) or IsEnumerationDesc(R.Desc) then
        begin
          { Операнд без дескриптора - типізована стала переліку; її
            значення і є порядковим номером, тож вона сумісна з будь-яким
            переліком. Збігу дескрипторів вимагаємо лише тоді, коли він
            є в ОБОХ. }
          if not IsComparison(Op) or
             ((L.Desc >= 0) and (R.Desc >= 0) and (L.Desc <> R.Desc)) then
          begin
            Fail(ceTypeMismatch, Node);
            Exit;
          end;
        end;
        TryConst := FoldBinary(Op, L, R, E, Node);
      end;

    akCallExpression:
      begin
        Callee := Tree^.Nodes[Node].FirstChild;
        Argument := Tree^.Nodes[Callee].NextSibling;
        if (Argument < 0) or (Tree^.Nodes[Argument].NextSibling >= 0) then
          Exit;
        if NameIs(Callee, 'sizeof') then
        begin
          { `SizeOf(P^)` - розмір цілі вказівника, а не самого вказівника.
            Форма з ядра: `FillChar(Block^, SizeOf(Block^), 0)`. }
          if Tree^.Nodes[Argument].Kind = akDereferenceExpression then
          begin
            Operand := Tree^.Nodes[Argument].FirstChild;
            if (Operand < 0) or
               (Tree^.Nodes[Operand].Kind <> akIdentifier) or
               not FindSymbol(Operand, Symbol) or
               not IsPointerDesc(Symbol.Desc) or
               (Descs[Symbol.Desc].Target < 0) then
              Exit;
            E := ConstExprOf(ecS, Descs[Descs[Symbol.Desc].Target].Size);
            TryConst := True;
            Exit;
          end;
          { `SizeOf(S.Reserved)` - розмір поля запису (форма з wsm_komora_read).
            Тип дає DesignatorDesc, без емісії коду: далі це та сама стала. }
          if Tree^.Nodes[Argument].Kind in [akFieldExpression, akIndexExpression] then
          begin
            D := DesignatorDesc(Argument);
            if D < 0 then
              Exit;
            E := ConstExprOf(ecS, Descs[D].Size);
            TryConst := True;
            Exit;
          end;
          if (Tree^.Nodes[Argument].Kind <> akIdentifier) and
             (Tree^.Nodes[Argument].Kind <> akNamedType) then
            Exit;
          NameSpan(Argument, Offset, Length);
          if FindSymbol(Argument, Symbol) and not Symbol.IsConst then
            E := ConstExprOf(ecS, Descs[Symbol.Desc].Size)
          else if FindUserType(Offset, Length) >= 0 then
            E := ConstExprOf(ecS,
              Descs[UserTypes[FindUserType(Offset, Length)].Desc].Size)
          else if TypeByName(Offset, Length) <> ttNone then
            E := ConstExprOf(ecS, TypeSize(TypeByName(Offset, Length)))
          else
            Exit;
          TryConst := True;
        end
        else if NameIs(Callee, 'ord') and TryConst(Argument, X) then
        begin
          if (X.Cls = ecU) and not IsEnumerationDesc(X.Desc) then
            Exit;
          E := ConstExprOf(ecS, X.Value);
          TryConst := True;
        end
        else if NameIs(Callee, 'chr') and TryConst(Argument, X) then
        begin
          if (X.Cls <> ecS) or (X.Value < 0) or (X.Value > 255) then
            Exit;
          E := ConstExprOf(ecC, X.Value);
          TryConst := True;
        end
        else if IsCastTarget(TypeByName(Tree^.Nodes[Callee].StartOffset,
          NodeLength(Callee))) and TryConst(Argument, X) and
          ((X.Cls = ecS) or (X.Cls = ecU) or (X.Cls = ecC)) then
        begin
          { Приведення сталої: LongWord($564D5868), QWord(1). }
          E := ExprOfType(TypeByName(Tree^.Nodes[Callee].StartOffset,
            NodeLength(Callee)));
          E.IsConst := True;
          E.Value := WrapToType(E.TypeId, X.Value);
          TryConst := True;
        end;
      end;
  end;
end;

{ ---------- вирази ---------- }

function Expression(Node: TAstNodeId): TExpr; forward;
function CompareByteExpr(Node, Callee: TAstNodeId): TExpr; forward;
function AnsiCastExpr(Node, Callee: TAstNodeId): TExpr; forward;

{ Чи Callee - приведення до AnsiString: AnsiString(X), RawByteString(X)
  або UTF8String(X). UTF8String має той самий рядковий ABI; автоматичного
  перетворення кодової сторінки ця підмножина не виконує. }
function IsAnsiCastName(Callee: TAstNodeId): Boolean;
begin
  IsAnsiCastName := (Callee >= 0) and
    (Tree^.Nodes[Callee].Kind in [akIdentifier, akNamedType]) and
    (NameIs(Callee, 'ansistring') or NameIs(Callee, 'rawbytestring') or
     NameIs(Callee, 'utf8string'));
end;

{ ---------- складені типи ---------- }

function AlignUp(Value, Align: LongInt): LongInt;
begin
  AlignUp := ((Value + Align - 1) div Align) * Align;
end;

{ TMemoryManager із System FPC 3.3.1, яким збирається ядро: запис на 104
  байти, 13 полів (останнє, TryGetMem, у 3.2.2 ще нема). Він
  оголошений у System, а не в дереві, тож опис будується з констант:
  розкладка та сама, що в FPC (NeedLock 0, далі вісім покажчиків через 8
  байтів). Перші шість покажчиків - функції купи з підписами (щоб
  `MM.GetMem := @MmGetMem` перевірявся типом поля); InitThread, DoneThread
  і RelocateHeap - процедури без параметрів; GetHeapStatus і
  GetFPCHeapStatus - просто вказівники: їхні результати-записи
  THeapStatus/TFPCHeapStatus поза підмножиною, а розкладка від цього не
  залежить (8 байтів). Опис один на компіляцію (MemoryManagerDescCache),
  як у скалярних типів. }
function MemoryManagerDesc(Node: TAstNodeId): LongInt;
var
  D, I, Offset, MaxAlign: LongInt;
  Names: array[0..12] of PChar;
  Lens: array[0..12] of LongInt;
  FieldDescs: array[0..12] of LongInt;
  PtrDesc: LongInt;

  function AddSig(IsFunc: Boolean; Count: LongInt; First, Second: LongInt;
    FirstByRef: Boolean; ResultDesc: LongInt): LongInt;
  begin
    AddSig := -1;
    if SigCount >= MaxSigs then
    begin
      Fail(ceTooLarge, Node);
      Exit;
    end;
    AddSig := SigCount;
    Inc(SigCount);
    FillChar(SigRoutines[SigCount - 1], SizeOf(TRoutine), 0);
    SigRoutines[SigCount - 1].Position := -1;
    SigRoutines[SigCount - 1].ParameterCount := Count;
    SigRoutines[SigCount - 1].NamedCount := Count;
    if Count >= 1 then
    begin
      SigRoutines[SigCount - 1].ParameterDesc[0] := First;
      SigRoutines[SigCount - 1].ByReference[0] := FirstByRef;
    end;
    if Count >= 2 then
      SigRoutines[SigCount - 1].ParameterDesc[1] := Second;
    if IsFunc then
    begin
      SigRoutines[SigCount - 1].IsFunction := True;
      SigRoutines[SigCount - 1].ResultDesc := ResultDesc;
      SigRoutines[SigCount - 1].ResultType := StoreType(ResultDesc);
    end;
  end;

  function ProcField(S: LongInt): LongInt;
  begin
    ProcField := NewDesc(dkPointer, Node);
    if ProcField >= 0 then
    begin
      Descs[ProcField].Size := 8;
      Descs[ProcField].Align := 8;
      Descs[ProcField].Sig := S;
    end;
  end;

begin
  if MemoryManagerDescCache >= 0 then
    Exit(MemoryManagerDescCache);
  D := NewDesc(dkRecord, Node);
  if D < 0 then
    Exit(-1);
  PtrDesc := PointerTo(-1, Node);
  if Failure <> ceNone then
    Exit(-1);
  Names[0] := 'NeedLock'; Lens[0] := 8;
  Names[1] := 'GetMem'; Lens[1] := 6;
  Names[2] := 'FreeMem'; Lens[2] := 7;
  Names[3] := 'FreeMemSize'; Lens[3] := 11;
  Names[4] := 'AllocMem'; Lens[4] := 8;
  Names[5] := 'ReAllocMem'; Lens[5] := 10;
  Names[6] := 'MemSize'; Lens[6] := 7;
  Names[7] := 'InitThread'; Lens[7] := 10;
  Names[8] := 'DoneThread'; Lens[8] := 10;
  Names[9] := 'RelocateHeap'; Lens[9] := 12;
  Names[10] := 'GetHeapStatus'; Lens[10] := 13;
  Names[11] := 'GetFPCHeapStatus'; Lens[11] := 16;
  Names[12] := 'TryGetMem'; Lens[12] := 9;
  FieldDescs[0] := Ord(ttBoolean);
  FieldDescs[1] := ProcField(AddSig(True, 1, Ord(ttQWord), -1, False, PtrDesc));
  FieldDescs[2] := ProcField(AddSig(True, 1, PtrDesc, -1, False, Ord(ttQWord)));
  FieldDescs[3] := ProcField(AddSig(True, 2, PtrDesc, Ord(ttQWord), False,
    Ord(ttQWord)));
  FieldDescs[4] := ProcField(AddSig(True, 1, Ord(ttQWord), -1, False, PtrDesc));
  FieldDescs[5] := ProcField(AddSig(True, 2, PtrDesc, Ord(ttQWord), True,
    PtrDesc));
  FieldDescs[6] := ProcField(AddSig(True, 1, PtrDesc, -1, False, Ord(ttQWord)));
  FieldDescs[7] := ProcField(AddSig(False, 0, -1, -1, False, 0));
  FieldDescs[8] := ProcField(AddSig(False, 0, -1, -1, False, 0));
  FieldDescs[9] := ProcField(AddSig(False, 0, -1, -1, False, 0));
  FieldDescs[10] := PtrDesc;
  FieldDescs[11] := PtrDesc;
  FieldDescs[12] := ProcField(AddSig(True, 1, Ord(ttQWord), -1, False, PtrDesc));
  if Failure <> ceNone then
    Exit(-1);
  Offset := 0;
  MaxAlign := 1;
  for I := 0 to 12 do
  begin
    if FieldCount >= MaxFields then
    begin
      Fail(ceTooLarge, Node);
      Exit(-1);
    end;
    Offset := AlignUp(Offset, Descs[FieldDescs[I]].Align);
    Fields[FieldCount].NameOffset := PtrInt(Names[I]);
    Fields[FieldCount].NameLength := Lens[I];
    Fields[FieldCount].Offset := Offset;
    Fields[FieldCount].Desc := FieldDescs[I];
    Fields[FieldCount].ReadOnly := False;
    Inc(FieldCount);
    Offset := Offset + Descs[FieldDescs[I]].Size;
    if Descs[FieldDescs[I]].Align > MaxAlign then
      MaxAlign := Descs[FieldDescs[I]].Align;
  end;
  Descs[D].FirstField := FieldCount - 13;
  Descs[D].FieldCount := 13;
  Descs[D].Align := MaxAlign;
  Descs[D].Size := AlignUp(Offset, MaxAlign);
  MemoryManagerDescCache := D;
  MemoryManagerDesc := D;
end;

{ Вказівник на порожній непрозорий запис: PEventState і PRTLEvent із
  System FPC (SizeOf(P^) = 0). Опис один на компіляцію. }
function OpaquePointerDesc(Node: TAstNodeId): LongInt;
var
  Rec, Ptr: LongInt;
begin
  if OpaquePointerDescCache >= 0 then
    Exit(OpaquePointerDescCache);
  Rec := NewDesc(dkRecord, Node);
  if Rec < 0 then
    Exit(-1);
  Descs[Rec].Size := 0;
  Descs[Rec].Align := 1;
  Descs[Rec].FirstField := 0;
  Descs[Rec].FieldCount := 0;
  Ptr := PointerTo(Rec, Node);
  if Ptr < 0 then
    Exit(-1);
  OpaquePointerDescCache := Ptr;
  OpaquePointerDesc := Ptr;
end;

function NamedTypeDesc(Node: TAstNodeId): LongInt;
var
  Offset, Length, Index: LongInt;
  Bound: TExpr;
begin
  Offset := Tree^.Nodes[Node].StartOffset;
  Length := NodeLength(Node);
  while (Length > 0) and (Text[Offset + Length - 1] <= ' ') do
    Dec(Length);
  if TypeByName(Offset, Length) <> ttNone then
    Exit(Ord(TypeByName(Offset, Length)));
  { `string[<стала>]`: у Value вузла лише літерал, тож довжину беремо з
    дочірнього виразу. Межа та сама, що для літерала: 1..255. }
  if (Tree^.Nodes[Node].Value = 0) and
     (Tree^.Nodes[Node].FirstChild >= 0) and (Length > 7) and
     WordIs(Offset, 7, 'string[') then
  begin
    if (not TryConst(Tree^.Nodes[Node].FirstChild, Bound)) or
       (Bound.Cls <> ecS) or (Bound.Value < 1) or (Bound.Value > 255) then
    begin
      Fail(ceUnsupported, Node);
      Exit(-1);
    end;
    Exit(ShortStringDesc(Node, LongInt(Bound.Value)));
  end;
  if Tree^.Nodes[Node].Value > 0 then
  begin
    if Tree^.Nodes[Node].Value > 255 then
    begin
      Fail(ceUnsupported, Node);
      Exit(-1);
    end;
    Exit(ShortStringDesc(Node, LongInt(Tree^.Nodes[Node].Value)));
  end;
  { Стандартні вказівники FPC на скаляри: PByte = ^Byte тощо. }
  if WordIs(Offset, Length, 'pointer') then Exit(PointerTo(-1, Node));
  if WordIs(Offset, Length, 'pbyte') then Exit(PointerTo(Ord(ttByte), Node));
  if WordIs(Offset, Length, 'pword') then Exit(PointerTo(Ord(ttWord), Node));
  if WordIs(Offset, Length, 'plongword') then Exit(PointerTo(Ord(ttLongWord), Node));
  if WordIs(Offset, Length, 'pdword') then Exit(PointerTo(Ord(ttLongWord), Node));
  if WordIs(Offset, Length, 'pqword') then Exit(PointerTo(Ord(ttQWord), Node));
  if WordIs(Offset, Length, 'plongint') then Exit(PointerTo(Ord(ttLongInt), Node));
  if WordIs(Offset, Length, 'pint64') then Exit(PointerTo(Ord(ttInt64), Node));
  if WordIs(Offset, Length, 'pansichar') then Exit(PointerTo(Ord(ttChar), Node));
  if WordIs(Offset, Length, 'pchar') then Exit(PointerTo(Ord(ttChar), Node));
  { PUnicodeChar і PWideChar - вказівники на 16-бітний символ. UnicodeChar і
    WideChar Кісточка тримає як ttWord (та сама розкладка 2 байти й
    беззнакове значення; окремого символьного типу на 16 біт немає).
    Стіна - kernel/src/wsm.rtlboot.pas:84 (KernelUnicodeToAnsi). }
  if WordIs(Offset, Length, 'punicodechar') or
     WordIs(Offset, Length, 'pwidechar') then
    Exit(PointerTo(Ord(ttWord), Node));
  if WordIs(Offset, Length, 'shortstring') then
    Exit(ShortStringDesc(Node, 255));
  { `string` - це ShortString[255] у режимі коротких рядків. У режимі H+
    те саме ім'я означає AnsiString, тож там лишається відмова. }
  if WordIs(Offset, Length, 'ansistring') or
     WordIs(Offset, Length, 'utf8string') then
    Exit(AnsiStringDesc(Node));
  { `RawByteString` - та сама розкладка AnsiString без кодової сторінки:
    вказівник на дані й заголовок довжини. Кісточка кодової сторінки не
    моделює взагалі, тож окремого типу не треба. }
  if WordIs(Offset, Length, 'rawbytestring') then
    Exit(AnsiStringDesc(Node));
  { UnicodeString - 16-бітний рядок System FPC. Довжина в заголовку - в
    байтах, тож опис окремий від AnsiString; див. IsUnicodeDesc. }
  if WordIs(Offset, Length, 'unicodestring') then
    Exit(UnicodeStringDesc(Node));
  { UTF8String - стандартний AnsiString(65001): той самий x86-64 ABI.
    Профіль зберігає UTF-8 байти, runtime-перекодування не виконується. }
  if WordIs(Offset, Length, 'utf8string') then
    Exit(AnsiStringDesc(Node));
  { `string` - ShortString[255] у режимі коротких рядків і AnsiString у H+.
    Довгі рядки тепер мають власний опис, тож відмова на директиві більше не
    потрібна; сама підмножина AnsiString описана біля PoolAddAnsiString. }
  if WordIs(Offset, Length, 'string') then
  begin
    if ModuleLongStrings then
      Exit(AnsiStringDesc(Node));
    Exit(ShortStringDesc(Node, 255));
  end;
  { Нетипізований файл `file`. `file of T` поки не підтримується: опис
    отримує саме ім'я `file`, а `of T` лишається за його межами. }
  if WordIs(Offset, Length, 'file') then
    Exit(FileDesc(Node));
  { TMemoryManager - запис System FPC 3.2.2 (менеджер купи): стіна
    kernel/src/wsm.kheap.pas:330 (`MM: TMemoryManager`). }
  if WordIs(Offset, Length, 'tmemorymanager') then
    Exit(MemoryManagerDesc(Node));
  { PEventState і PRTLEvent - вказівники System FPC на порожні записи
    (SizeOf(P^) = 0): через них TThreadManager у kernel/src/wsm.rtlboot.pas
    (NoBasicEvent, NoEvent) оголошує події. }
  if WordIs(Offset, Length, 'peventstate') or
     WordIs(Offset, Length, 'prtlevent') then
    Exit(OpaquePointerDesc(Node));
  Index := FindUserType(Offset, Length);
  if Index < 0 then
  begin
    Fail(ceUnsupported, Node);
    Exit(-1);
  end;
  NamedTypeDesc := UserTypes[Index].Desc;
end;

{ Чи це ім'я вже щось означає як тип: вбудований скаляр,
  стандартний вказівник FPC чи вже оголошений користувацький тип. }
function IsKnownTypeName(Offset, Length: LongInt): Boolean;
begin
  IsKnownTypeName := True;
  if TypeByName(Offset, Length) <> ttNone then
    Exit;
  if WordIs(Offset, Length, 'pointer') or WordIs(Offset, Length, 'pbyte') or
     WordIs(Offset, Length, 'pword') or WordIs(Offset, Length, 'plongword') or
     WordIs(Offset, Length, 'pdword') or WordIs(Offset, Length, 'pqword') or
     WordIs(Offset, Length, 'plongint') or WordIs(Offset, Length, 'pint64') or
     WordIs(Offset, Length, 'pansichar') or WordIs(Offset, Length, 'pchar') or
     WordIs(Offset, Length, 'punicodechar') or WordIs(Offset, Length, 'pwidechar') or
     WordIs(Offset, Length, 'shortstring') or
     WordIs(Offset, Length, 'rawbytestring') or
     WordIs(Offset, Length, 'unicodestring') or
     WordIs(Offset, Length, 'utf8string') or
     WordIs(Offset, Length, 'utf8string') or
     WordIs(Offset, Length, 'file') or
     WordIs(Offset, Length, 'tmemorymanager') or
     WordIs(Offset, Length, 'peventstate') or
     WordIs(Offset, Length, 'prtlevent') or
     (WordIs(Offset, Length, 'string') and not ModuleLongStrings) then
    Exit;
  if FindUserType(Offset, Length) >= 0 then
    Exit;
  IsKnownTypeName := False;
end;

{ Місце для типу, названого до оголошення. Повертає індекс у Descs,
  який пізніше заповниться справжнім описом. }
function ForwardTypeDesc(Node: TAstNodeId): LongInt;
var
  Offset, Length, Index, D: LongInt;
begin
  Offset := Tree^.Nodes[Node].StartOffset;
  Length := NodeLength(Node);
  while (Length > 0) and (Text[Offset + Length - 1] <= ' ') do
    Dec(Length);
  Index := FindUserType(Offset, Length);
  if Index >= 0 then
    Exit(UserTypes[Index].Desc);
  if UserTypeCount >= MaxUserTypes then
  begin
    Fail(ceTooLarge, Node);
    Exit(-1);
  end;
  D := NewDesc(dkScalar, Node);
  if D < 0 then
    Exit(-1);
  Descs[D].Size := 0;
  Descs[D].Align := 1;
  UserTypes[UserTypeCount].NameOffset := PtrInt(Text) + Offset;
  UserTypes[UserTypeCount].NameLength := Length;
  UserTypes[UserTypeCount].Module := CompilingModule;
  UserTypes[UserTypeCount].Desc := D;
  UserTypes[UserTypeCount].IsForward := True;
  Inc(UserTypeCount);
  ForwardTypeDesc := D;
end;



function ResolveType(Node: TAstNodeId): LongInt; forward;

function ArrayDesc(Node: TAstNodeId): LongInt;
var
  Bounds: array[0..15] of Int64;
  Child, Last: TAstNodeId;
  Dims, I, Elem, IndexDesc: LongInt;
  Lo, Hi: TExpr;
  D: LongInt;
  Total: Int64;
begin
  ArrayDesc := -1;
  Dims := 0;
  Child := Tree^.Nodes[Node].FirstChild;
  Last := Tree^.Nodes[Node].LastChild;
  if Tree^.Nodes[Node].Value = KISTOCHKA_ARRAY_INDEX_TYPE then
  begin
    { `array[TEnum] of T`: один вимір, а межами є діапазон значень
      переліку (0..High(TEnum)), як у FPC. Індекс-тип мусить бути
      переліком; Byte, Boolean чи Char лишаються відмовою, бо їхня
      місткість не виводиться з оголошення типу. }
    if (Child < 0) or (Child = Last) or
       (Tree^.Nodes[Child].NextSibling <> Last) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    IndexDesc := NamedTypeDesc(Child);
    if IndexDesc < 0 then
      Exit;
    if Descs[IndexDesc].Kind <> dkEnum then
    begin
      Fail(ceUnsupported, Child);
      Exit;
    end;
    Elem := ResolveType(Last);
    if Elem < 0 then
      Exit;
    Total := (Int64(Descs[IndexDesc].Hi) - Descs[IndexDesc].Lo + 1) *
      Descs[Elem].Size;
    if Total > MaxStaticAggregate then
    begin
      Fail(ceTooLarge, Node);
      Exit;
    end;
    D := NewDesc(dkArray, Node);
    if D < 0 then
      Exit;
    Descs[D].Lo := Descs[IndexDesc].Lo;
    Descs[D].Hi := Descs[IndexDesc].Hi;
    Descs[D].Elem := Elem;
    Descs[D].Size := LongInt(Total);
    Descs[D].Align := Descs[Elem].Align;
    ArrayDesc := D;
    Exit;
  end;
  while (Child >= 0) and (Child <> Last) do
  begin
    if Dims >= 8 then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    Lo := ConstExprOf(ecS, 0);
    Hi := Lo;
    if (not TryConst(Child, Lo)) or (Lo.Cls <> ecS) then
    begin
      Fail(ceUnsupported, Child);
      Exit;
    end;
    Child := Tree^.Nodes[Child].NextSibling;
    if (Child < 0) or (Child = Last) or (not TryConst(Child, Hi)) or
       (Hi.Cls <> ecS) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if (Lo.Value > Hi.Value) or (Lo.Value < -2147483648) or
       (Hi.Value > 2147483647) then
    begin
      Fail(ceNumberRange, Child);
      Exit;
    end;
    Bounds[2 * Dims] := Lo.Value;
    Bounds[2 * Dims + 1] := Hi.Value;
    Inc(Dims);
    Child := Tree^.Nodes[Child].NextSibling;
  end;
  if Dims = 0 then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Elem := ResolveType(Last);
  if Elem < 0 then
    Exit;
  for I := Dims - 1 downto 0 do
  begin
    Total := (Bounds[2 * I + 1] - Bounds[2 * I] + 1) * Descs[Elem].Size;
    if Total > MaxStaticAggregate then
    begin
      Fail(ceTooLarge, Node);
      Exit;
    end;
    D := NewDesc(dkArray, Node);
    if D < 0 then
      Exit;
    Descs[D].Lo := Bounds[2 * I];
    Descs[D].Hi := Bounds[2 * I + 1];
    Descs[D].Elem := Elem;
    Descs[D].Size := LongInt(Total);
    Descs[D].Align := Descs[Elem].Align;
    Elem := D;
  end;
  ArrayDesc := Elem;
end;

function RecordDesc(Node: TAstNodeId): LongInt;
var
  Declaration, TypeNode, Name: TAstNodeId;
  FieldDesc, D, Offset, MaxAlign, I, First: LongInt;
  Pack, FieldAlign: LongInt;
  NameOffset, NameLength: LongInt;
begin
  RecordDesc := -1;
  D := NewDesc(dkRecord, Node);
  if D < 0 then
    Exit;
  First := FieldCount;
  Offset := 0;
  MaxAlign := 1;
  { Стеля вирівнювання з AST: 0 - природне ($PACKRECORDS 8/DEFAULT),
    1/2/4 - з директиви $PACKRECORDS або `packed record`. Поле стає на
    AlignUp(Offset, min(поле, стеля)), а сам запис має вирівнювання
    min(найбільше поле, стеля) і хвіст до нього ж. }
  Pack := LongInt(Tree^.Nodes[Node].Value);
  Declaration := Tree^.Nodes[Node].FirstChild;
  while (Declaration >= 0) and (Failure = ceNone) do
  begin
    if Tree^.Nodes[Declaration].Kind <> akVariableDeclaration then
    begin
      Fail(ceUnsupported, Declaration);
      Exit;
    end;
    if Tree^.Nodes[Declaration].Value = KISTOCHKA_VAR_EXPORT then
    begin
      Fail(ceUnsupported, Declaration);   { export name: символ для лінкера }
      Exit;
    end;
    TypeNode := Tree^.Nodes[Declaration].LastChild;
    FieldDesc := ResolveType(TypeNode);
    if FieldDesc < 0 then
      Exit;
    Name := Tree^.Nodes[Declaration].FirstChild;
    while (Name >= 0) and (Name <> TypeNode) do
    begin
      if (Tree^.Nodes[Name].Kind <> akIdentifier) or
         (FieldCount >= MaxFields) then
      begin
        Fail(ceUnsupported, Name);
        Exit;
      end;
      NameSpan(Name, NameOffset, NameLength);
      for I := First to FieldCount - 1 do
        if SameName(Fields[I].NameOffset, Fields[I].NameLength, NameOffset,
          NameLength) then
        begin
          Fail(ceDuplicateName, Name);
          Exit;
        end;
      FieldAlign := Descs[FieldDesc].Align;
      if (Pack > 0) and (FieldAlign > Pack) then
        FieldAlign := Pack;
      Offset := AlignUp(Offset, FieldAlign);
      Fields[FieldCount].NameOffset := PtrInt(Text) + NameOffset;
      Fields[FieldCount].NameLength := NameLength;
      Fields[FieldCount].Offset := Offset;
      Fields[FieldCount].Desc := FieldDesc;
      Inc(FieldCount);
      Offset := Offset + Descs[FieldDesc].Size;
      if Descs[FieldDesc].Align > MaxAlign then
        MaxAlign := Descs[FieldDesc].Align;
      Name := Tree^.Nodes[Name].NextSibling;
    end;
    Declaration := Tree^.Nodes[Declaration].NextSibling;
  end;
  if (FieldCount = First) or (Offset > MaxAggregate) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  if (Pack > 0) and (MaxAlign > Pack) then
    MaxAlign := Pack;
  Descs[D].FirstField := First;
  Descs[D].FieldCount := FieldCount - First;
  Descs[D].Align := MaxAlign;
  Descs[D].Size := AlignUp(Offset, MaxAlign);
  RecordDesc := D;
end;

{ `array of T` у списку параметрів: вказівник на елемент. Довжину
  передаємо окремим прихованим слотом, тож дескриптор - звичайний
  вказівник із ціллю, а IsOpenArrayDesc каже, що виклик мусить додати
  ще й довжину. }
function OpenArrayDesc(Node: TAstNodeId): LongInt;
var
  Elem, D: LongInt;
begin
  OpenArrayDesc := -1;
  Elem := ResolveType(Tree^.Nodes[Node].FirstChild);
  if Elem < 0 then
    Exit;
  D := NewDesc(dkPointer, Node);
  if D < 0 then
    Exit;
  Descs[D].Size := 8;
  Descs[D].Align := 8;
  Descs[D].Target := Elem;
  IsOpenArrayDesc[D] := True;
  OpenArrayDesc := D;
end;

{ Динамічний масив `array of T` у оголошенні типу: вказівник на дані.
  Довжина лежить у заголовку перед даними ([ptr-8]), тож Length/High
  читають її звідти, а SetLength виділяє новий блок з арени. }
function DynArrayDesc(Node: TAstNodeId): LongInt;
var
  Elem, D: LongInt;
begin
  DynArrayDesc := -1;
  Elem := ResolveType(Tree^.Nodes[Node].FirstChild);
  if Elem < 0 then
    Exit;
  D := NewDesc(dkPointer, Node);
  if D < 0 then
    Exit;
  Descs[D].Size := 8;
  Descs[D].Align := 8;
  Descs[D].Target := Elem;
  IsDynArrayDesc[D] := True;
  DynArrayDesc := D;
end;

function EnumerationDesc(Node: TAstNodeId): LongInt;
var
  Child, Count, D: LongInt;
  Scalar: TTypeId;
begin
  Count := 0;
  Child := Tree^.Nodes[Node].FirstChild;
  while (Child >= 0) and (Failure = ceNone) do
  begin
    if Tree^.Nodes[Child].Kind <> akIdentifier then
    begin
      Fail(ceUnsupported, Child);
      Exit(-1);
    end;
    Inc(Count);
    Child := Tree^.Nodes[Child].NextSibling;
  end;
  if (Count = 0) or (Count > 32768) then
  begin
    Fail(ceTooLarge, Node);
    Exit(-1);
  end;
  { Без компактного режиму FPC зберігає перелік у чотирьох байтах. }
  if Tree^.Nodes[Node].Value = 0 then
    Scalar := ttLongWord
  else if Count <= 256 then
    Scalar := ttByte
  else if Count <= 65536 then
    Scalar := ttWord
  else
    Scalar := ttLongWord;
  D := NewDesc(dkEnum, Node);
  if D < 0 then
    Exit(-1);
  Descs[D].Scalar := Scalar;
  Descs[D].Size := TypeSize(Scalar);
  Descs[D].Align := Descs[D].Size;
  Descs[D].Lo := 0;
  Descs[D].Hi := Count - 1;
  EnumerationDesc := D;
end;

{ type T = function(a: A; var b: B): R; / procedure(...): вказівник із сигнатурою. }
function ProceduralDesc(Node: TAstNodeId): LongInt;
var
  Child, TypeNode, Part: TAstNodeId;
  D, Operation, Count: LongInt;
  Sig: LongInt;
begin
  ProceduralDesc := -1;
  if SigCount >= MaxSigs then
  begin
    Fail(ceTooLarge, Node);
    Exit;
  end;
  Sig := SigCount;
  Inc(SigCount);
  FillChar(SigRoutines[Sig], SizeOf(TRoutine), 0);
  SigRoutines[Sig].Position := -1;
  Child := Tree^.Nodes[Node].FirstChild;
  while (Child >= 0) and (Tree^.Nodes[Child].Kind = akParameter) do
  begin
    if Tree^.Nodes[Child].Value = KISTOCHKA_PARAM_UNTYPED then
    begin
      Fail(ceUnsupported, Child);
      Exit;
    end;
    Operation := Tree^.Nodes[Child].OperatorCode;
    if Operation = Ord(tkOut) then
    begin
      if SourceUsesFpcMode then
      begin
        Fail(ceUnsupported, Child);
        Exit;
      end;
      Operation := Ord(tkVar);
    end;
    TypeNode := Tree^.Nodes[Child].LastChild;
    D := ResolveType(TypeNode);
    { const-запис і const-масив у підписі - це теж посилання: FPC передає
      їх адресою, як і var. Відмова тут розходилася з власною рутиною, де
      те саме вже прийнято (ByReference ставиться нижче за тим самим
      правилом), тож const-запис у процедурному типі відкривав діру. }
    if (D < 0) or
       ((Operation <> Ord(tkIdentifier)) and (Operation <> Ord(tkConst)) and
        (Operation <> Ord(tkVar))) or
       ((Descs[D].Kind in [dkArray, dkRecord]) and
        (Operation <> Ord(tkVar)) and (Operation <> Ord(tkConst))) then
    begin
      Fail(ceUnsupported, Child);
      Exit;
    end;
    Part := Tree^.Nodes[Child].FirstChild;
    while (Part >= 0) and (Part <> TypeNode) do
    begin
      Count := SigRoutines[Sig].ParameterCount;
      if Count >= KISTOCHKA_MAX_PARAMETERS then
      begin
        Fail(ceTooLarge, Part);
        Exit;
      end;
      SigRoutines[Sig].ByReference[Count] :=
        (Operation = Ord(tkVar)) or
        ((Operation = Ord(tkConst)) and (Descs[D].Kind in [dkArray, dkRecord]));
      { Без цього власний const-запис не можна було передати далі через
        процедурну змінну: його вважали записуваним посиланням. }
      { Не `:= Operation = Ord(tkConst)`: FPC 3.2.2 з -O2 хибно кодує
        присвоєння результату порівняння `=` в елемент булевого масиву
        глобального масиву записів і пише 0. Через це Кісточка, зібрана
        FPC 3.2.2, вважала const-параметр процедурного типу записуваним і
        відмовляла ceTypeMismatch на wsm_virtio_pci.pas:60 (передача
        `const Bdf` далі) - codegen 38/52 замість 43/52. Гілки пишуть
        сталу, а не результат порівняння. }
      if Operation = Ord(tkConst) then
        SigRoutines[Sig].ParamReadOnly[Count] := True
      else
        SigRoutines[Sig].ParamReadOnly[Count] := False;
      SigRoutines[Sig].ParameterDesc[Count] := D;
      Inc(SigRoutines[Sig].ParameterCount);
      Part := Tree^.Nodes[Part].NextSibling;
    end;
    Child := Tree^.Nodes[Child].NextSibling;
  end;
  { Відкриті масиви в процедурному типі поки не підтримуємо, тож
    прихованих довжин немає: оголошених і фактичних параметрів порівну. }
  SigRoutines[Sig].NamedCount := SigRoutines[Sig].ParameterCount;
  { Та сама межа, що для рутин із cdecl: System V кладе до шести
    цілих аргументів у регістри, і Кісточка для скалярів передає їх
    так само. Запис і масив тут завжди йдуть посиланням (var або const),
    тобто займають один цілий регістр, а результат-запис відхилено
    нижче, тож лишається порахувати параметри. }
  if (Tree^.Nodes[Node].Value and KISTOCHKA_ROUTINE_CDECL) <> 0 then
  begin
    if SigRoutines[Sig].ParameterCount > KISTOCHKA_CDECL_MAX_REGISTERS then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    SigRoutines[Sig].IsAsm := True;
  end;
  { ms_abi_default: Microsoft x64 - чотири аргументи в регістрах і ще один
    на стеку за тіньовим блоком. Стіна - wsm.efivars.pas:29 TGetVariable. }
  if (Tree^.Nodes[Node].Value and KISTOCHKA_ROUTINE_MS_ABI) <> 0 then
  begin
    if SigRoutines[Sig].ParameterCount > 5 then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    SigRoutines[Sig].IsMsAbi := True;
    SigRoutines[Sig].IsAsm := True;
  end;
  if Child >= 0 then
  begin
    D := ResolveType(Child);
    if (D < 0) or (Descs[D].Kind in [dkArray, dkRecord]) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    SigRoutines[Sig].IsFunction := True;
    SigRoutines[Sig].ResultType := StoreType(D);
    SigRoutines[Sig].ResultDesc := D;
  end;
  D := NewDesc(dkPointer, Node);
  if D < 0 then
    Exit;
  Descs[D].Size := 8;
  Descs[D].Align := 8;
  Descs[D].Sig := Sig;
  ProceduralDesc := D;
end;

function ResolveType(Node: TAstNodeId): LongInt;
var
  Target: LongInt;
begin
  ResolveType := -1;
  if (Node < 0) or (Failure <> ceNone) then
    Exit;
  case Tree^.Nodes[Node].Kind of
    akNamedType:
      ResolveType := NamedTypeDesc(Node);
    akArrayType:
      if Tree^.Nodes[Node].Value = KISTOCHKA_ARRAY_OPEN then
        ResolveType := DynArrayDesc(Node)   { динамічний масив array of T }
      else
        ResolveType := ArrayDesc(Node);
    akRecordType:
      ResolveType := RecordDesc(Node);
    akEnumerationType:
      ResolveType := EnumerationDesc(Node);
    akSetType:
      begin
        { Цей backend має лише одну 32-бітову маску. Тому приймаємо
          перелічені типи до 32 значень, а скалярні базові типи (Byte,
          Char тощо) відхиляємо: їхній діапазон не вміщується в маску. }
        Target := ResolveType(Tree^.Nodes[Node].FirstChild);
        if Target < 0 then
          ResolveType := -1
        else if (Descs[Target].Kind = dkEnum) and (Descs[Target].Hi < 32) then
          ResolveType := SetDesc(Target, Node)
        else
          Fail(ceUnsupported, Node);
      end;
    akProceduralType:
      ResolveType := ProceduralDesc(Node);
    akPointerType:
      begin
        { `PRec = ^TRec` до оголошення TRec: ціль ще невідома, але
          вказівник має сталий розмір, тож місце під тип виділяємо
          зараз, а вміст допишеться при оголошенні. }
        if (Tree^.Nodes[Node].FirstChild >= 0) and
           (Tree^.Nodes[Tree^.Nodes[Node].FirstChild].Kind = akNamedType) and
           not IsKnownTypeName(Tree^.Nodes[Tree^.Nodes[Node].FirstChild].StartOffset,
             NodeLength(Tree^.Nodes[Node].FirstChild)) then
          ResolveType := PointerTo(ForwardTypeDesc(Tree^.Nodes[Node].FirstChild), Node)
        else
        begin
          Target := ResolveType(Tree^.Nodes[Node].FirstChild);
          if Target >= 0 then
            ResolveType := PointerTo(Target, Node);
        end;
      end;
  else
    Fail(ceUnsupported, Node);
  end;
end;

procedure CheckClass(Node: TAstNodeId; const E: TExpr; Wanted: TClass);
begin
  if E.Cls <> Wanted then
    Fail(ceTypeMismatch, Node);
end;

{ ---------- адреси: індекси, поля, вказівники ---------- }

function NextOf(Node: TAstNodeId): TAstNodeId;
begin
  NextOf := Tree^.Nodes[Node].NextSibling;
end;

function IsDesignatorNode(Node: TAstNodeId): Boolean;
var
  Symbol: TSymbol;
begin
  IsDesignatorNode := False;
  case Tree^.Nodes[Node].Kind of
    akIdentifier:
      IsDesignatorNode := FindSymbol(Node, Symbol) and not Symbol.IsConst;
    akFieldExpression, akIndexExpression, akDereferenceExpression:
      IsDesignatorNode := True;
  end;
end;

{ Адреса в rax зсувається на поле запису. }
procedure StepField(var D: LongInt; FieldNode: TAstNodeId;
  var Writable: Boolean);
var
  I, Offset, Length: LongInt;
begin
  if (D < 0) or (Descs[D].Kind <> dkRecord) then
  begin
    Fail(ceTypeMismatch, FieldNode);
    D := -1;
    Exit;
  end;
  NameSpan(FieldNode, Offset, Length);
  for I := Descs[D].FirstField to Descs[D].FirstField + Descs[D].FieldCount - 1 do
    if SameName(Fields[I].NameOffset, Fields[I].NameLength, Offset, Length) then
    begin
      if Fields[I].Offset > 0 then
      begin
        Emit2($48, $05);                 { add rax, imm32 }
        EmitNumber(Fields[I].Offset, 4);
      end;
      D := Fields[I].Desc;
      Exit;
    end;
  Fail(ceUnknownName, FieldNode);
  D := -1;
end;

{ Адреса в rax зсувається на елемент масиву; межі не перевіряються, як у FPC
  без ⟨$R+⟩. }
procedure StepIndex(var D: LongInt; IndexNode: TAstNodeId);
var
  E: TExpr;
  PointerIndex: Boolean;
  Elem: LongInt;
  Lo: Int64;
begin
  PointerIndex := IsPointerDesc(D) and (Descs[D].Target >= 0);
  if (D < 0) or ((Descs[D].Kind <> dkArray) and not PointerIndex and
    not IsAnsiDesc(D)) then
  begin
    Fail(ceTypeMismatch, IndexNode);
    D := -1;
    Exit;
  end;
  if IsAnsiDesc(D) then
  begin
    { S[i] в AnsiString: дані за вказівником, індексація з одиниці, як у FPC. }
    Emit3($48, $8B, $00);                { mov rax, [rax] - вказівник на дані }
    Elem := Ord(ttChar);
    Lo := 1;
  end
  else if PointerIndex then
  begin
    { P[i]: значення вказівника - початок "масиву" з нижньою межею 0. }
    Emit3($48, $8B, $00);                { mov rax, [rax] }
    Elem := Descs[D].Target;
    Lo := 0;
  end
  else
  begin
    Elem := Descs[D].Elem;
    Lo := Descs[D].Lo;
  end;
  Emit($50);                             { push rax: початок масиву }
  E := Expression(IndexNode);
  if Failure <> ceNone then
    Exit;
  { Індекс може бути й беззнаковим: ядро індексує масиви через
    PtrUInt (wsm.kheap: BlockMap[ByteIndex]). FPC це дозволяє. }
  if (E.Cls <> ecS) and (E.Cls <> ecU) then
  begin
    Fail(ceTypeMismatch, IndexNode);
    Exit;
  end;
  LoadImmediate(2, Lo);                  { mov rdx, нижня межа }
  Emit3($48, $29, $D0);                  { sub rax, rdx }
  LoadImmediate(2, Descs[Elem].Size);
  Emit4($48, $0F, $AF, $C2);             { imul rax, rdx }
  Emit($59);                             { pop rcx }
  Emit3($48, $01, $C8);                  { add rax, rcx }
  D := Elem;
end;

procedure StepDeref(var D: LongInt; Node: TAstNodeId);
begin
  if IsPointerDesc(D) and (Descs[D].Target < 0) then
  begin
    Fail(ceTypeMismatch, Node);          { Pointer без типу не розіменовується }
    D := -1;
    Exit;
  end;
  if not IsPointerDesc(D) then
  begin
    Fail(ceTypeMismatch, Node);
    D := -1;
    Exit;
  end;
  Emit3($48, $8B, $00);                  { mov rax, [rax] }
  D := Descs[D].Target;
end;

procedure EmitUniqueAnsiSlot(Node: TAstNodeId); forward;

{ Лишає в rax адресу місця; D - його тип, Writable - чи можна писати. }
{ Потрібні Designator-у для індексу від приведення `PChar(X)[I]`;
  самі означення - нижче, біля CastExpression. }
function CastPointerDesc(Callee: TAstNodeId): LongInt; forward;
function PointerCast(Node, Callee: TAstNodeId; D: LongInt): TExpr; forward;

procedure Designator(Node: TAstNodeId; var D: LongInt; var Writable: Boolean);
var
  Symbol: TSymbol;
  Base, Child, Callee: TAstNodeId;
  E: TExpr;
  PushedBase: Boolean;
begin
  D := -1;
  Writable := False;
  if Failure <> ceNone then
    Exit;
  case Tree^.Nodes[Node].Kind of
    akIdentifier:
      if not FindSymbol(Node, Symbol) then
        Fail(ceUnknownName, Node)
      else if Symbol.IsConst then
        Fail(ceTypeMismatch, Node)
      else
      begin
        EmitAddress(Symbol.Place, Symbol.Displacement, Symbol.Level);
        D := Symbol.Desc;
        Writable := not (Symbol.ReadOnly or
          IsLoopVariable(Symbol.Place, Symbol.Displacement));
      end;

    akFieldExpression:
      if QualifiedGlobal(Node, Symbol) then
      begin
        EmitAddress(Symbol.Place, Symbol.Displacement, Symbol.Level);
        D := Symbol.Desc;
        Writable := not (Symbol.ReadOnly or
          IsLoopVariable(Symbol.Place, Symbol.Displacement));
      end
      else
      begin
        Designator(Tree^.Nodes[Node].FirstChild, D, Writable);
        if Failure = ceNone then
          StepField(D, Tree^.Nodes[Node].LastChild, Writable);
      end;

    akIndexExpression:
      begin
        Base := Tree^.Nodes[Node].FirstChild;
        PushedBase := False;
        if (Base >= 0) and (Tree^.Nodes[Base].Kind = akCallExpression) then
        begin
          { Індекс від приведення-вказівника: `PChar(S)[I]`, `PByte(P)[I]`,
            `Pointer(X)[I]`. Приведення дає значення вказівника в rax, а
            StepIndex читає вказівник із слоту (як для змінної P[i]), тож
            кладемо значення на стек і передаємо його адресу. }
          Callee := Tree^.Nodes[Base].FirstChild;
          D := -1;
          if Callee >= 0 then
            D := CastPointerDesc(Callee);
          if D < 0 then
          begin
            Fail(ceUnsupported, Node);
            Exit;
          end;
          E := PointerCast(Base, Callee, D);
          if Failure <> ceNone then
            Exit;
          Emit($50);                     { push rax: значення вказівника }
          Emit3($48, $89, $E0);          { mov rax, rsp: адреса слота }
          PushedBase := True;
          Writable := True;
        end
        else
          Designator(Base, D, Writable);
        Child := NextOf(Base);
        while (Child >= 0) and (Failure = ceNone) do
        begin
          if IsAnsiDesc(D) then
          begin
            { Запис у елемент AnsiString: спершу copy-on-write, якщо блок
              спільний (стала пулу). rax - адреса слота рядка. }
            if DesignatorWrite then
            begin
              EmitUniqueAnsiSlot(Node);
              Writable := True;
            end
            else
              Writable := False;
          end
          else if IsPointerDesc(D) then
            Writable := True;            { P[i] пише у вказану пам'ять }
          StepIndex(D, Child);
          Child := NextOf(Child);
        end;
        if PushedBase then
          Emit($59);                     { pop rcx: прибрати вказівник }
      end;

    akDereferenceExpression:
      begin
        Base := Tree^.Nodes[Node].FirstChild;
        if IsDesignatorNode(Base) then
        begin
          Designator(Base, D, Writable);
          if Failure = ceNone then
            StepDeref(D, Node);
        end
        else
        begin
          E := Expression(Base);
          if (Failure = ceNone) and ((E.Cls <> ecP) or (E.Desc < 0)) then
            Fail(ceTypeMismatch, Node)
          else if Failure = ceNone then
            D := Descs[E.Desc].Target;
        end;
        Writable := True;
      end;
  else
    Fail(ceUnsupported, Node);
  end;
end;

{ Прочитати значення за адресою в rax. }
function LoadValue(D: LongInt; Node: TAstNodeId): TExpr;
begin
  LoadValue := ConstExprOf(ecS, 0);
  LoadValue.IsConst := False;
  if Failure <> ceNone then
    Exit;
  if (D < 0) or not ((Descs[D].Kind in [dkScalar, dkEnum, dkSet]) or
    IsPointerDesc(D) or IsAnsiDesc(D)) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  EmitLoadAtRax(StoreType(D));
  LoadValue := ExprOfDesc(D);
end;

{ Умова: вираз Boolean. }
procedure Condition(Node: TAstNodeId);
var
  E: TExpr;
begin
  E := Expression(Node);
  CheckClass(Node, E, ecB);
end;

{ Значення виразу для змінної типу D; воно лишається в rax. }
{ Додати байти в пул (з кінцевим нулем); повертає зсув або -1. }
function PoolBegin: LongInt;
begin
  PoolBegin := PoolLength;
end;

procedure PoolByte(Value: Byte; Node: TAstNodeId);
begin
  if PoolLength >= MaxPoolBytes then
    Fail(ceTooLarge, Node)
  else
  begin
    PoolData[PoolLength] := Value;
    Inc(PoolLength);
  end;
end;

{ Розібрати літерал 'ab'#10'cd', #$1B тощо у пул. }
function PoolAddLiteral(Node: TAstNodeId): LongInt;
var
  I, Stop: LongInt;
  Number: LongInt;
  C: Char;
begin
  PoolAddLiteral := PoolBegin;
  I := Tree^.Nodes[Node].StartOffset;
  Stop := Tree^.Nodes[Node].EndOffset;
  while (I < Stop) and (Failure = ceNone) do
  begin
    C := Text[I];
    if C = '''' then
    begin
      Inc(I);
      while I < Stop do
      begin
        if Text[I] = '''' then
        begin
          if (I + 1 < Stop) and (Text[I + 1] = '''') then
          begin
            PoolByte(39, Node);
            Inc(I, 2);
          end
          else
          begin
            Inc(I);
            Break;
          end;
        end
        else
        begin
          PoolByte(Ord(Text[I]), Node);
          Inc(I);
        end;
      end;
    end
    else if C = '#' then
    begin
      Inc(I);
      Number := 0;
      if (I < Stop) and (Text[I] = '$') then
      begin
        Inc(I);
        while (I < Stop) and (Text[I] in ['0'..'9', 'a'..'f', 'A'..'F']) do
        begin
          if Text[I] <= '9' then
            Number := Number * 16 + Ord(Text[I]) - 48
          else
            Number := Number * 16 + (Ord(Text[I]) or 32) - 87;
          Inc(I);
        end;
      end
      else
        while (I < Stop) and (Text[I] in ['0'..'9']) do
        begin
          Number := Number * 10 + Ord(Text[I]) - 48;
          Inc(I);
        end;
      if Number > 255 then
        Fail(ceNumberRange, Node)
      else
        PoolByte(Number, Node);
    end
    else
      Inc(I);                            { пробіл між частинами }
  end;
  PoolByte(0, Node);
end;

{ Розкладка ShortString для літерала, який уже лежить у пулі від Start і
  має довжину Len: Capacity + 1 байтів, [0] довжина, далі байти.
  Винесено з PoolAddShortString, бо сталій-рядку треба спершу знати
  довжину (один знак - це вже Char, а не рядок), а розбирати літерал
  удруге в пул нема за чим. }
function PoolShortStringAt(Start, Len, Capacity: LongInt;
  Node: TAstNodeId): LongInt;
var
  Off, I: LongInt;
begin
  PoolShortStringAt := -1;
  if (Capacity < 1) or (Capacity > 255) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  if Len > Capacity then
    Len := Capacity;
  Off := PoolBegin;
  PoolByte(Len, Node);                   { [0] довжина }
  for I := 0 to Len - 1 do
    PoolByte(PoolData[Start + I], Node); { [1..Len] байти літерала }
  for I := Len to Capacity - 1 do
    PoolByte(0, Node);                   { решта блока ShortString }
  PoolShortStringAt := Off;
end;

{ Стала ShortString для рядкового літерала: рівно та сама розкладка, що в
  змінної призначеного типу: Capacity + 1 байтів, [0] довжина, далі байти.
  Літерал спершу лягає в пул як звичайний рядок (байти плюс нуль), далі
  копіюється в сталу: так розбір літерала ('ab'#10'cd', подвоєні лапки)
  лишається в одному місці - у PoolAddLiteral. Повертає зсув сталої в пулі
  або -1, якщо пул переповнився чи місткість поза межами ShortString. }
function PoolAddShortString(Node: TAstNodeId; Capacity: LongInt): LongInt;
var
  Start, Len: LongInt;
begin
  PoolAddShortString := -1;
  Start := PoolAddLiteral(Node);
  if Failure <> ceNone then
    Exit;
  Len := PoolLength - Start - 1;
  PoolAddShortString := PoolShortStringAt(Start, Len, Capacity, Node);
end;

{ Стала AnsiString: розкладка FPC для x86-64 - заголовок 24 байти перед
  даними: [-24..-23] кодова сторінка, [-22..-21] розмір елемента,
  [-16..-9] лічильник посилань (Int64), [-8..-1] довжина (Int64), далі байти
  й нуль. Літерал у FPC лежить саме так, тож Кісточка кладе в пул ту саму
  сталу, а не власну подобу.

  Підмножина: лічильник посилань -1 (як у сталої FPC), пам'ять не
  звільняється. Тому дозволено присвоєння літерала, читання, Length, WriteLn
  і порівняння; конкатенація й Copy беруть блок із тимчасової арени, SetLength -
  із bump-купи в .bss, а запис байта лишається відмовою - він змінив би саму
  сталу в пулі, спільну для всіх, хто на неї вказує. }
function PoolAddAnsiString(Node: TAstNodeId): LongInt;
var
  Header, Start, Len, I: LongInt;
begin
  PoolAddAnsiString := -1;
  Header := PoolBegin;
  for I := 1 to 24 do
    PoolByte(0, Node);                   { заголовок: довжину допишемо }
  Start := PoolAddLiteral(Node);         { байти літерала плюс нуль }
  if Failure <> ceNone then
    Exit;
  Len := PoolLength - Start - 1;
  { Розмір елемента - один байт. Кодову сторінку лишаємо 0: підмножина
    рядки не перекодовує, а FPC кладе туди значення, залежне від -Fc і
    директиви CODAGE джерела, тож обіцяти «те саме» не можна. }
  PoolData[Header + 2] := 1;
  for I := 0 to 7 do
    PoolData[Header + 8 + I] := $FF;     { лічильник посилань = -1 }
  { Довжина - 64-бітне поле, але Len у нас 32-бітний, тож старші чотири
    байти нулі: зсув на 32 і більше для LongInt не визначений і повторив би
    молодші байти. }
  for I := 0 to 3 do
    PoolData[Header + 16 + I] := Byte((Len shr (8 * I)) and $FF);
  for I := 4 to 7 do
    PoolData[Header + 16 + I] := 0;
  { Назовні - зсув даних, а не заголовка: саме цю адресу тримає змінна
    AnsiString, як у FPC. }
  PoolAddAnsiString := Header + 24;
end;

{ Стала порожнього AnsiString: той самий заголовок із довжиною 0. Нею
  підміняється nil, коли рядок порівнюють: у FPC порожній і nil - одне й те
  саме. }
function AnsiEmptyOffset(Node: TAstNodeId): LongInt;
var
  I, Start: LongInt;
begin
  AnsiEmptyOffset := -1;
  if EmptyAnsiOffset < 0 then
  begin
    Start := PoolBegin;
    for I := 1 to 24 do
      PoolByte(0, Node);
    PoolByte(0, Node);                   { порожні дані й нуль }
    if Failure <> ceNone then
      Exit;
    { Заголовок дописуємо лише після того, як байти лігли в пул: інакше
      запис у PoolData[Start + 16] пішов би за межу масиву. }
    PoolData[Start + 2] := 1;
    for I := 0 to 7 do
      PoolData[Start + 8 + I] := $FF;
    EmptyAnsiOffset := Start;
  end;
  AnsiEmptyOffset := EmptyAnsiOffset + 24;
end;

{ rax := адреса рядка з пулу. }
procedure LoadPoolAddress(Offset: LongInt; Node: TAstNodeId);
begin
  if PoolFixCount >= MaxPoolFixups then
  begin
    Fail(ceTooLarge, Node);
    Exit;
  end;
  Emit3($48, $8D, $05);                  { lea rax, [rip + disp32] }
  PoolFixPosition[PoolFixCount] := Size;
  PoolFixOffset[PoolFixCount] := Offset;
  Inc(PoolFixCount);
  EmitNumber(0, 4);
end;

{ Кінець коду: дописати пул і виправити звернення. }
procedure FlushPool;
var
  I, Start: LongInt;
begin
  Start := Size;
  for I := 0 to PoolLength - 1 do
    Emit(PoolData[I]);
  for I := 0 to PoolFixCount - 1 do
    Patch(PoolFixPosition[I], Start + PoolFixOffset[I] - (PoolFixPosition[I] + 4));
end;

procedure Invoke(Routine: LongInt; Argument, Node: TAstNodeId); forward;

{ Місце в арені під результат виклику. Повертає зсув або -1, якщо місця
  вже немає: тоді це відмова, а не тихо хибний образ. }
function AllocTemp(Bytes: LongInt): LongInt;
begin
  AllocTemp := -1;
  if Bytes < 1 then
    Bytes := 1;
  Bytes := (Bytes + 7) and not 7;
  if TempUsed + Bytes > KISTOCHKA_MAX_TEMP_ARENA then
    Exit;
  AllocTemp := TempUsed;
  Inc(TempUsed, Bytes);
end;

{ rax := адреса тимчасового буфера з арени. У рамці зсув залежить від
  розміру арени, який стане відомим аж після тіла, тож поле дописується
  в кінці підпрограми. }
procedure EmitTempAddress(Offset: LongInt);
begin
  if TempArenaInFrame then
  begin
    if TempFixCount >= KISTOCHKA_MAX_TEMPS then
    begin
      Fail(ceTooLarge, -1);
      Exit;
    end;
    Emit3($48, $8D, $85);                { lea rax, [rbp+d32] }
    TempFixPosition[TempFixCount] := Size;
    TempFixOffset[TempFixCount] := Offset;
    Inc(TempFixCount);
    EmitNumber(0, 4);
  end
  else
  begin
    Emit3($49, $8D, $87);                { lea rax, [r15+d32] }
    EmitNumber(LongWord(TempArenaDisp + Offset), 4);
  end;
end;

{ Виклик у позиції значення, коли результат повертається прихованим
  вказівником. Раніше сюди йшов голий Invoke: адреси призначення ніхто не
  клав, тож підпрограма писала результат за адресою, якої їй не дали, - і
  образ падав уже після "syntax accepted". Тепер місце під результат беремо
  в арені й кладемо його адресу прихованим аргументом; після повернення rax
  указує на цей буфер.

  Буфер живе в рамці (або в .bss головної програми), а не на стеку: стек між
  уже покладеними аргументами й наступними зсунув би викликану підпрограму з
  її [rbp+16+8i], і аргументи поїхали б. }
procedure MaterializeResult(Routine: LongInt; Argument, Node: TAstNodeId);
var
  Offset: LongInt;
begin
  Offset := AllocTemp(Descs[Routines[Routine].ResultDesc].Size);
  if Offset < 0 then
  begin
    Fail(ceTooLarge, Node);
    Exit;
  end;
  EmitTempAddress(Offset);
  Emit($50);                             { push адреси результату }
  ResultDestPending := True;
  Invoke(Routine, Argument, Node);
  if Failure = ceNone then
    EmitTempAddress(Offset);
end;

{ Операнди AnsiString описані нижче, біля конкатенації; тут потрібні вже
  для присвоєння символа в string. }
function IsCharOperandNode(Node: TAstNodeId): Boolean; forward;
function IsStringOrCharValue(Node: TAstNodeId): Boolean; forward;
function IsShortStringValue(Node: TAstNodeId): Boolean; forward;
procedure EmitAnsiFromChar(Node: TAstNodeId); forward;
procedure EmitAnsiFromShortString(Node: TAstNodeId); forward;
procedure EmitAnsiFromPChar(Node, Arg: TAstNodeId); forward;
procedure EmitStringOperandAddress(Node: TAstNodeId); forward;
function AnsiOperandDesc(Node: TAstNodeId): LongInt; forward;
function AsmAddressNoCdecl(Node: TAstNodeId): Boolean; forward;
function IsAnsiOperand(Node: TAstNodeId): Boolean; forward;
function EmitAnsiOperand(Node: TAstNodeId): Boolean; forward;
function IsAnsiStringValue(Node: TAstNodeId): Boolean; forward;
procedure EmitAnsiToShortStringDest(Capacity: LongInt); forward;
procedure EmitCopyShortStringValue(Node: TAstNodeId); forward;
function CopySourceIsShortString(Node: TAstNodeId): Boolean; forward;
function IsCopyCall(Node: TAstNodeId): Boolean; forward;

procedure ExpressionForDesc(Node: TAstNodeId; D: LongInt);
var
  E, Folded: TExpr;
  Offset, D2: LongInt;
  Inner: TAstNodeId;
begin
  { Символьна стала там, де чекають PAnsiChar: #10 - рядок з одного знака. }
  if IsPointerDesc(D) and (Descs[D].Target = Ord(ttChar)) and
     TryConst(Node, Folded) and (Folded.Cls = ecC) then
  begin
    Offset := PoolBegin;
    PoolByte(Byte(Folded.Value), Node);
    PoolByte(0, Node);
    if Failure = ceNone then
      LoadPoolAddress(Offset, Node);
    Exit;
  end;
  { Рядковий літерал у AnsiString: FPC кладе його сталою з заголовком, тож
    кладемо ту саму сталу. Без цієї гілки `S := 'abc'` пройшло б як
    присвоєння вказівника (AnsiString - вісім байтів), і Length читала б
    довжину з байтів літерала. }
  if IsAnsiDesc(D) then
  begin
    Inner := Node;
    while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
      Inner := Tree^.Nodes[Inner].LastChild;
    if (Inner >= 0) and ((Tree^.Nodes[Inner].Kind = akStringLiteral) or
      (Tree^.Nodes[Inner].Kind = akCharacterLiteral)) then
    begin
      Offset := PoolAddAnsiString(Inner);
      if Failure = ceNone then
        LoadPoolAddress(Offset, Inner);
      Exit;
    end;
    { Символ-значення в AnsiString: FPC робить рядок із одного знака.
      Без цієї гілки `Result := Chr(Ord('0') + V)` у kernel/wsm_block_info.pas
      відмовляв ceTypeMismatch на присвоєнні Char у string. }
    if IsCharOperandNode(Node) then
    begin
      EmitAnsiFromChar(Node);
      Exit;
    end;
    { ShortString у AnsiString: FPC перетворює неявно - довжина стає
      довжиною, байти копіюються. Без цієї гілки `S := Info.Brand` (поле
      string[48] у kernel/wsm_hwinfo.pas) відмовляв ceTypeMismatch. }
    D2 := AnsiOperandDesc(Node);
    if (D2 >= 0) and Descs[D2].ShortStr then
    begin
      EmitAnsiFromShortString(Node);
      Exit;
    end;
    { ShortString-значення без місця в пам'яті: результат функції, що
      повертає ShortString (AnsiOperandDesc для нього -1, бо ResultByRef), і
      конкатенація ShortString-значень (AnsiOperandDesc бере H+-гілку лише з
      AnsiString-операндом). FPC перетворює таке значення в AnsiString
      неявно. Без цієї гілки `Text := WsmHwDecName(..) + '.' + ...` у
      kernel/src/wsm.kernel_heci.pas:126 відмовляв ceTypeMismatch. }
    if (D2 < 0) and IsShortStringValue(Node) then
    begin
      EmitAnsiFromShortString(Node);
      Exit;
    end;
  end;
  E := Expression(Node);
  if Failure <> ceNone then
    Exit;
  { Адреса асемблерної routine без cdecl - це проста адреса входу: її можна
    покласти в Pointer (шлюз IDT, `InstallGate(0, @WsmException0, Selector)` у
    kernel/src/wsm.kernel_irq.pas), але не в процедурний тип: виклик через
    нього поклав би аргументи в стек, а тіло читає регістри. Тому відмова
    стоїть на цілі з сигнатурою (Descs[D].Sig), а не на самому `@`. }
  if AsmAddressNoCdecl(Node) and (D >= 0) and (Descs[D].Kind = dkPointer) and
     (Descs[D].Sig >= 0) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  if not AssignableDesc(D, E) then
  begin
    if E.IsConst and (E.Cls = ecS) and IsInteger(ScalarOf(D)) then
      Fail(ceNumberRange, Node)
    else
      Fail(ceTypeMismatch, Node);
  end;
end;

procedure ExpressionFor(Node: TAstNodeId; T: TTypeId);
begin
  ExpressionForDesc(Node, Ord(T));
end;

{ AnsiString як аргумент `const ShortString` (AllowReadOnly): FPC перетворює
  його неявно й обрізає до межі формального типу - 255 для ShortString, 10
  для string[10]. Кладемо рядок у тимчасовий буфер рамки - байт [0] довжина,
  далі байти - та сама розкладка, що в літерала й у змінної, тож викликана
  підпрограма читає звичайний ShortString; rax - адреса цього буфера. }
procedure AnsiArgumentAsShortString(Node: TAstNodeId; D: LongInt);
var
  Offset: LongInt;
begin
  if not EmitAnsiOperand(Node) then
  begin
    if Failure = ceNone then
      Fail(ceTypeMismatch, Node);
    Exit;
  end;
  Offset := AllocTemp(256);
  if Offset < 0 then
  begin
    Fail(ceTooLarge, Node);
    Exit;
  end;
  Emit($50);                             { push rax: дані AnsiString }
  EmitTempAddress(Offset);               { rax: буфер ShortString }
  Emit3($48, $89, $C1);                  { mov rcx, rax: призначення }
  Emit($58);                             { pop rax: джерело }
  EmitAnsiToShortStringDest(Descs[D].Hi);
  if Failure = ceNone then
    EmitTempAddress(Offset);             { rax: адреса блока-аргумента }
end;

function CalledRoutine(Name: TAstNodeId): LongInt; forward;

{ Чи це `@Підпрограма`, де підпрограма - асемблерна й без cdecl: таку адресу
  можна лише зберігати як Pointer, не як процедурне значення. }
function AsmAddressNoCdecl(Node: TAstNodeId): Boolean;
var
  Inner, Operand: TAstNodeId;
  D: LongInt;
begin
  AsmAddressNoCdecl := False;
  Inner := Node;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  if (Inner < 0) or (Tree^.Nodes[Inner].Kind <> akUnaryExpression) or
     (Tree^.Nodes[Inner].OperatorCode <> Ord(tkAt)) then
    Exit;
  Operand := Tree^.Nodes[Inner].FirstChild;
  while (Operand >= 0) and (Tree^.Nodes[Operand].Kind = akExpression) do
    Operand := Tree^.Nodes[Operand].LastChild;
  if (Operand < 0) or (Tree^.Nodes[Operand].Kind <> akIdentifier) then
    Exit;
  D := CalledRoutine(Operand);
  if D < 0 then
    Exit;
  { ms_abi - теж справжня конвенція виклику, як cdecl: адресу такої
    підпрограми можна зберігати як процедурне значення. }
  AsmAddressNoCdecl := Routines[D].IsAsm and not Routines[D].IsCdecl and
    not Routines[D].IsMsAbi;
end;

{ Аргумент за посиланням: для var - місце (змінна, елемент, поле) того ж
  типу, без дужок; для const додатково приймається рядковий літерал, якщо
  параметр - ShortString. }
procedure ReferenceArgument(Node: TAstNodeId; D: LongInt;
  AllowReadOnly, AnyType: Boolean);
var
  ArgDesc, Callee, Routine: LongInt;
  Writable: Boolean;
  Offset: LongInt;
begin
  while Tree^.Nodes[Node].Kind = akExpression do
    Node := Tree^.Nodes[Node].LastChild;
  { Літерал як аргумент `const ShortString`: FPC передає сталу з повною
    довжиною літерала, навіть якщо формальний тип має меншу межу. Створюємо
    повну ShortString-розкладку; у `var` та `out` літерал не приймається.

    Односимвольний літерал лексер віддає як akCharacterLiteral ('x'), бо в
    позиції значення він зазвичай стає Char. Для параметра ShortString FPC
    бачить у ньому рядок довжини 1 - і `Length('x')` дорівнює 1, а не 120.
    Тому обидва види літерала йдуть тим самим шляхом: PoolAddLiteral читає
    текст літерала (лапки, #NN, подвоєні лапки) однаково для обох. }
  if AllowReadOnly and Descs[D].ShortStr and
     (Tree^.Nodes[Node].Kind in [akStringLiteral, akCharacterLiteral]) then
  begin
    Offset := PoolAddShortString(Node, 255);
    if Failure = ceNone then
      LoadPoolAddress(Offset, Node);
    Exit;
  end;
  { Результат-ShortString іншого виклику як `const ShortString`: блок уже
    лежить у тимчасовому буфері, тож передаємо його адресу. Це та сама
    форма, що `P(Echo(EmptyOr(True)))` у власному коді: рядок народжується
    викликом, а не змінною й не літералом. }
  if AllowReadOnly and Descs[D].ShortStr and
     (Tree^.Nodes[Node].Kind in [akCallExpression, akIdentifier]) then
  begin
    Callee := Node;
    if Tree^.Nodes[Node].Kind = akCallExpression then
    begin
      Callee := Tree^.Nodes[Node].FirstChild;
      if Callee < 0 then
      begin
        Fail(ceTypeMismatch, Node);
        Exit;
      end;
    end;
    Routine := CalledRoutine(Callee);
    if (Routine >= 0) and Routines[Routine].ResultByRef then
    begin
      if not Descs[Routines[Routine].ResultDesc].ShortStr then
      begin
        Fail(ceTypeMismatch, Node);
        Exit;
      end;
      Expression(Node);                  { rax - адреса тимчасового блока }
      Exit;
    end;
  end;
  { Результат-запис іншого виклику як `const TRecord`: беремо тимчасовий
    блок, у який виклик уже поклав запис, і передаємо його адресу. Це та
    сама форма, що для `const ShortString`, лише тип інший: у
    `kernel/src/wsm.crash_screen.pas` кольори народжуються викликом
    `ColorOf(...)` і одразу йдуть аргументом у `WsmGopSurfaceFillRect`.
    Доти Кісточка відмовляла `ceTypeMismatch`, і через це не
    кодогенерувалися чотири модулі ядра. }
  if AllowReadOnly and (D >= 0) and (Descs[D].Kind = dkRecord) and
     (Tree^.Nodes[Node].Kind in [akCallExpression, akIdentifier]) then
  begin
    Callee := Node;
    if Tree^.Nodes[Node].Kind = akCallExpression then
    begin
      Callee := Tree^.Nodes[Node].FirstChild;
      if Callee < 0 then
      begin
        Fail(ceTypeMismatch, Node);
        Exit;
      end;
    end;
    Routine := CalledRoutine(Callee);
    if (Routine >= 0) and Routines[Routine].ResultByRef then
    begin
      { Запис передається лише тим самим типом: інший запис - це інша
        розкладка, і мовчки копіювати його не можна. }
      if Routines[Routine].ResultDesc <> D then
      begin
        Fail(ceTypeMismatch, Node);
        Exit;
      end;
      Expression(Node);                  { rax - адреса тимчасового блока }
      Exit;
    end;
  end;
  { AnsiString як аргумент `const ShortString`: FPC перетворює його неявно й
    обрізає до межі формального типу - 255 для ShortString, 10 для
    string[10]. Блок беремо з тимчасової арени рамки (AnsiArgumentAsShortString).
    Перевірено на `Add(S)` з S: AnsiString і на 300 знаках: FPC дає 255. }
  if AllowReadOnly and Descs[D].ShortStr and IsAnsiStringValue(Node) then
  begin
    AnsiArgumentAsShortString(Node, D);
    Exit;
  end;
  { Конкатенація ShortString як аргумент `const ShortString`: FPC передає
    адресу блока-результату, а не місце. EmitStringOperandAddress кладе цю
    адресу в rax. Межа формального типу тут не ріже: у режимі H- (без
    директиви довгих рядків) FPC 3.2.2 передає такий тимчасовий ShortString
    цілком - перевірено
    `Narrow(NamePrefix + ' long tail')` для `const Name: string[10]` дає
    довжину 15, а не 10; ріже лише AnsiString-значення (гілка вище). Без
    цієї гілки `WsmDiskAdd(NamePrefix + ' порт ' + WsmHwDecName(Port), ...)`
    у kernel/src/wsm.kernel_ahci.pas:264 відмовляв ceTypeMismatch, бо
    конкатенація - не десигнатор. }
  if AllowReadOnly and Descs[D].ShortStr and IsShortStringValue(Node) then
  begin
    EmitStringOperandAddress(Node);
    Exit;
  end;
  if ((Tree^.Nodes[Node].Kind = akIdentifier) and
      (Text[Tree^.Nodes[Node].StartOffset] = '(')) or
     not IsDesignatorNode(Node) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  Designator(Node, ArgDesc, Writable);
  { const-параметр можна передати далі в const: читати дозволено.
    У var - ні, інакше сталу передали б туди, де її змінять. }
  { const-параметр-вказівник приймає будь-який вказівник, як FPC: адреса
    передається тим самим словом, а розіменування йде за типом параметра.
    `var` лишається точно типовим - там місце змінюють, і підміна типу
    означала б запис не тієї ширини. }
  { AnyType - нетипізований var-параметр асемблерної підпрограми: він
    приймає адресу будь-якої змінної, як FPC. Запис у ній робить уже
    асемблер, тож звіряти розкладку тут нема з чим. }
  { ShortString будь-якої межі в const-параметр ShortString: FPC приймає
    `string[40]` там, де формальний тип - `string` (ShortString[255]).
    Розкладка блока та сама - байт [0] довжина, далі байти, - тож читачеві
    різниця меж нічого не змінює. Стіна: kernel/src/wsm.kernel_nvme.pas:297,
    `SayModel(Disk.Model)` (Disk.Model: string[40]), - Кісточка відмовляла
    ceTypeMismatch. }
  if (Failure = ceNone) and
     ((ArgDesc <> D) or ((not Writable) and not AllowReadOnly)) and
     not (AllowReadOnly and IsPointerDesc(ArgDesc) and IsPointerDesc(D)) and
     not (AllowReadOnly and (ArgDesc >= 0) and (D >= 0) and
          Descs[ArgDesc].ShortStr and Descs[D].ShortStr) and
     not AnyType then
    Fail(ceTypeMismatch, Node);
end;

{ Звести rax до розрядності типу T (результат асемблера має сміття вгорі). }
procedure ExtendRaxTo(T: TTypeId);
begin
  case T of
    ttByte, ttChar, ttBoolean: Emit3($0F, $B6, $C0);   { movzx eax, al }
    ttWord: Emit3($0F, $B7, $C0);                      { movzx eax, ax }
    ttLongWord: Emit2($89, $C0);                       { mov eax, eax }
    ttShortInt: Emit4($48, $0F, $BE, $C0);             { movsx rax, al }
    ttSmallInt: Emit4($48, $0F, $BF, $C0);             { movsx rax, ax }
    ttLongInt: Emit3($48, $63, $C0);                   { movsxd rax, eax }
  end;
end;

{ Зняти зі стека аргумент Index у регістр System V. }
procedure EmitPopArgument(Index: LongInt);
begin
  case Index of
    0: Emit($5F);                        { pop rdi }
    1: Emit($5E);                        { pop rsi }
    2: Emit($5A);                        { pop rdx }
    3: Emit($59);                        { pop rcx }
    4: Emit2($41, $58);                  { pop r8 }
  else
    Emit2($41, $59);                     { pop r9 }
  end;
end;

{ Зберегти аргумент System V з регістра у слот параметра поточної рамки. }
procedure EmitStoreCdeclArgument(Index, Displacement: LongInt);
begin
  case Index of
    0: Emit3($48, $89, $BD);              { mov [rbp+d32], rdi }
    1: Emit3($48, $89, $B5);              { mov [rbp+d32], rsi }
    2: Emit3($48, $89, $95);              { mov [rbp+d32], rdx }
    3: Emit3($48, $89, $8D);              { mov [rbp+d32], rcx }
    4: Emit3($4C, $89, $85);              { mov [rbp+d32], r8 }
    5: Emit3($4C, $89, $8D);              { mov [rbp+d32], r9 }
  else
    Fail(ceUnsupported, -1);
  end;
  EmitNumber(LongWord(Displacement), 4);
end;

{ Зберегти аргумент Microsoft x64 з регістра у слот параметра рамки. }
procedure EmitStoreMsAbiArgument(Index, Displacement: LongInt);
begin
  case Index of
    0: Emit3($48, $89, $8D);              { mov [rbp+d32], rcx }
    1: Emit3($48, $89, $95);              { mov [rbp+d32], rdx }
    2: Emit3($4C, $89, $85);              { mov [rbp+d32], r8 }
    3: Emit3($4C, $89, $8D);              { mov [rbp+d32], r9 }
  else
    Exit;                                { п'ятий уже на стеку }
  end;
  EmitNumber(LongWord(Displacement), 4);
end;

{ Чи Target - сама підпрограма Start або її предок. }
function IsAncestor(Start, Target: LongInt): Boolean;
var
  R: LongInt;
begin
  R := Start;
  while R >= 0 do
  begin
    if R = Target then
      Exit(True);
    R := Routines[R].ParentRoutine;
  end;
  IsAncestor := False;
end;

{ r10 := рамка батька підпрограми Callee. Виклик із самої обвідної
  підпрограми - це rbp; із сусідньої вкладеної - її власна ланка, далі
  ланцюгом угору. }
procedure EmitStaticLink(Callee: LongInt);
var
  Target, Cur: LongInt;
begin
  Target := Routines[Callee].ParentRoutine;
  Cur := Current;
  if Cur = Target then
  begin
    Emit3($49, $89, $EA);                { mov r10, rbp }
    Exit;
  end;
  Emit3($4C, $8B, $95);                  { mov r10, [rbp+d32] }
  EmitNumber(LongWord(Routines[Cur].StaticLinkSlot), 4);
  Cur := Routines[Cur].ParentRoutine;
  while (Cur >= 0) and (Cur <> Target) do
  begin
    Emit3($4D, $8B, $92);                { mov r10, [r10+d32] }
    EmitNumber(LongWord(Routines[Cur].StaticLinkSlot), 4);
    Cur := Routines[Cur].ParentRoutine;
  end;
end;

{ Нетипізована стала-ShortString (`const Tag = '...'`) як аргумент
  `PAnsiChar`: FPC перетворює її неявно - вказівник на перший знак блока,
  тобто адреса блока + 1 (байт довжини пропускається). Змінну ShortString
  FPC там НЕ приймає (`Incompatible types: got "ShortString" expected
  "PChar"`), тож гілка лише для символу-сталої: у такої сталі
  (DeclareConstShortString) ReadOnly і місце plGlobal, а не IsConst. Стіна -
  kernel/src/wsm.kernel_virtio.pas:173 `StartsWith(Payload, Len, ScratchTag)`
  з `ScratchTag = 'WSM-K6 SCRATCH'` у режимі fpc без H+; у H+ така сама
  стала - AnsiString, і її веде інший шлях. }
function ShortStringConstAsPChar(Node: TAstNodeId; D: LongInt): Boolean;
var
  Inner: TAstNodeId;
  Symbol: TSymbol;
begin
  ShortStringConstAsPChar := False;
  if (D < 0) or not IsPointerDesc(D) or (Descs[D].Target <> Ord(ttChar)) then
    Exit;
  Inner := Node;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  if (Inner < 0) or (Tree^.Nodes[Inner].Kind <> akIdentifier) then
    Exit;
  if not FindSymbol(Inner, Symbol) then
    Exit;
  if (not Symbol.ReadOnly) or (Symbol.Place <> plGlobal) or
     (Symbol.Desc < 0) or not Descs[Symbol.Desc].ShortStr then
    Exit;
  EmitAddress(Symbol.Place, Symbol.Displacement, Symbol.Level);
  Emit3($48, $FF, $C0);                  { inc rax: за байт довжини }
  ShortStringConstAsPChar := True;
end;

{ Запис-параметр за значенням (`procedure P(E: TRec)`): FPC передає копію,
  тож зміни в підпрограмі викликач не бачить. Копіюємо запис у тимчасовий
  блок рамки й передаємо його адресу - у підпрограмі параметр тоді
  звичайне посилання (ByReference). Стіна: ui/src/vy_faily_view.pas:260
  `procedure OpenFolder(E: TFatEntry)`. }
procedure ValueRecordArgument(Node: TAstNodeId; D: LongInt);
var
  Offset: LongInt;
begin
  ReferenceArgument(Node, D, False, False);  { rax: адреса запису }
  if Failure <> ceNone then
    Exit;
  Offset := AllocTemp(Descs[D].Size);
  if Offset < 0 then
  begin
    Fail(ceTooLarge, Node);
    Exit;
  end;
  Emit($50);                             { push rax: джерело }
  EmitTempAddress(Offset);               { rax: копія }
  Emit($59);                             { pop rcx: джерело }
  Emit3($48, $89, $CE);                  { mov rsi, rcx: джерело }
  Emit3($48, $89, $C7);                  { mov rdi, rax: призначення }
  Emit3($48, $C7, $C1);                  { mov rcx, розмір }
  EmitNumber(Descs[D].Size, 4);
  Emit2($F3, $A4);                       { rep movsb }
  EmitTempAddress(Offset);               { rax: адреса копії }
end;

procedure Invoke(Routine: LongInt; Argument, Node: TAstNodeId);
var
  Count, I, OpenCount, D, Index, NilJump: LongInt;
  ArgNode: TAstNodeId;
  OpenLength: array[0..KISTOCHKA_MAX_PARAMETERS - 1] of Int64;
  { Звідки взяти приховану довжину відкритого масиву: -1 - стала
    OpenLength[I], інакше зміщення слота в рамці викликача. }
  OpenSlot: array[0..KISTOCHKA_MAX_PARAMETERS - 1] of LongInt;
  { Динамічний масив у відкритий параметр: вузол аргументу, з якого довжина
    читається в заголовку вже після іменованих аргументів; -1 - не він. }
  OpenNode: array[0..KISTOCHKA_MAX_PARAMETERS - 1] of TAstNodeId;
  Writable: Boolean;
  UseVia, UseViaValue, Hidden: Boolean;
  Via, Symbol: TSymbol;
begin
  UseVia := ViaActive;
  UseViaValue := ViaValueActive;
  Via := ViaSymbol;
  ViaActive := False;
  ViaValueActive := False;
  { Викликач міг покласти адресу призначення для результату-запису }
  Hidden := ResultDestPending;
  ResultDestPending := False;
  Count := 0;
  OpenCount := 0;
  while (Argument >= 0) and (Failure = ceNone) do
  begin
    if Count >= Routines[Routine].NamedCount then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
    if IsOpenArrayDesc[Routines[Routine].ParameterDesc[Count]] then
    begin
      { Відкритий масив: передаємо адресу першого елемента, а довжину -
        окремим слотом після всіх іменованих аргументів. }
      ArgNode := Argument;
      while (ArgNode >= 0) and (Tree^.Nodes[ArgNode].Kind = akExpression) do
        ArgNode := Tree^.Nodes[ArgNode].LastChild;
      Designator(ArgNode, D, Writable);
      if Failure <> ceNone then
        Exit;
      OpenSlot[OpenCount] := -1;
      OpenNode[OpenCount] := -1;
      if (D >= 0) and IsOpenArrayDesc[D] then
      begin
        { Відкритий масив, що сам прийшов параметром: `ImplFormat(Fmt, Args)`
          з `Args: array of string`. У рамці лежить вказівник на дані, а
          довжина - в окремому прихованому слоті тієї ж рамки. Тож
          розіменовуємо слот і передаємо далі ту саму довжину: у вказівника
          немає ні Hi, ні Lo, і стара перевірка dkArray відмовляла
          ceTypeMismatch (стіна ui/src/vy_os.pas:407). }
        FillChar(Symbol, SizeOf(Symbol), 0);
        if (ArgNode >= 0) and (Tree^.Nodes[ArgNode].Kind = akIdentifier) and
           FindSymbol(ArgNode, Symbol) and (Current >= 0) then
          Index := Routines[Current].ParameterCount - 1 -
            ((Symbol.Displacement - 16) div 8)
        else
          Index := -1;
        if (Index < 0) or (Index >= Routines[Current].ParameterCount) or
           (Routines[Current].HiddenOf[Index] < 0) then
        begin
          Fail(ceTypeMismatch, Argument);
          Exit;
        end;
        EmitLoadAtRax(ttInt64);          { mov rax, [rax]: вказівник на дані }
        OpenSlot[OpenCount] := 16 + 8 * (Routines[Current].ParameterCount - 1 -
          Routines[Current].HiddenOf[Index]);
        OpenLength[OpenCount] := 0;
      end
      else if (D >= 0) and IsDynArrayDesc[D] then
      begin
        { Динамічний масив у відкритий параметр (`SeenCode(..., AFrom, ...)`
          з `AFrom: array of LongInt`): у слоті лежить вказівник на дані, а
          довжина - в заголовку [ptr-8] (nil - 0). Вказівник віддаємо зараз,
          довжину дочитаємо після всіх іменованих аргументів. }
        EmitLoadAtRax(ttInt64);
        OpenNode[OpenCount] := ArgNode;
        OpenLength[OpenCount] := 0;
      end
      else
      begin
        if Descs[D].Kind <> dkArray then
        begin
          Fail(ceTypeMismatch, Argument);
          Exit;
        end;
        OpenLength[OpenCount] := Descs[D].Hi - Descs[D].Lo + 1;
      end;
      Inc(OpenCount);
    end
    else if Routines[Routine].ParamByValueRecord[Count] then
      ValueRecordArgument(Argument, Routines[Routine].ParameterDesc[Count])
    else if Routines[Routine].ByReference[Count] then
      ReferenceArgument(Argument, Routines[Routine].ParameterDesc[Count],
        Routines[Routine].ParamReadOnly[Count],
        Routines[Routine].ParamUntyped[Count])
    else if not ShortStringConstAsPChar(Argument,
      Routines[Routine].ParameterDesc[Count]) then
      ExpressionForDesc(Argument, Routines[Routine].ParameterDesc[Count]);
    Emit($50);                           { push rax }
    Inc(Count);
    Argument := Tree^.Nodes[Argument].NextSibling;
  end;
  if Count <> Routines[Routine].NamedCount then
    Fail(ceTypeMismatch, Node);
  for I := 0 to OpenCount - 1 do
  begin
    if OpenNode[I] >= 0 then
    begin
      Designator(OpenNode[I], D, Writable);
      if Failure <> ceNone then
        Exit;
      EmitLoadAtRax(ttInt64);            { mov rax, [rax]: вказівник на дані }
      Emit3($48, $85, $C0);              { test rax, rax }
      NilJump := Jump($0F, $84);         { je: nil - довжина 0 }
      Emit4($48, $8B, $40, $F8);         { mov rax, [rax-8] }
      Land(NilJump);
    end
    else if OpenSlot[I] >= 0 then
      EmitLoad(ttInt64, plFrame, OpenSlot[I], 0)
    else
      LoadImmediate(0, OpenLength[I]);
    Emit($50);                           { push rax: прихована довжина }
  end;
  if Routines[Routine].IsMsAbi then
  begin
    { Аргументи вже на стеку: аргумент I лежить у [rsp+8*(Count-1-I)].
      Перші чотири - в rcx, rdx, r8, r9; п'ятий лишається на стеку й після
      `sub rsp, 32` опиняється за тіньовим блоком, де його й чекає ABI. }
    for I := 0 to Count - 1 do
      if I <= 3 then
      begin
        D := 8 * (Count - 1 - I);
        case I of
          0: Emit4($48, $8B, $8C, $24);   { mov rcx, [rsp+d32] }
          1: Emit4($48, $8B, $94, $24);   { mov rdx, [rsp+d32] }
          2: Emit4($4C, $8B, $84, $24);   { mov r8, [rsp+d32] }
          3: Emit4($4C, $8B, $8C, $24);   { mov r9, [rsp+d32] }
        end;
        EmitNumber(D, 4);
      end;
    Emit4($48, $83, $EC, 32);             { sub rsp, 32: тіньовий блок }
  end
  else if Routines[Routine].IsAsm then
    for I := Count - 1 downto 0 do
      EmitPopArgument(I);
  { Вкладена підпрограма бачить рамку батька через статичну ланку в r10.
    Ставимо її останньою: обчислення аргументів могли викликати інші
    підпрограми й перезаписати r10. Виклик ззовні лексичної області -
    відмова, а не ланка в нікуди. }
  if Routines[Routine].Level > 0 then
  begin
    if not IsAncestor(Current, Routines[Routine].ParentRoutine) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    EmitStaticLink(Routine);
  end;
  if UseViaValue then
  begin
    if Routines[Routine].IsMsAbi then
      { Аргументи лишились на стеку, а зверху - тіньовий блок 32 байти,
        тож вказівник на підпрограму лежить за ними. }
      D := 32 + 8 * (Count + OpenCount)
    else if Routines[Routine].IsAsm then
      D := 0
    else
      D := 8 * (Count + OpenCount);
    if D = 0 then
      Emit4($48, $8B, $04, $24)          { mov rax, [rsp] }
    else
    begin
      Emit4($48, $8B, $84, $24);         { mov rax, [rsp+d32] }
      EmitNumber(D, 4);
    end;
    Emit2($FF, $D0);                     { call rax }
  end
  else if UseVia then
  begin
    EmitLoad(ttInt64, Via.Place, Via.Displacement, Via.Level);
    Emit2($FF, $D0);                     { call rax }
  end
  else
  begin
    Emit($E8);                           { call rel32 }
    EmitCallTarget(Routine);
  end;
  if Routines[Routine].IsMsAbi then
  begin
    if Routines[Routine].IsFunction then
      ExtendRaxTo(Routines[Routine].ResultType);
    Emit3($48, $81, $C4);                { add rsp: аргументи й тіньовий блок }
    EmitNumber(8 * (Count + OpenCount) + 32 + Ord(Hidden) * 8 +
      Ord(UseViaValue) * 8, 4);
  end
  else if Routines[Routine].IsAsm then
  begin
    if Routines[Routine].IsFunction then
      ExtendRaxTo(Routines[Routine].ResultType);
    if UseViaValue then
    begin
      Emit3($48, $83, $C4);              { add rsp, 8: saved callback }
      Emit(8);
    end;
  end
  else if (Count > 0) or Hidden or UseViaValue or (OpenCount > 0) then
  begin
    Emit3($48, $81, $C4);                { add rsp, imm32 }
    EmitNumber(8 * (Count + OpenCount) + Ord(Hidden) * 8 +
      Ord(UseViaValue) * 8, 4);
  end;
end;

{ Виклик через змінну процедурного типу: сигнатуру копіюємо в тимчасовий опис,
  решту робить Invoke. Повертає індекс опису або -1, якщо ім'я - не така змінна. }
function IndirectRoutine(Name: TAstNodeId): LongInt;
var
  Symbol: TSymbol;
  Base, Field: TAstNodeId;
  E: TExpr;
  D: LongInt;
  Writable: Boolean;
begin
  IndirectRoutine := -1;
  if Tree^.Nodes[Name].Kind = akIdentifier then
  begin
    if FindSymbol(Name, Symbol) and not Symbol.IsConst and
       IsPointerDesc(Symbol.Desc) and (Descs[Symbol.Desc].Sig >= 0) then
    begin
      Routines[KISTOCHKA_ROUTINE_SENTINEL] := SigRoutines[Descs[Symbol.Desc].Sig];
      ViaSymbol := Symbol;
      ViaActive := True;
      IndirectRoutine := KISTOCHKA_ROUTINE_SENTINEL;
      Exit;
    end;
    { D.Platform.Fence(...): у позиції оператора парсер дає імена підряд
      (D, Platform, Fence), а не akFieldExpression. Адресу й тип поля дає
      той самий StepField, що й у Designator. }
    if (Tree^.Nodes[Name].NextSibling >= 0) and
       (Tree^.Nodes[Tree^.Nodes[Name].NextSibling].Kind = akIdentifier) then
    begin
      if not FindSymbol(Name, Symbol) or Symbol.IsConst then
        Exit;
      D := Symbol.Desc;
      if (D < 0) or not (Descs[D].Kind in [dkRecord, dkPointer]) then
        Exit;
      { `C^.Field(...)`: основа - вказівник на запис, тож спершу
        розіменовуємо його. Без `^` ланцюжок вказівника не приймаємо. }
      if (Descs[D].Kind = dkPointer) and (TokenAfter(Name) <> tkCaret) then
        Exit;
      EmitAddress(Symbol.Place, Symbol.Displacement, Symbol.Level);
      Writable := not (Symbol.ReadOnly or
        IsLoopVariable(Symbol.Place, Symbol.Displacement));
      if Descs[D].Kind = dkPointer then
      begin
        StepDeref(D, Name);
        if Failure <> ceNone then
          Exit;
        if (D < 0) or (Descs[D].Kind <> dkRecord) then
        begin
          Fail(ceTypeMismatch, Name);
          Exit;
        end;
      end;
      Field := Tree^.Nodes[Name].NextSibling;
      while (Field >= 0) and (Tree^.Nodes[Field].Kind = akIdentifier) do
      begin
        StepField(D, Field, Writable);
        if Failure <> ceNone then
          Exit;
        Field := Tree^.Nodes[Field].NextSibling;
      end;
      if not IsPointerDesc(D) or (Descs[D].Sig < 0) then
      begin
        Fail(ceTypeMismatch, Name);
        Exit;
      end;
      LoadValue(D, Name);
      if Failure <> ceNone then
        Exit;
      Routines[KISTOCHKA_ROUTINE_SENTINEL] := SigRoutines[Descs[D].Sig];
      Emit($50);                         { push computed callback address }
      ViaValueActive := True;
      IndirectRoutine := KISTOCHKA_ROUTINE_SENTINEL;
      Exit;
    end;
    Exit;
  end;
  if Tree^.Nodes[Name].Kind <> akFieldExpression then
    Exit;
  { Основа поля - будь-який десигнатор, не лише ім'я: ядро кличе процедурне
    поле через вказівник (`C^.EnterCritical(...)` у wsm_pci_mech1,
    `D.Platform.Fence(...)` у wsm_virtio_blk). Раніше основа мусила бути
    akIdentifier, і такі виклики падали ceUnknownName. }
  Base := Tree^.Nodes[Name].FirstChild;
  while (Base >= 0) and
        (Tree^.Nodes[Base].Kind in [akFieldExpression, akExpression]) do
  begin
    if Tree^.Nodes[Base].Kind = akFieldExpression then
      Base := Tree^.Nodes[Base].FirstChild
    else
      Base := Tree^.Nodes[Base].LastChild;
  end;
  { Основа поля - будь-який десигнатор: змінна (R.F), елемент масиву
    (A[i].F) чи вказівник (P^.F). Адресу й тип поля в усіх випадках дає
    Expression(Name); тут лише відсіюємо основи, для яких Expression не
    має шляху. }
  if (Base < 0) or not IsDesignatorNode(Base) then
    Exit;
  E := Expression(Name);
  if Failure <> ceNone then
    Exit;
  D := E.Desc;
  if not IsPointerDesc(D) or (Descs[D].Sig < 0) then
  begin
    Fail(ceTypeMismatch, Name);
    Exit;
  end;
  Routines[KISTOCHKA_ROUTINE_SENTINEL] := SigRoutines[Descs[D].Sig];
  Emit($50);                               { push computed callback address }
  ViaValueActive := True;
  IndirectRoutine := KISTOCHKA_ROUTINE_SENTINEL;
end;

{ Підпрограма за іменем; локальна чи глобальна змінна її затуляє. }
function CalledRoutine(Name: TAstNodeId): LongInt;
var
  Offset, Length, Own: LongInt;
  Shadow: TSymbol;
begin
  CalledRoutine := -1;
  NameSpan(Name, Offset, Length);
  if (FindLocal(Offset, Length) >= 0) or
     FindOuterSymbol(Name, Offset, Length, Shadow) then
    Exit;
  { Власна рутина модуля (зокрема вкладена) затінює однойменне глобальне
    з ІНШОГО модуля. Стіна: у vy_fat.pas вкладена Sector у FatList, а в
    vy_disk_view.pas - глобальна `Sector: TOsSector`; FindGlobal знаходив
    чуже глобальне, CalledRoutine повертала -1, і `Sector(B)` у Scan
    відмовляв ceUnknownName. }
  Own := FindOwnRoutine(Offset, Length);
  if Own >= 0 then
    CalledRoutine := Own
  else if FindGlobal(Offset, Length) < 0 then
    CalledRoutine := FindRoutine(Offset, Length);
end;

{ Як у FPC, оголошена в програмі чи модулі підпрограма затінює однойменну
  вбудовану. Інакше виклик мовчки підмінявся б. }
function BuiltinIs(Node: TAstNodeId; Spelling: PChar): Boolean;
begin
  BuiltinIs := NameIs(Node, Spelling) and (CalledRoutine(Node) < 0);
end;

{ `System.X` у позиції виклику: вузол-ім'я X, якщо Callee - поле `System.X`,
  інакше -1. У FPC `System.Copy(...)` і `Copy(...)` - та сама вбудована
  функція; стіна - ui/src/vy_fm_fs.pas:345
  `System.Copy(Dst, 1, Length(Src) + 1) = Src + '/'`. }
function SystemNameNode(Callee: TAstNodeId): TAstNodeId;
var
  Offset, Length: LongInt;
  Base: TAstNodeId;
begin
  SystemNameNode := -1;
  if (Callee < 0) or (Tree^.Nodes[Callee].Kind <> akFieldExpression) then
    Exit;
  Base := Tree^.Nodes[Callee].FirstChild;
  if (Base < 0) or (Tree^.Nodes[Base].Kind <> akIdentifier) then
    Exit;
  NameSpan(Base, Offset, Length);
  if not WordIs(Offset, Length, 'system') then
    Exit;
  if Tree^.Nodes[Callee].LastChild <> Tree^.Nodes[Base].NextSibling then
    Exit;
  SystemNameNode := Tree^.Nodes[Callee].LastChild;
end;

{ Вбудована функція на ім'я, зокрема записана через `System.`. }
function BuiltinNameIs(Callee: TAstNodeId; Spelling: PChar): Boolean;
var
  Inner: TAstNodeId;
begin
  BuiltinNameIs := BuiltinIs(Callee, Spelling);
  if BuiltinNameIs then
    Exit;
  Inner := SystemNameNode(Callee);
  if Inner < 0 then
    Exit;
  BuiltinNameIs := BuiltinIs(Inner, Spelling);
end;

procedure DivideByZeroTrap;
var
  SkipTrap: LongInt;
begin
  Emit3($48, $85, $C9);          { test rcx, rcx }
  SkipTrap := Jump($0F, $85);    { jnz }
  Emit($B8);                     { mov eax, 200 }
  EmitNumber(200, 4);
  EmitExit;
  Land(SkipTrap);
end;

function ComparisonCode(Op: LongInt; Unsigned: Boolean): Byte;
begin
  ComparisonCode := 0;
  if Op = Ord(tkEqual) then ComparisonCode := $94
  else if Op = Ord(tkNotEqual) then ComparisonCode := $95
  else if Unsigned then
  begin
    if Op = Ord(tkLess) then ComparisonCode := $92
    else if Op = Ord(tkLessEqual) then ComparisonCode := $96
    else if Op = Ord(tkGreater) then ComparisonCode := $97
    else if Op = Ord(tkGreaterEqual) then ComparisonCode := $93;
  end
  else
  begin
    if Op = Ord(tkLess) then ComparisonCode := $9C
    else if Op = Ord(tkLessEqual) then ComparisonCode := $9E
    else if Op = Ord(tkGreater) then ComparisonCode := $9F
    else if Op = Ord(tkGreaterEqual) then ComparisonCode := $9D;
  end;
end;

function IsComparison(Op: LongInt): Boolean;
begin
  IsComparison := (Op = Ord(tkEqual)) or (Op = Ord(tkNotEqual)) or
    (Op = Ord(tkLess)) or (Op = Ord(tkLessEqual)) or
    (Op = Ord(tkGreater)) or (Op = Ord(tkGreaterEqual));
end;

{ Зсуви: FPC рахує їх у розрядності типу лівого операнда. }
function Shift(Node: TAstNodeId; Op: LongInt): TExpr;
var
  Left, Right: TAstNodeId;
  L, C, R: TExpr;
  Count: LongInt;
  Wide, Variable, Signed: Boolean;
  Bits: LongInt;
begin
  Shift := ConstExprOf(ecS, 0);
  Shift.IsConst := False;
  Left := Tree^.Nodes[Node].FirstChild;
  Right := Tree^.Nodes[Node].LastChild;
  Variable := not (TryConst(Right, C) and (C.Cls = ecS));
  Count := 0;
  if not Variable then
  begin
    if (C.Value < 0) or (C.Value > 63) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    Count := LongInt(C.Value);
  end;
  L := Expression(Left);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(L.Cls) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  { Стала без типу набуває найменшого типу, як у FPC. }
  if L.IsConst and (L.Bits = 0) then
  begin
    if (L.Value >= 0) and (L.Value <= $7FFFFFFF) then
    begin
      L.TypeId := ttLongInt;
      L.Bits := 32;
    end
    else if (L.Value >= 0) and (L.Value <= $FFFFFFFF) then
    begin
      L.TypeId := ttLongWord;
      L.Bits := 32;
    end
    else
    begin
      L.TypeId := ttInt64;
      L.Bits := 64;
    end;
  end;
  Wide := L.Bits = 64;
  { Byte і Word, як у FPC, розширюються до 32 біт перед зсувом. Знакові
    вузькі типи (ShortInt, SmallInt) поки не підтримуємо. }
  if not Wide then
  begin
    if (L.TypeId = ttByte) or (L.TypeId = ttWord) then
    begin
      L.TypeId := ttLongInt;
      L.Bits := 32;
    end
    else if (L.TypeId = ttNone) and (L.Bits <= 32) then
    begin
      { Побітове and/or/xor власного TypeId не має, але клас і розрядність
        у нього є: `(Bus and $FF) shl 16` у wsm.pci. FPC бере розрядність
        зсуву з типу операнда - беремо її з класу виразу й розширюємо до
        32 біт так само, як Byte і Word. }
      if L.Cls = ecU then
        L.TypeId := ttLongWord
      else
        L.TypeId := ttLongInt;
      L.Bits := 32;
    end
    else if not ((L.TypeId = ttLongInt) or (L.TypeId = ttLongWord)) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
  end;
  Bits := L.Bits;
  Signed := (not Wide) and (L.TypeId = ttLongInt);
  if (not Variable) and (Count >= Bits) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  if (not Variable) and (Op = Ord(tkShr)) and Signed and (Count = 0) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  if Variable then
  begin
    Emit($50);                           { push rax: значення }
    R := Expression(Right);
    if Failure <> ceNone then
      Exit;
    if not ClassIsInt(R.Cls) then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
    Emit2($89, $C1);                     { mov ecx, eax }
    Emit($58);                           { pop rax }
  end;
  Shift := L;
  Shift.TypeId := ttNone;
  Shift.IsConst := False;
  if Op = Ord(tkShl) then
  begin
    if Variable then
    begin
      { Лічильник зводиться за модулем розрядності, як у FPC на x86-64. }
      if Wide then Emit($48);
      Emit2($D3, $E0);                   { shl rax|eax, cl }
    end
    else
    begin
      Emit3($48, $C1, $E0);              { shl rax, imm8 }
      Emit(Byte(Count));
    end;
    if not Wide then
    begin
      if Signed then
        Emit3($48, $63, $C0)             { movsxd rax, eax }
      else
        Emit2($89, $C0);                 { mov eax, eax }
    end;
  end
  else
  begin
    if not Wide then
      Emit2($89, $C0);                   { zero-extend до 32 біт }
    if Variable then
    begin
      if Wide then Emit($48);
      Emit2($D3, $E8);                   { shr rax|eax, cl }
    end
    else
    begin
      Emit3($48, $C1, $E8);              { shr rax, imm8 }
      Emit(Byte(Count));
    end;
    if not Wide then
    begin
      Shift.Cls := ecS;
      Shift.Narrow := False;
    end;
  end;
end;

{ X in [a, b, lo..hi]: елементи - сталі; порівняння з кожним, перехід на "так". }
function InSet(Node: TAstNodeId): TExpr;
const
  MaxHits = 64;
var
  Left, SetNode, Item, LowNode, HighNode: TAstNodeId;
  L, R, Lo, Hi: TExpr;
  Hits: array[0..MaxHits - 1] of LongInt;
  HitCount, Next, Done, I, Skip: LongInt;
begin
  InSet := ExprOfType(ttBoolean);
  Left := Tree^.Nodes[Node].FirstChild;
  SetNode := Tree^.Nodes[Node].LastChild;
  L := Expression(Left);
  if Failure <> ceNone then
    Exit;
  if ((L.Cls <> ecS) and (L.Cls <> ecC) and (L.Cls <> ecU)) or (L.Bits = 64) and
     (L.Cls = ecU) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;

  { Множина-значення (змінна чи вираз типу set of T): перевіряємо біт у масці.
    Значення X вже в rax, тож ховаємо його на стеку, поки рахуємо маску. }
  if not ((Tree^.Nodes[SetNode].Kind = akExpression) and
     (Tree^.Nodes[SetNode].OperatorCode = Ord(tkLBracket))) then
  begin
    Emit($50);                         { push rax: значення X }
    R := Expression(SetNode);
    if Failure <> ceNone then
      Exit;
    if (R.Cls <> ecS) and (R.Cls <> ecU) then
    begin
      Fail(ceTypeMismatch, SetNode);
      Exit;
    end;
    Emit($59);                         { pop rcx: X }
    Emit3($48, $81, $F9);              { cmp rcx, 32 }
    EmitNumber(32, 4);
    Skip := Jump($0F, $83);            { jae: поза множиною }
    Emit3($48, $D3, $E8);              { shr rax, cl }
    Emit3($83, $E0, $01);              { and eax, 1 }
    Done := Jump($E9, 0);
    Land(Skip);
    Emit2($31, $C0);                   { xor eax, eax }
    Land(Done);
    Exit;
  end;
  HitCount := 0;
  Item := Tree^.Nodes[SetNode].FirstChild;
  while (Item >= 0) and (Failure = ceNone) do
  begin
    if (Tree^.Nodes[Item].Kind = akBinaryExpression) and
       (Tree^.Nodes[Item].OperatorCode = Ord(tkRange)) then
    begin
      LowNode := Tree^.Nodes[Item].FirstChild;
      HighNode := Tree^.Nodes[Item].LastChild;
    end
    else
    begin
      LowNode := Item;
      HighNode := Item;
    end;
    if not (TryConst(LowNode, Lo) and TryConst(HighNode, Hi)) or
       (Lo.Value < 0) or (Hi.Value > $7FFFFFFF) or (Lo.Value > Hi.Value) then
    begin
      Fail(ceUnsupported, Item);
      Exit;
    end;
    if HitCount >= MaxHits then
    begin
      Fail(ceTooLarge, Item);
      Exit;
    end;
    if Lo.Value = Hi.Value then
    begin
      Emit2($48, $3D);                   { cmp rax, imm32 }
      EmitNumber(LongWord(Lo.Value), 4);
      Hits[HitCount] := Jump($0F, $84);  { je }
      Inc(HitCount);
    end
    else
    begin
      Emit2($48, $3D);
      EmitNumber(LongWord(Lo.Value), 4);
      Next := Jump($0F, $8C);            { jl далі }
      Emit2($48, $3D);
      EmitNumber(LongWord(Hi.Value), 4);
      Hits[HitCount] := Jump($0F, $8E);  { jle так }
      Inc(HitCount);
      Land(Next);
    end;
    Item := Tree^.Nodes[Item].NextSibling;
  end;
  Emit2($31, $C0);                       { xor eax, eax }
  Done := Jump($E9, 0);
  for I := 0 to HitCount - 1 do
    Land(Hits[I]);
  Emit($B8);                             { mov eax, 1 }
  EmitNumber(1, 4);
  Land(Done);
end;

{ Вузол - конструктор множини [a, b], можливо загорнутий в обгортку виразу.

  Сам конструктор - це akExpression з OperatorCode = tkLBracket; його діти -
  елементи, тож обхід по LastChild ішов повз нього до останнього елемента і
  завжди повертав False. Через це згортка TryConst не бачила конструктора і
  рахувала [kA] + [kB] як 1 + 2: тихо неправильний образ. Індексація сюди не
  потрапляє - вона має власний вид akIndexExpression. }
function IsSetLiteralNode(Node: TAstNodeId): Boolean;
begin
  while (Node >= 0) and (Tree^.Nodes[Node].Kind = akExpression) do
  begin
    if Tree^.Nodes[Node].OperatorCode = Ord(tkLBracket) then
    begin
      IsSetLiteralNode := True;
      Exit;
    end;
    Node := Tree^.Nodes[Node].LastChild;
  end;
  IsSetLiteralNode := (Node >= 0) and (Tree^.Nodes[Node].Kind = akSetLiteral);
end;

function IsSetValueNode(Node: TAstNodeId): Boolean;
begin
  IsSetValueNode := False;
  if IsSetLiteralNode(Node) then
  begin
    IsSetValueNode := True;
    Exit;
  end;
  while (Node >= 0) and (Tree^.Nodes[Node].Kind = akExpression) do
    Node := Tree^.Nodes[Node].LastChild;
  if (Node >= 0) and (Tree^.Nodes[Node].Kind = akBinaryExpression) and
     ((Tree^.Nodes[Node].OperatorCode = Ord(tkPlus)) or
      (Tree^.Nodes[Node].OperatorCode = Ord(tkMinus)) or
      (Tree^.Nodes[Node].OperatorCode = Ord(tkStar))) then
    IsSetValueNode :=
      IsSetValueNode(Tree^.Nodes[Node].FirstChild) and
      IsSetValueNode(Tree^.Nodes[Node].LastChild);
end;

function IsSetOperand(Desc: LongInt; Node: TAstNodeId): Boolean;
begin
  IsSetOperand := IsSetDesc(Desc) or IsSetValueNode(Node);
end;

function AreSetOperandsCompatible(LeftDesc: LongInt; LeftNode: TAstNodeId;
  RightDesc: LongInt; RightNode: TAstNodeId): Boolean;
var
  LeftIsSet, RightIsSet: Boolean;
begin
  AreSetOperandsCompatible := False;
  LeftIsSet := IsSetOperand(LeftDesc, LeftNode);
  RightIsSet := IsSetOperand(RightDesc, RightNode);
  if LeftIsSet <> RightIsSet then
    Exit;
  if IsSetDesc(LeftDesc) and IsSetDesc(RightDesc) and
     (LeftDesc <> RightDesc) then
    Exit;
  AreSetOperandsCompatible := True;
end;

{ `'ab' + #10 + 'cd'` - конкатенація рядкових і символьних літералів.
  Пул рядків уже розбирає весь проміжок джерела (лапки, #NN, знаки + між
  частинами), тож такому вузлу треба лише не дати піти в цілу арифметику. }
function IsStringPartNode(Node: TAstNodeId): Boolean; forward;

function IsStringConcatNode(Node: TAstNodeId): Boolean;
begin
  while (Node >= 0) and (Tree^.Nodes[Node].Kind = akExpression) do
    Node := Tree^.Nodes[Node].LastChild;
  IsStringConcatNode := (Node >= 0) and
    (Tree^.Nodes[Node].Kind = akBinaryExpression) and
    (Tree^.Nodes[Node].OperatorCode = Ord(tkPlus)) and
    IsStringPartNode(Tree^.Nodes[Node].FirstChild) and
    IsStringPartNode(Tree^.Nodes[Node].LastChild);
end;

function IsStringPartNode(Node: TAstNodeId): Boolean;
begin
  while (Node >= 0) and (Tree^.Nodes[Node].Kind = akExpression) do
    Node := Tree^.Nodes[Node].LastChild;
  if Node < 0 then
    IsStringPartNode := False
  else if (Tree^.Nodes[Node].Kind = akStringLiteral) or
          (Tree^.Nodes[Node].Kind = akCharacterLiteral) then
    IsStringPartNode := True
  else if (Tree^.Nodes[Node].Kind = akBinaryExpression) and
          (Tree^.Nodes[Node].OperatorCode = Ord(tkPlus)) then
    IsStringPartNode :=
      IsStringPartNode(Tree^.Nodes[Node].FirstChild) and
      IsStringPartNode(Tree^.Nodes[Node].LastChild)
  else
    IsStringPartNode := False;
end;

function ByRefCallResultDesc(Node: TAstNodeId): LongInt; forward;


{ ---------- конкатенація ShortString ---------- }

{ Чи вузол позначає рядкове ЗНАЧЕННЯ в підмножині: рядковий або символьний
  літерал, змінна чи параметр ShortString, виклик, що повертає ShortString
  прихованим вказівником, або така сама конкатенація. Питаємо ДО виклику
  Expression: у літерала Expression дає адресу в пулі без байта довжини, а
  конкатенації потрібен саме блок ShortString. }
{ Операнд-символ: у режимі H+ `Char + Char` - це AnsiString із двох знаків,
  а не арифметика. Питаємо ДО Expression: значення символу в rax - байт, а
  конкатенації потрібен блок із заголовком. }
function IsCharOperandNode(Node: TAstNodeId): Boolean;
var
  Inner: TAstNodeId;
  Symbol: TSymbol;
  Callee, Routine: LongInt;
  D: LongInt;
begin
  IsCharOperandNode := False;
  Inner := Node;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  if Inner < 0 then
    Exit;
  case Tree^.Nodes[Inner].Kind of
    akCharacterLiteral:
      IsCharOperandNode := True;
    akIndexExpression, akFieldExpression:
      begin
        { `Arr[I]` над масивом Char, `PChar[I]`, `AnsiString[I]` і поле `R.C` - теж
          значення Char. Без цієї гілки `S := S + Buf[I]` відмовляв
          ceTypeMismatch: операндом конкатенації він не ставав, а шлях
          AnsiString його не брав. }
        D := AnsiOperandDesc(Inner);
        IsCharOperandNode := (D >= 0) and (D <> -2) and
          (Descs[D].Kind = dkScalar) and (ScalarOf(D) = ttChar);
      end;
    akCallExpression, akIdentifier:
      begin
        { Вбудований Chr - це значення типу Char, а не оголошена routine. }
        if (Tree^.Nodes[Inner].Kind = akCallExpression) and
           (Tree^.Nodes[Inner].FirstChild >= 0) and
           NameIs(Tree^.Nodes[Inner].FirstChild, 'chr') then
        begin
          IsCharOperandNode := True;
          Exit;
        end;
        { Приведення до Char: `Char(Ch)` - теж значення Char. Парсер дає його
          як виклик із akNamedType у першому вузлі, тож CalledRoutine такого
          "виклику" не знаходить і операнд лишався невидимим: конкатенація
          `D.Model + Char(Ch)` у kernel/wsm_nvme.pas:565 відмовляла
          ceTypeMismatch, хоч FPC приймає. }
        if (Tree^.Nodes[Inner].Kind = akCallExpression) and
           (Tree^.Nodes[Inner].FirstChild >= 0) and
           (Tree^.Nodes[Tree^.Nodes[Inner].FirstChild].Kind = akNamedType) and
           (TypeOfNode(Tree^.Nodes[Inner].FirstChild) = ttChar) then
        begin
          IsCharOperandNode := True;
          Exit;
        end;
        { Приведення до AnsiChar: парсер дає його як звичайний ідентифікатор
          у першому вузлі виклику (akNamedType буває лише в ключового слова
          Char). Без цієї гілки `S := S + AnsiChar(Code)` у
          ui/src/vy_fat.pas:333 (AppendUtf8) відмовляв ceTypeMismatch, хоч
          FPC приймає. Ім'я мусить бути типом ttChar; оголошеної routine з
          таким ім'ям CalledRoutine нижче однаково не знайшов би. }
        if (Tree^.Nodes[Inner].Kind = akCallExpression) and
           (Tree^.Nodes[Inner].FirstChild >= 0) and
           (Tree^.Nodes[Tree^.Nodes[Inner].FirstChild].Kind = akIdentifier) and
           (TypeByName(Tree^.Nodes[Tree^.Nodes[Inner].FirstChild].StartOffset,
             NodeLength(Tree^.Nodes[Inner].FirstChild)) = ttChar) then
        begin
          IsCharOperandNode := True;
          Exit;
        end;
        D := -1;
        if Tree^.Nodes[Inner].Kind = akCallExpression then
        begin
          Callee := Tree^.Nodes[Inner].FirstChild;
          if Callee >= 0 then
          begin
            Routine := CalledRoutine(Callee);
            if Routine >= 0 then
              D := Routines[Routine].ResultDesc;
          end;
        end
        else
        begin
          if not FindSymbol(Inner, Symbol) then
            Exit;
          { Символьна стала (`Dirs + OS_PATH_DELIM`) - такий самий операнд,
            як літерал: FPC її приймає. }
          if Symbol.IsConst then
          begin
            IsCharOperandNode := Symbol.ConstExpr.Cls = ecC;
            Exit;
          end;
          D := Symbol.Desc;
        end;
        IsCharOperandNode := (D >= 0) and (Descs[D].Kind = dkScalar) and
          (ScalarOf(D) = ttChar);
      end;
  end;
end;

function IsStringOperandNode(Node: TAstNodeId): Boolean;
var
  Inner: TAstNodeId;
  Symbol: TSymbol;
  D: LongInt;
begin
  IsStringOperandNode := False;
  Inner := Node;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  if Inner < 0 then
    Exit;
  case Tree^.Nodes[Inner].Kind of
    akStringLiteral, akCharacterLiteral:
      IsStringOperandNode := True;
    akBinaryExpression:
      IsStringOperandNode :=
        (Tree^.Nodes[Inner].OperatorCode = Ord(tkPlus)) and
        IsStringOperandNode(Tree^.Nodes[Inner].FirstChild) and
        IsStringOperandNode(Tree^.Nodes[Inner].LastChild);
    akCallExpression:
      begin
        D := ByRefCallResultDesc(Inner);
        IsStringOperandNode := ((D >= 0) and Descs[D].ShortStr) or
          (IsCopyCall(Inner) and CopySourceIsShortString(Inner));
      end;
    akIdentifier:
      begin
        D := ByRefCallResultDesc(Inner);
        if (D >= 0) and Descs[D].ShortStr then
          IsStringOperandNode := True
        else if FindSymbol(Inner, Symbol) and (not Symbol.IsConst) and
                (Symbol.Desc >= 0) then
          IsStringOperandNode := Descs[Symbol.Desc].ShortStr;
      end;
    akFieldExpression, akIndexExpression, akDereferenceExpression:
      begin
        { Поле запису, елемент масиву, розіменований вказівник: опис без
          емісії коду. Доти конкатенація й присвоєння ShortString знали лише
          голе ім'я, тож `Rec.S + '!'` відмовляв ceTypeMismatch. }
        D := AnsiOperandDesc(Inner);
        IsStringOperandNode := (D >= 0) and Descs[D].ShortStr;
      end;
  end;
end;

{ Рядкове ЗНАЧЕННЯ для конкатенації в режимі коротких рядків: рядковий
  операнд, символ-значення або їхня конкатенація через `+`. У H- режимі FPC
  приймає `C + 'b'`, `C + C` і `C` у ShortString, а IsStringOperandNode
  символ не бачить. Літерали-символи сюди не потрапляють: їх уже покриває
  IsStringOperandNode. }
function IsStringOrCharValue(Node: TAstNodeId): Boolean;
var
  Inner: TAstNodeId;
begin
  if IsStringOperandNode(Node) or IsCharOperandNode(Node) then
    Exit(True);
  Inner := Node;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  IsStringOrCharValue := (Inner >= 0) and
    (Tree^.Nodes[Inner].Kind = akBinaryExpression) and
    (Tree^.Nodes[Inner].OperatorCode = Ord(tkPlus)) and
    IsStringOrCharValue(Tree^.Nodes[Inner].FirstChild) and
    IsStringOrCharValue(Tree^.Nodes[Inner].LastChild);
end;

{ Значення типу ShortString: рядковий операнд ShortString (змінна, поле,
  виклик, що повертає ShortString) або конкатенація, у якій хоч один
  операнд - такий рядок. Char поруч із ним FPC додає до ShortString, а от
  сама лише пара Char у режимі H+ - це вже AnsiString (її веде гілка
  EmitAnsiConcat), тож її сюди не беремо. }
function IsShortStringValue(Node: TAstNodeId): Boolean;
var
  Inner: TAstNodeId;
begin
  if IsStringOperandNode(Node) then
    Exit(True);
  Inner := Node;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  IsShortStringValue := (Inner >= 0) and
    (Tree^.Nodes[Inner].Kind = akBinaryExpression) and
    (Tree^.Nodes[Inner].OperatorCode = Ord(tkPlus)) and
    IsStringOrCharValue(Inner) and
    (IsStringOperandNode(Tree^.Nodes[Inner].FirstChild) or
     IsStringOperandNode(Tree^.Nodes[Inner].LastChild));
end;

{ Результат конкатенації: адреса блока ShortString[255] в арені. Клас -
  ecP (значення в rax - адреса), а дескриптор - сама рядкова розкладка, щоб
  Write/WriteLn і присвоєння бачили в ній ShortString, а не PChar. }
function StringValueExpr(Node: TAstNodeId): TExpr;
var
  D: LongInt;
begin
  D := ShortStringDesc(Node, 255);
  StringValueExpr := ExprOfType(ttInt64);
  StringValueExpr.Cls := ecP;
  StringValueExpr.TypeId := ttNone;
  StringValueExpr.Desc := D;
  StringValueExpr.IsConst := False;
end;

{ rax := вказівник на дані AnsiString із одного знака. Присвоєння `S := C`
  у FPC дає рядок із одного знака, а не число. }
procedure EmitAnsiFromChar(Node: TAstNodeId);
var
  Offset: LongInt;
begin
  LastStoreEnd := -1;
  Expression(Node);
  if Failure <> ceNone then
    Exit;
  Emit($50);                             { push rax: знак }
  Offset := AllocTemp(32);
  if Offset < 0 then
  begin
    Fail(ceTooLarge, Node);
    Exit;
  end;
  EmitTempAddress(Offset);               { rax: заголовок }
  Emit3($48, $C7, $00);                  { mov qword [rax], 0 }
  EmitNumber(0, 4);
  Emit4($C6, $40, $02, $01);             { mov byte [rax+2], 1 }
  Emit4($48, $C7, $40, $08);             { mov qword [rax+8], -1 }
  EmitNumber($FFFFFFFF, 4);
  Emit4($48, $C7, $40, $10);             { mov qword [rax+16], 1 }
  EmitNumber(1, 4);
  Emit($5F);                             { pop rdi: знак }
  Emit4($40, $88, $78, $18);             { mov [rax+24], dil }
  Emit4($C6, $40, $19, $00);             { mov byte [rax+25], 0 }
  Emit3($48, $83, $C0);                  { add rax, 24: назовні - дані }
  Emit(24);
end;

{ rax := вказівник на дані AnsiString, зробленого зі значення ShortString.
  Розкладка та сама, що в EmitAnsiFromChar і в конкатенації: заголовок 24
  байти, розмір елемента 1, лічильник посилань -1 (статичний блок) і 64-бітна
  довжина. Джерело - блок ShortString: байт [0] довжина, байти з [1].
  Блок береться з тимчасової арени рамки, тож два перетворення в одному
  виразі не залежать одне від одного. }
procedure EmitAnsiFromShortString(Node: TAstNodeId);
const
  { 24 заголовок + 255 байтів найдовшого ShortString + термінатор. }
  AnsiFromShortBlock = 288;
var
  D, Offset: LongInt;
  Writable: Boolean;
  Inner: TAstNodeId;
begin
  LastStoreEnd := -1;
  Inner := Node;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  if (Inner >= 0) and IsDesignatorNode(Inner) then
  begin
    { Змінна або поле запису: Designator кладе адресу блока ShortString у rax. }
    Designator(Inner, D, Writable);
    if (Failure = ceNone) and ((D < 0) or not Descs[D].ShortStr) then
      Fail(ceTypeMismatch, Inner);
  end
  else
    EmitStringOperandAddress(Node);
  if Failure <> ceNone then
    Exit;
  Emit3($0F, $B6, $08);                  { movzx ecx, byte [rax]: довжина }
  Emit3($48, $FF, $C0);                  { inc rax: байти після довжини }
  Emit($50);                             { push rax: джерело байтів }
  Emit($51);                             { push rcx: довжина }
  Offset := AllocTemp(AnsiFromShortBlock);
  if Offset < 0 then
  begin
    Fail(ceTooLarge, Node);
    Exit;
  end;
  EmitTempAddress(Offset);               { rax: заголовок }
  Emit3($48, $C7, $00);                  { mov qword [rax], 0 }
  EmitNumber(0, 4);
  Emit4($C6, $40, $02, $01);             { mov byte [rax+2], 1 }
  Emit4($48, $C7, $40, $08);             { mov qword [rax+8], -1 }
  EmitNumber($FFFFFFFF, 4);
  Emit($59);                             { pop rcx: довжина }
  Emit4($48, $89, $48, $10);             { mov [rax+16], rcx }
  Emit($5E);                             { pop rsi: джерело байтів }
  Emit3($48, $89, $C7);                  { mov rdi, rax }
  Emit3($48, $83, $C7);                  { add rdi, 24 }
  Emit(24);
  Emit2($F3, $A4);                       { rep movsb }
  Emit3($C6, $07, $00);                  { mov byte [rdi], 0: термінатор }
  Emit3($48, $83, $C0);                  { add rax, 24: назовні - дані }
  Emit(24);
end;

{ rax := вказівник на дані AnsiString, зробленого з PChar/PAnsiChar:
  AnsiString(P). FPC копіює байти до першого нуля (nil дає порожній рядок).
  Блок той самий, що в конкатенації та Copy: заголовок 24 байти, розмір
  елемента 1, лічильник посилань -1, 64-бітна довжина, дані й термінатор.
  Довше за 231 байт обрізаємо, як Copy і конкатенація. }
procedure EmitAnsiFromPChar(Node, Arg: TAstNodeId);
const
  AnsiPCharBlock = 256;
  AnsiPCharDataMax = AnsiPCharBlock - 25;
var
  E: TExpr;
  Offset, Loop, Zero, Limit, Done, NilJump: LongInt;
begin
  LastStoreEnd := -1;
  E := Expression(Arg);
  if Failure <> ceNone then
    Exit;
  if (E.Cls <> ecP) or (E.Desc < 0) or not IsPointerDesc(E.Desc) or
     (Descs[E.Desc].Target <> Ord(ttChar)) then
  begin
    Fail(ceTypeMismatch, Arg);
    Exit;
  end;
  Emit3($48, $85, $C0);                  { test rax, rax }
  NilJump := Jump($0F, $84);             { je: nil - порожній рядок }
  Emit3($48, $89, $C6);                  { mov rsi, rax: джерело }
  Emit2($31, $C9);                       { xor ecx, ecx: довжина }
  Loop := Size;
  Emit3($8A, $04, $0E);                  { mov al, [rsi+rcx] }
  Emit2($84, $C0);                       { test al, al }
  Zero := Jump($0F, $84);                { je Zero: кінець рядка }
  Emit3($48, $81, $F9);                  { cmp rcx, DataMax }
  EmitNumber(AnsiPCharDataMax, 4);
  Limit := Jump($0F, $83);               { jae Limit: далі обрізаємо }
  Emit3($48, $FF, $C1);                  { inc rcx }
  JumpBack($E9, 0, Loop);
  Land(Zero);
  Land(Limit);
  Offset := AllocTemp(AnsiPCharBlock);
  if Offset < 0 then
  begin
    Fail(ceTooLarge, Node);
    Exit;
  end;
  Emit($51);                             { push rcx: довжина }
  EmitTempAddress(Offset);               { rax: заголовок блока }
  Emit3($48, $C7, $00);                  { mov qword [rax], 0 }
  EmitNumber(0, 4);
  Emit4($C6, $40, $02, $01);             { mov byte [rax+2], 1: розмір елемента }
  Emit4($48, $C7, $40, $08);             { mov qword [rax+8], -1: посилань -1 }
  EmitNumber($FFFFFFFF, 4);
  Emit($59);                             { pop rcx: довжина }
  Emit4($48, $89, $48, $10);             { mov [rax+16], rcx: довжина }
  Emit3($48, $89, $C7);                  { mov rdi, rax }
  Emit3($48, $83, $C7);                  { add rdi, 24: дані }
  Emit(24);
  Emit2($F3, $A4);                       { rep movsb }
  Emit3($C6, $07, $00);                  { mov byte [rdi], 0: термінатор }
  Emit3($48, $83, $C0);                  { add rax, 24: назовні - дані }
  Emit(24);
  Done := Jump($E9, 0);
  Land(NilJump);
  Offset := AnsiEmptyOffset(Node);
  if Failure = ceNone then
    LoadPoolAddress(Offset, Node);
  Land(Done);
end;

{ AnsiString(X): X має бути вказівником на Char (PChar/PAnsiChar). Інший
  тип - відмова, а не мовчазне трактування числа як адреси. }
function AnsiCastExpr(Node, Callee: TAstNodeId): TExpr;
var
  Arg: TAstNodeId;
  D: LongInt;
begin
  AnsiCastExpr := ExprOfType(ttNone);
  Arg := Tree^.Nodes[Callee].NextSibling;
  if (Arg < 0) or (Tree^.Nodes[Arg].NextSibling >= 0) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  { AnsiString(X) і RawByteString(X) від AnsiString-значення - те саме
    значення: у FPC розкладка однакова, приведення не копіює. Стіна:
    ui/src/vy_text.pas:88 - `AnsiCastExpr := NextUtf8CodePoint(RawByteString(S), Pos)`,
    де S: string (AnsiString у H+); Кісточка вимагала PChar і відмовляла
    ceTypeMismatch. }
  D := AnsiOperandDesc(Arg);
  if (D >= 0) and IsAnsiDesc(D) then
  begin
    Expression(Arg);
    if Failure = ceNone then
      AnsiCastExpr := ExprOfDesc(AnsiStringDesc(Node));
    Exit;
  end;
  EmitAnsiFromPChar(Node, Arg);
  if Failure = ceNone then
    AnsiCastExpr := ExprOfDesc(AnsiStringDesc(Node));
end;

{ Операнд конкатенації AnsiString: rax - вказівник на дані, r8 - довжина
  (qword із заголовка, [rax-8]). Символ-значення кладемо в однослітовий
  тимчасовий байт: далі його копіює той самий цикл, що й рядок. }
procedure EmitAnsiConcatOperand(Node: TAstNodeId);
var
  Offset, D: LongInt;
begin
  { AnsiOperandDesc віддає опис будь-якого місця, тож "не AnsiString" -
    це не "-1", а "не -2 і не IsAnsiDesc". }
  D := AnsiOperandDesc(Node);
  if IsCharOperandNode(Node) and (D <> -2) and not IsAnsiDesc(D) then
  begin
    Expression(Node);
    if Failure <> ceNone then
      Exit;
    Offset := AllocTemp(8);
    if Offset < 0 then
    begin
      Fail(ceTooLarge, Node);
      Exit;
    end;
    Emit($50);                           { push rax: знак }
    EmitTempAddress(Offset);             { rax: байт під нього }
    Emit($5F);                           { pop rdi }
    Emit3($40, $88, $38);                { mov [rax], dil }
    Emit2($41, $B8);                     { mov r8d, 1: довжина }
    EmitNumber(1, 4);
    Exit;
  end;
  { ShortString-значення поруч з AnsiString: FPC перетворює його неявно,
    тож робимо блок AnsiString тим самим EmitAnsiFromShortString, що й
    присвоєння `S := Sh`. Без цієї гілки `Result := Result + Hex(B, 2) + ' '`
    у ui/src/vy_disk_view.pas:374 відмовляв ceTypeMismatch, хоч FPC друкує
    рядок. AnsiOperandDesc для виклику-ShortString віддає -1, для змінної -
    опис ShortString, тож питаємо IsShortStringValue, а не D. }
  if not IsAnsiOperand(Node) and not IsCharOperandNode(Node) and
     IsShortStringValue(Node) then
  begin
    EmitAnsiFromShortString(Node);
    if Failure <> ceNone then
      Exit;
    Emit4($4C, $8B, $40, $F8);           { mov r8, [rax-8]: довжина }
    Exit;
  end;
  if not EmitAnsiOperand(Node) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  Emit4($4C, $8B, $40, $F8);             { mov r8, [rax-8]: довжина }
end;

{ Конкатенація AnsiString у режимі H+: FPC дає новий рядок, а не змінює
  лівий. Блок беремо з тимчасової арени підпрограми з тим самим заголовком,
  що в літерала з пулу: кодова сторінка, розмір елемента, лічильник посилань
  -1 (статичний блок, його не звільняють) і 64-бітна довжина.

  Межа: дані результату вкладаються у 232 байти (заголовок 24 + термінатор).
  Довше - обрізаємо до 232, як ShortString обрізається до 255; у ядрі рядки
  коротші за це на порядок. Стеля не тиха: вона в README і у фікстурі. }
procedure EmitAnsiConcat(Node: TAstNodeId);
const
  AnsiConcatHeader = 24;
  AnsiConcatBlock = 256;
  AnsiConcatDataMax = AnsiConcatBlock - AnsiConcatHeader - 1;
var
  Left, Right, Offset, Clamp, Loop1, Loop1End, Loop2, Loop2End: LongInt;
begin
  LastStoreEnd := -1;
  Left := Tree^.Nodes[Node].FirstChild;
  Right := Tree^.Nodes[Node].LastChild;
  EmitAnsiConcatOperand(Left);
  if Failure <> ceNone then
    Exit;
  Emit($50);                             { push rax: лівий }
  Emit2($41, $50);                       { push r8: довжина лівої }
  EmitAnsiConcatOperand(Right);
  if Failure <> ceNone then
    Exit;
  Emit3($48, $89, $C6);                  { mov rsi, rax: правий }
  Emit3($4D, $89, $C1);                  { mov r9, r8: довжина правої }
  Emit2($41, $58);                       { pop r8: довжина лівої }
  Emit($5F);                             { pop rdi: лівий }
  Emit3($4D, $89, $C2);                  { mov r10, r8 }
  Emit3($4D, $01, $CA);                  { add r10, r9: сума довжин }
  Emit3($49, $81, $FA);                  { cmp r10, DataMax }
  EmitNumber(AnsiConcatDataMax, 4);
  Clamp := Jump($0F, $86);               { jbe: влізло }
  Emit2($41, $BA);                       { mov r10d, DataMax }
  EmitNumber(AnsiConcatDataMax, 4);
  Land(Clamp);
  Offset := AllocTemp(AnsiConcatBlock);
  if Offset < 0 then
  begin
    Fail(ceTooLarge, Node);
    Exit;
  end;
  EmitTempAddress(Offset);               { rax: заголовок блока }
  Emit3($48, $C7, $00);                  { mov qword [rax], 0 }
  EmitNumber(0, 4);
  Emit4($C6, $40, $02, $01);             { mov byte [rax+2], 1: розмір елемента }
  Emit4($48, $C7, $40, $08);             { mov qword [rax+8], -1: посилань -1 }
  EmitNumber($FFFFFFFF, 4);
  Emit4($4C, $89, $50, $10);             { mov [rax+16], r10: довжина }
  Emit3($49, $89, $C5);                  { mov r13, rax: початок блока }
  Emit4($48, $8D, $50, $18);             { lea rdx, [rax+24]: дані }
  Emit3($4D, $31, $DB);                  { xor r11, r11: скільки записано }
  Loop1 := Size;
  Emit3($4D, $39, $C3);                  { cmp r11, r8 }
  Loop1End := Jump($0F, $83);            { jae: ліва скінчилась }
  Emit3($4D, $39, $D3);                  { cmp r11, r10 }
  Land(Jump($0F, $83));                  { jae: місце скінчилось }
  Emit2($8A, $07);                       { mov al, [rdi] }
  Emit2($88, $02);                       { mov [rdx], al }
  Emit3($48, $FF, $C7);                  { inc rdi }
  Emit3($48, $FF, $C2);                  { inc rdx }
  Emit3($49, $FF, $C3);                  { inc r11 }
  JumpBack($E9, 0, Loop1);
  Land(Loop1End);
  Emit3($4D, $31, $E4);                  { xor r12, r12 }
  Loop2 := Size;
  Emit3($4D, $39, $CC);                  { cmp r12, r9 }
  Loop2End := Jump($0F, $83);            { jae: права скінчилась }
  Emit3($4C, $89, $D8);                  { mov rax, r11 }
  Emit3($4C, $01, $E0);                  { add rax, r12 }
  Emit3($4C, $39, $D0);                  { cmp rax, r10 }
  Land(Jump($0F, $83));                  { jae: місце скінчилось }
  Emit2($8A, $06);                       { mov al, [rsi] }
  Emit2($88, $02);                       { mov [rdx], al }
  Emit3($48, $FF, $C6);                  { inc rsi }
  Emit3($48, $FF, $C2);                  { inc rdx }
  Emit3($49, $FF, $C4);                  { inc r12 }
  JumpBack($E9, 0, Loop2);
  Land(Loop2End);
  Emit3($C6, $02, $00);                  { mov byte [rdx], 0: термінатор }
  Emit3($4C, $89, $E8);                  { mov rax, r13 }
  Emit3($48, $83, $C0);                  { add rax, 24: назовні - дані }
  Emit(24);
end;

{ rax := адреса блока ShortString для одного операнда конкатенації. }
procedure EmitStringOperandAddress(Node: TAstNodeId);
var
  Inner: TAstNodeId;
  Symbol: TSymbol;
  D: LongInt;
  Writable: Boolean;
  E: TExpr;
  Offset, Start: LongInt;
begin
  Inner := Node;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  if Inner < 0 then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  { Символ-значення як операнд конкатенації ShortString: FPC робить із
    нього рядок з одного знака. Char-змінна, поле запису, елемент масиву
    Char, виклик, що повертає Char, і Chr(...) не мають блока ShortString
    у памʼяті, тож кладемо значення в тимчасовий блок арени: [0] = 1,
    [1] = байт. Літерал-символ сюди не доходить - його бере пул. }
  if (Tree^.Nodes[Inner].Kind <> akCharacterLiteral) and
     IsCharOperandNode(Inner) then
  begin
    E := Expression(Inner);
    if Failure <> ceNone then
      Exit;
    Emit($50);                           { push rax: знак }
    Offset := AllocTemp(4);
    if Offset < 0 then
    begin
      Fail(ceTooLarge, Inner);
      Exit;
    end;
    EmitTempAddress(Offset);             { rax: блок ShortString }
    Emit($5F);                           { pop rdi: знак }
    Emit3($C6, $00, $01);                { mov byte [rax], 1: довжина }
    Emit4($40, $88, $78, $01);           { mov [rax+1], dil: знак }
    Emit4($C6, $40, $02, $00);           { mov byte [rax+2], 0 }
    Exit;
  end;
  case Tree^.Nodes[Inner].Kind of
    akStringLiteral:
      begin
        Offset := PoolAddShortString(Inner, 255);
        if Failure <> ceNone then
          Exit;
        LoadPoolAddress(Offset, Inner);
      end;
    akCharacterLiteral:
      begin
        Start := PoolBegin;
        PoolByte(Tree^.Nodes[Inner].Value, Inner);
        Offset := PoolShortStringAt(Start, 1, 255, Inner);
        if Failure <> ceNone then
          Exit;
        LoadPoolAddress(Offset, Inner);
      end;
    akBinaryExpression:
      begin
        if IsStringConcatNode(Inner) then
        begin
          { Суто літеральна конкатенація: у пулі це звичайний рядок без
            байта довжини, тож беремо для неї окремий блок ShortString. }
          Offset := PoolAddShortString(Inner, 255);
          if Failure <> ceNone then
            Exit;
          LoadPoolAddress(Offset, Inner);
          Exit;
        end;
        E := Expression(Inner);
        if Failure <> ceNone then
          Exit;
        if (E.Desc < 0) or not Descs[E.Desc].ShortStr then
          Fail(ceTypeMismatch, Inner);
      end;
    akCallExpression:
      begin
        { Copy(S, Index, Count) над ShortString як значення: блок із
          тимчасової арени. Доти це працювало лише як присвоєння
          (`X := Copy(...)`), а `Tw(Copy(C.Text, ...))` у ui/src/vy_ctrl.pas:214
          відмовляв ceUnsupported. }
        if IsCopyCall(Inner) and CopySourceIsShortString(Inner) then
        begin
          EmitCopyShortStringValue(Inner);
          Exit;
        end;
        D := ByRefCallResultDesc(Inner);
        if (D < 0) or not Descs[D].ShortStr then
        begin
          Fail(ceTypeMismatch, Inner);
          Exit;
        end;
        E := Expression(Inner);
      end;
    else
      begin
        { Ім'я власного результату-ShortString (`F` у тілі function F: ShortString):
          FindSymbol уже знає його як місце за прихованим вказівником
          [rbp+16+8*ParameterCount]. ByRefCallResultDesc теж повертає опис
          результату, бо CalledRoutine знаходить поточну рутину на ім'я, тож
          без цієї перевірки операнд ішов гілкою «виклик без дужок», а
          Expression на ShortString-результаті відмовляв ceTypeMismatch.
          Стіна - wsm.kernel_hw.pas:250, WsmHwDecName := Chr(...) + WsmHwDecName. }
        if (Tree^.Nodes[Inner].Kind = akIdentifier) and
           FindSymbol(Inner, Symbol) and (not Symbol.IsConst) and
           (Symbol.Desc >= 0) and Descs[Symbol.Desc].ShortStr then
        begin
          Designator(Inner, D, Writable);
          if (Failure = ceNone) and not Descs[D].ShortStr then
            Fail(ceTypeMismatch, Inner);
          Exit;
        end;
        D := ByRefCallResultDesc(Inner);
        if (D >= 0) and Descs[D].ShortStr then
        begin
          { Виклик без дужок: результат-ShortString приходить як akIdentifier. }
          E := Expression(Inner);
          Exit;
        end;
        if Tree^.Nodes[Inner].Kind = akIdentifier then
        begin
          if not FindSymbol(Inner, Symbol) or Symbol.IsConst or
             (Symbol.Desc < 0) or not Descs[Symbol.Desc].ShortStr then
          begin
            Fail(ceTypeMismatch, Inner);
            Exit;
          end;
          Designator(Inner, D, Writable);
          if (Failure = ceNone) and not Descs[D].ShortStr then
            Fail(ceTypeMismatch, Inner);
          Exit;
        end;
        { Поле запису, елемент масиву чи розіменований вказівник: адресу
          блока дає Designator, як і для глобальної змінної. Доти ця гілка
          шукала лише ім'я (FindSymbol), тож `Rec.S + '!'` відмовляв. }
        if not IsDesignatorNode(Inner) then
        begin
          Fail(ceTypeMismatch, Inner);
          Exit;
        end;
        Designator(Inner, D, Writable);
        if (Failure = ceNone) and ((D < 0) or not Descs[D].ShortStr) then
          Fail(ceTypeMismatch, Inner);
      end;
  end;
end;

{ Конкатенація двох рядкових значень у новий блок арени.
  Семантика FPC для ShortString: довжина результату - сума довжин, обрізана
  до 255, байти копіюються в тому ж порядку. Обрізання мовчазне, як у FPC:
  перевірено на 200 + 100 знаків (FPC дає 255).
  Обидва операнди кладуться в стек ДО взяття місця в арені: EmitTempAddress
  пише в rax, і без збереження лівий операнд загубився б. }
procedure EmitConcat(Node: TAstNodeId);
var
  Left, Right: TAstNodeId;
  Offset, Clamp, Loop1, Loop1End, Loop1Full, Loop2, Loop2End, Loop2Full: LongInt;
begin
  LastStoreEnd := -1;
  Left := Tree^.Nodes[Node].FirstChild;
  Right := Tree^.Nodes[Node].LastChild;
  EmitStringOperandAddress(Left);
  if Failure <> ceNone then
    Exit;
  Emit($50);                             { push rax: лівий }
  EmitStringOperandAddress(Right);
  if Failure <> ceNone then
    Exit;
  Emit3($48, $89, $C1);                  { mov rcx, rax: правий }
  Offset := AllocTemp(256);
  if Offset < 0 then
  begin
    Fail(ceTooLarge, Node);
    Exit;
  end;
  EmitTempAddress(Offset);               { rax: блок результату }
  Emit3($48, $89, $C2);                  { mov rdx, rax: призначення }
  Emit3($49, $89, $D5);                  { mov r13, rdx: початок блока }
  Emit($5F);                             { pop rdi: лівий }
  Emit3($48, $89, $CE);                  { mov rsi, rcx: правий }
  Emit3($0F, $B6, $07);                  { movzx eax, byte [rdi]: довжина лівої }
  Emit3($49, $89, $C0);                  { mov r8, rax }
  Emit3($0F, $B6, $06);                  { movzx eax, byte [rsi]: довжина правої }
  Emit3($49, $89, $C1);                  { mov r9, rax }
  Emit3($4D, $89, $C2);                  { mov r10, r8 }
  Emit3($4D, $01, $CA);                  { add r10, r9: сума довжин }
  Emit3($49, $81, $FA);                  { cmp r10, 255 }
  EmitNumber(255, 4);
  Clamp := Jump($0F, $86);               { jbe: сума вже в межах }
  Emit2($41, $BA);                       { mov r10d, 255 }
  EmitNumber(255, 4);
  Land(Clamp);
  Emit3($44, $88, $12);                  { mov [rdx], r10b: довжина результату }
  Emit3($48, $FF, $C7);                  { inc rdi: байти лівої }
  Emit3($48, $FF, $C2);                  { inc rdx: байти результату }
  Emit3($4D, $31, $DB);                  { xor r11, r11: скільки вже записано }
  Loop1 := Size;
  Emit3($4D, $39, $C3);                  { cmp r11, r8 }
  Loop1End := Jump($0F, $83);            { jae: ліва скінчилась }
  Emit3($4D, $39, $D3);                  { cmp r11, r10 }
  Loop1Full := Jump($0F, $83);           { jae: місце в результаті скінчилось }
  Emit2($8A, $07);                       { mov al, [rdi] }
  Emit2($88, $02);                       { mov [rdx], al }
  Emit3($48, $FF, $C7);                  { inc rdi }
  Emit3($48, $FF, $C2);                  { inc rdx }
  Emit3($49, $FF, $C3);                  { inc r11 }
  JumpBack($E9, 0, Loop1);
  Land(Loop1End);
  Land(Loop1Full);
  Emit3($48, $FF, $C6);                  { inc rsi: байти правої }
  Emit3($4D, $31, $E4);                  { xor r12, r12 }
  Loop2 := Size;
  Emit3($4D, $39, $CC);                  { cmp r12, r9 }
  Loop2End := Jump($0F, $83);            { jae: права скінчилась }
  Emit3($4D, $39, $D3);                  { cmp r11, r10 }
  Loop2Full := Jump($0F, $83);           { jae: місце скінчилось }
  Emit2($8A, $06);                       { mov al, [rsi] }
  Emit2($88, $02);                       { mov [rdx], al }
  Emit3($48, $FF, $C6);                  { inc rsi }
  Emit3($48, $FF, $C2);                  { inc rdx }
  Emit3($49, $FF, $C3);                  { inc r11 }
  Emit3($49, $FF, $C4);                  { inc r12 }
  JumpBack($E9, 0, Loop2);
  Land(Loop2End);
  Land(Loop2Full);
  Emit3($4C, $89, $E8);                  { mov rax, r13: адреса блока }
end;

{ rax: блок-джерело ShortString, rcx: місце призначення. Копіюємо з
  обрізанням до місткості призначення - так FPC робить при присвоєнні
  рядка вужчій змінній (перевірено: 255 знаків у string[10] дають 10). }
procedure EmitShortStringCopyToDest(Capacity: LongInt);
var
  Ok, Loop, LoopEnd: LongInt;
begin
  LastStoreEnd := -1;
  Emit3($48, $89, $C6);                  { mov rsi, rax: джерело }
  Emit3($48, $89, $CF);                  { mov rdi, rcx: призначення }
  Emit3($0F, $B6, $16);                  { movzx edx, byte [rsi] }
  Emit3($48, $81, $FA);                  { cmp rdx, місткість }
  EmitNumber(Capacity, 4);
  Ok := Jump($0F, $86);                  { jbe: довжина вже в межах }
  Emit($BA);                             { mov edx, місткість }
  EmitNumber(Capacity, 4);
  Land(Ok);
  Emit2($88, $17);                       { mov [rdi], dl: довжина }
  Emit3($48, $FF, $C6);                  { inc rsi }
  Emit3($48, $FF, $C7);                  { inc rdi }
  Emit3($4D, $31, $C0);                  { xor r8, r8 }
  Loop := Size;
  Emit3($49, $39, $D0);                  { cmp r8, rdx }
  LoopEnd := Jump($0F, $83);             { jae }
  Emit2($8A, $06);                       { mov al, [rsi] }
  Emit2($88, $07);                       { mov [rdi], al }
  Emit3($48, $FF, $C6);                  { inc rsi }
  Emit3($48, $FF, $C7);                  { inc rdi }
  Emit3($49, $FF, $C0);                  { inc r8 }
  JumpBack($E9, 0, Loop);
  Land(LoopEnd);
end;

{ rax: вказівник на дані AnsiString (довжина в заголовку, [rax-8]),
  rcx: адреса призначення ShortString. Копіюємо з обрізанням до місткості
  призначення - так FPC робить при присвоєнні довгого рядка вужчій змінній. }
procedure EmitAnsiToShortStringDest(Capacity: LongInt);
var
  Ok, Loop, LoopEnd: LongInt;
begin
  LastStoreEnd := -1;
  Emit3($48, $89, $C6);                  { mov rsi, rax: джерело }
  Emit3($48, $89, $CF);                  { mov rdi, rcx: призначення }
  Emit4($48, $8B, $56, $F8);             { mov rdx, [rsi-8]: довжина }
  Emit3($48, $81, $FA);                  { cmp rdx, місткість }
  EmitNumber(Capacity, 4);
  Ok := Jump($0F, $86);                  { jbe: довжина вже в межах }
  Emit($BA);                             { mov edx, місткість }
  EmitNumber(Capacity, 4);
  Land(Ok);
  Emit2($88, $17);                       { mov [rdi], dl: довжина }
  Emit3($48, $FF, $C7);                  { inc rdi: байти призначення }
  Emit3($4D, $31, $C0);                  { xor r8, r8 }
  Loop := Size;
  Emit3($49, $39, $D0);                  { cmp r8, rdx }
  LoopEnd := Jump($0F, $83);             { jae }
  Emit2($8A, $06);                       { mov al, [rsi] }
  Emit2($88, $07);                       { mov [rdi], al }
  Emit3($48, $FF, $C6);                  { inc rsi }
  Emit3($48, $FF, $C7);                  { inc rdi }
  Emit3($49, $FF, $C0);                  { inc r8 }
  JumpBack($E9, 0, Loop);
  Land(LoopEnd);
end;

{ Порівняння рядків: `S = T`, `S <> 'abcd'`, `'ab' < 'ac'`.

  До цього місця Кісточка відмовляла ceTypeMismatch: літерал - це адреса з
  пулу (PChar), змінна - адреса блока ShortString, тож `=` порівнював би
  вказівники, а не байти. Тому порівняння рядків має власний шлях: обидва
  операнди зводяться до адреси ShortString-блока (довжина в [0]) і
  порівнюються побайтово з довжиною, як у FPC.

  Охоплено рівно те, що вже є місцем у підмножині: рядковий літерал
  (зокрема `'ab' + 'cd'`), змінна, параметр і глобальна ShortString.
  Вираз, результатом якого є рядок (виклик, `Copy`), лишається відмовою:
  для нього потрібен буфер, а не адреса місця. }
function IsStringOperand(Node: TAstNodeId): Boolean;
var
  D: LongInt;
begin
  IsStringOperand := False;
  while (Node >= 0) and (Tree^.Nodes[Node].Kind = akExpression) do
    Node := Tree^.Nodes[Node].LastChild;
  if Node < 0 then
    Exit;
  if (Tree^.Nodes[Node].Kind = akStringLiteral) or
     (Tree^.Nodes[Node].Kind = akCharacterLiteral) or
     ((Tree^.Nodes[Node].Kind = akBinaryExpression) and
      IsStringConcatNode(Node)) then
  begin
    IsStringOperand := True;
    Exit;
  end;
  { Десигнатор будь-якого вигляду: поле запису, елемент масиву,
    розіменований вказівник. Опис беремо без емісії коду, як у
    AnsiOperandDesc. Доти тут зналося лише голе ім'я, тож порівняння
    `Rec.S <> 'текст'` (ShortString-поле) не потрапляло в StringCompare і
    відмовляло ceTypeMismatch, хоч `S := Rec.S` і `Length(Rec.S)`
    працювали. }
  { Copy(ShortString, ...) як значення: блок ShortString[255] в арені.
    Без цієї гілки порівняння `Copy(S, 2, 2) <> 'bc'` не потрапляло в
    StringCompare і відмовляло ceTypeMismatch. }
  if IsCopyCall(Node) and CopySourceIsShortString(Node) then
  begin
    IsStringOperand := True;
    Exit;
  end;
  if IsDesignatorNode(Node) then
  begin
    D := AnsiOperandDesc(Node);
    IsStringOperand := (D >= 0) and Descs[D].ShortStr;
  end;
end;

{ Адреса ShortString-блока операнда в rax. False - операнд не рядковий
  (тоді нічого не емітовано, і виклик відмовляє). }
function EmitStringOperand(Node: TAstNodeId): Boolean;
var
  Inner: TAstNodeId;
  Offset, D: LongInt;
  Writable: Boolean;
begin
  D := -1;
  EmitStringOperand := False;
  Inner := Node;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  if Inner < 0 then
    Exit;
  if (Tree^.Nodes[Inner].Kind = akStringLiteral) or
     (Tree^.Nodes[Inner].Kind = akCharacterLiteral) or
     ((Tree^.Nodes[Inner].Kind = akBinaryExpression) and
      IsStringConcatNode(Inner)) then
  begin
    { Літерал у порівнянні - це стала ShortString[255]: довжину беремо з
      [0], тож місткість не впливає на результат, лише на розмір сталої. }
    Offset := PoolAddShortString(Inner, 255);
    if Failure <> ceNone then
      Exit;
    LoadPoolAddress(Offset, Inner);
    EmitStringOperand := Failure = ceNone;
    Exit;
  end;
  { Copy(ShortString, ...): адресу блока-результату дає
    EmitCopyShortStringValue. }
  if IsCopyCall(Inner) and CopySourceIsShortString(Inner) then
  begin
    EmitCopyShortStringValue(Inner);
    EmitStringOperand := Failure = ceNone;
    Exit;
  end;
  if not IsDesignatorNode(Inner) then
    Exit;
  Designator(Inner, D, Writable);
  if Failure <> ceNone then
    Exit;
  EmitStringOperand := (D >= 0) and Descs[D].ShortStr;
end;

{ Операнд H+-конкатенації: AnsiString-значення, символ або ShortString-значення. }
function IsAnsiConcatOperand(Node: TAstNodeId): Boolean;
begin
  IsAnsiConcatOperand := IsAnsiOperand(Node) or IsCharOperandNode(Node) or
    IsShortStringValue(Node);
end;

{ Справжнє значення AnsiString: опис >= 0 і IsAnsiDesc. Літерал (-2) сюди не
  входить: у режимі без H+ його тип - ShortString, і саме тому пари
  ShortString+ShortString там лишаються ShortString. }
function IsAnsiStringValue(Node: TAstNodeId): Boolean;
var
  D: LongInt;
begin
  D := AnsiOperandDesc(Node);
  IsAnsiStringValue := (D >= 0) and IsAnsiDesc(D);
end;

{ Чи дає `+` AnsiString. У режимі H+ - хоч один операнд AnsiString (літерал
  там теж AnsiString) або обидва Char; пари ShortString+Char і
  ShortString+ShortString лишаються ShortString.

  У режимі без H+ (як у wsm.vmx.pas із директивою mode objfpc) FPC 3.2.2 дає
  AnsiString лише тоді, коли хоч один операнд - справжнє значення AnsiString
  (змінна, параметр, поле, результат функції, AnsiString(P)); літерал і Char
  там ShortString, тож `'a' + 'b'` і `C + C` лишаються ShortString. Правило
  звірено з FPC через перевантаження const ShortString/AnsiString. }
function IsAnsiConcatPair(Left, Right: TAstNodeId): Boolean;
begin
  if not (IsAnsiConcatOperand(Left) and IsAnsiConcatOperand(Right)) then
    Exit(False);
  if ModuleLongStrings then
    IsAnsiConcatPair := IsAnsiOperand(Left) or IsAnsiOperand(Right) or
      (IsCharOperandNode(Left) and IsCharOperandNode(Right))
  else
    IsAnsiConcatPair := IsAnsiStringValue(Left) or IsAnsiStringValue(Right);
end;

{ Опис операнда без емісії коду: -2 - рядковий літерал, >= 0 - дескриптор
  місця або результату функції, -1 - ні те, ні те.

  Тип тут будь-який, не лише AnsiString: `Items[I]` - масив рядків, а
  `Numbers[I]` - масив цілих, і обидва мусять дійти сюди, щоб той, хто
  вибирає шлях, звірив опис із IsAnsiDesc. Хто забуде - відправить цілий
  елемент масиву в байтове порівняння (так і сталося на першій спробі:
  `Numbers[0] = Numbers[1]` відмовив).

  Місце розбирається рекурсією по вузлах, а не через Designator: той одразу
  пише адресу в rax, а тут рішення ще не ухвалене й кодоблок мусить
  лишитися незмінним.

  Елемент масиву, поле запису й розіменований вказівник тут обов'язкові:
  без них `Items[I] = Value` у kistochka_kernel_report.pas не потрапляло в
  байтове порівняння й доходило до запобіжника в Binary - ceTypeMismatch,
  хоч FPC приймає.

  Результат функції тут обов'язковий теж: без нього `Pick = S` не потрапляв
  у байтове порівняння й доходив до `cmp` над двома адресами - тихо "різні"
  для однакових рядків. Це знайшов незалежний розгляд коду, і саме цей
  випадок тепер покритий фікстурою kernel_ansistring_compare_forms. }

function AnsiOperandDesc(Node: TAstNodeId): LongInt;
var
  Symbol: TSymbol;
  Callee, Routine, D, I, Offset, Length: LongInt;
  Child: TAstNodeId;
begin
  AnsiOperandDesc := -1;
  while (Node >= 0) and (Tree^.Nodes[Node].Kind = akExpression) do
    Node := Tree^.Nodes[Node].LastChild;
  if Node < 0 then
    Exit;
  if (Tree^.Nodes[Node].Kind = akStringLiteral) or
     (Tree^.Nodes[Node].Kind = akCharacterLiteral) then
    Exit(-2);
  { Конкатенація з AnsiString - теж значення AnsiString: інакше `S + T = U`
    і три доданки не потрапляли б у рядковий шлях. Пари, що в FPC дають
    ShortString (ShortString+Char, ShortString+ShortString, а в H- ще й
    літерал+літерал), лишаються поза цим шляхом. }
  if (Tree^.Nodes[Node].Kind = akBinaryExpression) and
     (Tree^.Nodes[Node].OperatorCode = Ord(tkPlus)) and
     IsAnsiConcatPair(Tree^.Nodes[Node].FirstChild,
       Tree^.Nodes[Node].LastChild) then
    Exit(AnsiStringDesc(Node));
  case Tree^.Nodes[Node].Kind of
    akIndexExpression:
      begin
        { Та сама хода, що в StepIndex: S[i] дає Char, P[i] - ціль
          вказівника, A[i] - елемент масиву. }
        D := AnsiOperandDesc(Tree^.Nodes[Node].FirstChild);
        Child := NextOf(Tree^.Nodes[Node].FirstChild);
        while (D >= 0) and (Child >= 0) do
        begin
          if IsAnsiDesc(D) then
            D := Ord(ttChar)
          else if IsPointerDesc(D) and (Descs[D].Target >= 0) then
            D := Descs[D].Target
          else if Descs[D].Kind = dkArray then
            D := Descs[D].Elem
          else
            D := -1;
          Child := NextOf(Child);
        end;
        Exit(D);
      end;
    akFieldExpression:
      begin
        if QualifiedGlobal(Node, Symbol) then
          Exit(Symbol.Desc);
        D := AnsiOperandDesc(Tree^.Nodes[Node].FirstChild);
        if (D >= 0) and (Descs[D].Kind = dkRecord) then
        begin
          NameSpan(Tree^.Nodes[Node].LastChild, Offset, Length);
          for I := Descs[D].FirstField to
            Descs[D].FirstField + Descs[D].FieldCount - 1 do
            if SameName(Fields[I].NameOffset, Fields[I].NameLength,
              Offset, Length) then
              Exit(Fields[I].Desc);
        end;
        Exit;
      end;
    akDereferenceExpression:
      begin
        D := AnsiOperandDesc(Tree^.Nodes[Node].FirstChild);
        if (D >= 0) and IsPointerDesc(D) then
          Exit(Descs[D].Target);
        Exit;
      end;
  end;
  FillChar(Symbol, SizeOf(Symbol), 0);
  if Tree^.Nodes[Node].Kind = akIdentifier then
  begin
    if FindSymbol(Node, Symbol) then
    begin
      if not Symbol.IsConst then
        AnsiOperandDesc := Symbol.Desc;
      Exit;
    end;
    Callee := Node;
  end
  else if Tree^.Nodes[Node].Kind = akCallExpression then
    Callee := Tree^.Nodes[Node].FirstChild
  else
    Exit;
  { AnsiString(P) - значення AnsiString: без цього `AnsiString(P) = 'x'`
    і `AnsiString(P) + 'y'` не потрапляли б у рядковий шлях. }
  if IsAnsiCastName(Callee) then
    Exit(AnsiStringDesc(Node));
  { Copy(...) у режимі H+ - теж значення AnsiString: без цього
    `Copy(S, 1, 3) = 'abc'` не потрапляв у байтове порівняння й доходив до
    запобіжника в Binary - ceTypeMismatch, хоч FPC приймає. }
  if BuiltinNameIs(Callee, 'copy') then
  begin
    Child := Tree^.Nodes[Callee].NextSibling;
    if Child >= 0 then
    begin
      D := AnsiOperandDesc(Child);
      if (D = -2) or IsAnsiDesc(D) then
        Exit(AnsiStringDesc(Node));
    end;
    Exit;
  end;
  { StringOfChar(C, N) - значення AnsiString (блок із купи SetLength). }
  if BuiltinNameIs(Callee, 'stringofchar') then
    Exit(AnsiStringDesc(Node));
  { Ім'я функції без дужок або виклик: беремо опис результату.
    AnsiString повертається прихованим параметром (ResultByRef=True), але
    лишається AnsiString-операндом. Без цієї гілки ланцюг
    `ShortString-поле + літерал + Char + AnsiString-функція` губив
    рядковий шлях на останньому доданку й доходив до Binary як вказівник.
    Запис і ShortString не класифікуємо тут: для них залишаються власні
    правила ResultByRef/Designator. }
  Routine := CalledRoutine(Callee);
  if Routine >= 0 then
  begin
    if (Routines[Routine].ResultDesc >= 0) and
       IsAnsiDesc(Routines[Routine].ResultDesc) then
      AnsiOperandDesc := Routines[Routine].ResultDesc
    else if not Routines[Routine].ResultByRef then
      AnsiOperandDesc := Routines[Routine].ResultDesc;
  end;
end;

function IsAnsiOperand(Node: TAstNodeId): Boolean;
var
  D: LongInt;
begin
  D := AnsiOperandDesc(Node);
  IsAnsiOperand := (D = -2) or IsAnsiDesc(D);
end;

{ Вказівник на дані AnsiString-операнда в rax. nil замінюємо сталою
  порожнього рядка: у FPC порожній і nil - те саме, а читати [nil-8] не
  можна. False - операнд не AnsiString (нічого не емітовано). }
function EmitAnsiOperand(Node: TAstNodeId): Boolean;
const
  { Блок результату Copy: той самий, що в конкатенації - заголовок 24
    байти, дані й термінатор. Довше за 231 байт обрізаємо. }
  AnsiCopyBlock = 256;
  AnsiCopyDataMax = AnsiCopyBlock - 25;
var
  Inner: TAstNodeId;
  Offset: LongInt;
  E: TExpr;
  NotNil: LongInt;
  Callee, Source, IndexNode, CountNode: TAstNodeId;
  D, ClampIndex, ClampCount, ClampMax, Beyond, NoneCount, Done: LongInt;
begin
  EmitAnsiOperand := False;
  Inner := Node;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  if Inner < 0 then
    Exit;
  if (Tree^.Nodes[Inner].Kind = akStringLiteral) or
     (Tree^.Nodes[Inner].Kind = akCharacterLiteral) then
  begin
    Offset := PoolAddAnsiString(Inner);
    if Failure <> ceNone then
      Exit;
    LoadPoolAddress(Offset, Inner);
    EmitAnsiOperand := Failure = ceNone;
    Exit;
  end;
  { Copy(S, Index, Count) у режимі H+: FPC дає НОВИЙ рядок, а не вікно в
    старий, тож копіюємо байти в блок із тим самим заголовком, що в
    конканації: кодова сторінка, розмір елемента, лічильник посилань -1
    (статичний блок) і 64-бітна довжина. Результат - вказівник на дані в
    rax, як у літерала з пулу, тож присвоєння AnsiString лишається одним
    записом восьми байтів.

    Окремий блок на кожен Copy тут безпечний, на відміну від ShortString:
    результат не пишеться в місце призначення, а береться з арени, тож два
    Copy в одному виразі не залежать один від одного.

    Семантика - як у FPC: Index < 1 зводиться до 1, Count <= 0 або
    Index > Length(S) дають порожній рядок, Count обрізається до
    Length(S) - Index + 1, а без Count копіюється все до кінця рядка. }
  if (Tree^.Nodes[Inner].Kind = akCallExpression) and
     (Tree^.Nodes[Inner].FirstChild >= 0) and
     BuiltinNameIs(Tree^.Nodes[Inner].FirstChild, 'copy') then
  begin
    EmitAnsiOperand := False;
    Callee := Tree^.Nodes[Inner].FirstChild;
    Source := Tree^.Nodes[Callee].NextSibling;
    IndexNode := -1;
    CountNode := -1;
    if Source >= 0 then
      IndexNode := Tree^.Nodes[Source].NextSibling;
    if IndexNode >= 0 then
      CountNode := Tree^.Nodes[IndexNode].NextSibling;
    if (IndexNode < 0) or
       ((CountNode >= 0) and (Tree^.Nodes[CountNode].NextSibling >= 0)) then
    begin
      Fail(ceTypeMismatch, Inner);
      Exit;
    end;
    { Джерело мусить бути AnsiString: інакше це ShortString, і його Copy
      лишається на шляху призначення. }
    D := AnsiOperandDesc(Source);
    if (D <> -2) and not IsAnsiDesc(D) then
      Exit;
    if not EmitAnsiOperand(Source) then
      Exit;
    Emit($50);                             { push rax: джерело }
    E := Expression(IndexNode);
    if Failure <> ceNone then
      Exit;
    if not ClassIsInt(E.Cls) then
    begin
      Fail(ceTypeMismatch, IndexNode);
      Exit;
    end;
    Emit($50);                             { push rax: Index }
    if CountNode >= 0 then
    begin
      E := Expression(CountNode);
      if Failure <> ceNone then
        Exit;
      if not ClassIsInt(E.Cls) then
      begin
        Fail(ceTypeMismatch, CountNode);
        Exit;
      end;
      Emit3($48, $89, $C2);                { mov rdx, rax: Count }
    end;
    Emit($59);                             { pop rcx: Index }
    Emit($5E);                             { pop rsi: джерело }
    Emit4($4C, $8B, $46, $F8);             { mov r8, [rsi-8]: Length(S) }
    Emit4($48, $83, $F9, $01);             { cmp rcx, 1 }
    ClampIndex := Jump($0F, $8D);          { jge: Index уже >= 1 }
    Emit($B9); EmitNumber(1, 4);           { mov ecx, 1 }
    Land(ClampIndex);
    Emit3($4D, $89, $C1);                  { mov r9, r8 }
    Emit3($49, $29, $C9);                  { sub r9, rcx }
    Emit3($49, $FF, $C1);                  { inc r9: Length - Index + 1 }
    Beyond := Jump($0F, $8E);              { jle: за кінцем рядка }
    if CountNode >= 0 then
    begin
      Emit3($4C, $39, $CA);                { cmp rdx, r9 }
      ClampCount := Jump($0F, $8E);        { jle: Count менший за лишок }
      Emit3($4C, $89, $CA);                { mov rdx, r9 }
      Land(ClampCount);
    end
    else
      Emit3($4C, $89, $CA);                { mov rdx, r9: все до кінця }
    Emit3($48, $81, $FA);                  { cmp rdx, межа блока }
    EmitNumber(AnsiCopyDataMax, 4);
    ClampMax := Jump($0F, $8E);            { jle: уже вміщується }
    Emit($BA);                             { mov edx, межа блока }
    EmitNumber(AnsiCopyDataMax, 4);
    Land(ClampMax);
    Emit3($48, $85, $D2);                  { test rdx, rdx }
    NoneCount := Jump($0F, $8E);           { jle: Count <= 0 }
    Offset := AllocTemp(AnsiCopyBlock);
    if Offset < 0 then
    begin
      Fail(ceTooLarge, Inner);
      Exit;
    end;
    EmitTempAddress(Offset);               { rax: заголовок блока }
    Emit3($48, $C7, $00);                  { mov qword [rax], 0 }
    EmitNumber(0, 4);
    Emit4($C6, $40, $02, $01);             { mov byte [rax+2], 1: розмір елемента }
    Emit4($48, $C7, $40, $08);             { mov qword [rax+8], -1: посилань -1 }
    EmitNumber($FFFFFFFF, 4);
    Emit4($48, $89, $50, $10);             { mov [rax+16], rdx: довжина }
    Emit4($48, $8D, $78, $18);             { lea rdi, [rax+24]: дані }
    Emit4($48, $8D, $74, $0E);             { lea rsi, [rsi+rcx] }
    Emit($FF);                             { disp8 -1: байт Index, з одиниці }
    Emit3($48, $89, $D1);                  { mov rcx, rdx }
    Emit2($F3, $A4);                       { rep movsb }
    Emit4($48, $8D, $40, $18);             { lea rax, [rax+24]: дані результату }
    Done := Jump($E9, 0);
    Land(Beyond);
    Land(NoneCount);
    Offset := AnsiEmptyOffset(Inner);
    if Failure = ceNone then
      LoadPoolAddress(Offset, Inner);
    Land(Done);
    EmitAnsiOperand := Failure = ceNone;
    Exit;
  end;
  { Місце або результат функції: Expression уже лишає в rax значення -
    адресу даних AnsiString. }
  E := Expression(Inner);
  if Failure <> ceNone then
    Exit;
  if (E.Cls <> ecP) or (E.Desc < 0) or not IsAnsiDesc(E.Desc) then
    Exit;
  Emit3($48, $85, $C0);                  { test rax, rax }
  NotNil := Jump($0F, $85);              { jne NotNil }
  Offset := AnsiEmptyOffset(Inner);
  if Failure = ceNone then
    LoadPoolAddress(Offset, Inner);
  Land(NotNil);
  EmitAnsiOperand := Failure = ceNone;
end;

{ Pos(Sub, S): номер першого входження Sub у S (з 1), 0 - не знайдено.
  Обидва операнди - AnsiString-значення (літерал, змінна, вираз): вказівник
  на дані дає EmitAnsiOperand, довжину - заголовок [ptr-8]. Порожній Sub
  дає 0 (так у FPC 3.2.2), Sub довший за S - 0.
  Стіна: ui/src/vy_faily_view.pas:370 `Pos(#0, Data)`. }
function PosExpr(Node, Callee: TAstNodeId): TExpr;
var
  Sub, Str: TAstNodeId;
  Loop, Inner, NextI, Done, Empty, NotFit, Finish, Finish2, Finish3: LongInt;
begin
  PosExpr := ExprOfType(ttLongInt);
  PosExpr.IsConst := False;
  Sub := Tree^.Nodes[Callee].NextSibling;
  Str := -1;
  if Sub >= 0 then
    Str := Tree^.Nodes[Sub].NextSibling;
  if (Sub < 0) or (Str < 0) or (Tree^.Nodes[Str].NextSibling >= 0) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  if not EmitAnsiOperand(Sub) then
  begin
    Fail(ceTypeMismatch, Sub);
    Exit;
  end;
  Emit($50);                             { push rax: Sub }
  if not EmitAnsiOperand(Str) then
  begin
    Fail(ceTypeMismatch, Str);
    Exit;
  end;
  Emit3($48, $89, $C6);                  { mov rsi, rax: S }
  Emit($58);                             { pop rax: Sub }
  Emit4($48, $8B, $48, $F8);             { mov rcx, [rax-8]: Length(Sub) }
  Emit4($48, $8B, $56, $F8);             { mov rdx, [rsi-8]: Length(S) }
  Emit3($48, $89, $C7);                  { mov rdi, rax: Sub }
  Emit3($48, $85, $C9);                  { test rcx, rcx }
  Empty := Jump($0F, $84);               { jz Empty: порожній Sub -> 0 }
  Emit3($49, $89, $D3);                  { mov r11, rdx }
  Emit3($49, $29, $CB);                  { sub r11, rcx: межа i }
  Emit3($4D, $85, $DB);                  { test r11, r11 }
  NotFit := Jump($0F, $88);              { js NotFit: Sub довший за S }
  Emit3($45, $31, $C0);                  { xor r8d, r8d: i }
  Loop := Size;
  Emit3($4D, $39, $D8);                  { cmp r8, r11 }
  NextI := Jump($0F, $87);               { ja NextI: кінець -> 0 }
  Emit3($4C, $89, $C2);                  { mov rdx, r8 }
  Emit3($48, $01, $F2);                  { add rdx, rsi: p = S + i }
  Emit3($45, $31, $C9);                  { xor r9d, r9d: j }
  Inner := Size;
  Emit4($46, $0F, $B6, $14); Emit($0A);  { movzx r10d, byte [rdx+r9] }
  Emit4($42, $0F, $B6, $04); Emit($0F);  { movzx eax, byte [rdi+r9] }
  Emit3($41, $39, $C2);                  { cmp r10d, eax }
  Done := Jump($0F, $85);                { jne Done: не збіглось }
  Emit3($49, $FF, $C1);                  { inc r9 }
  Emit3($49, $39, $C9);                  { cmp r9, rcx }
  JumpBack($0F, $82, Inner);             { jb Inner }
  Emit4($49, $8D, $40, 1);               { lea rax, [r8+1]: знайдено }
  Finish := Jump($E9, 0);
  Land(Done);
  Emit3($49, $FF, $C0);                  { inc r8 }
  JumpBack($E9, 0, Loop);
  Land(NextI);
  Emit2($31, $C0);                       { xor eax, eax: не знайдено }
  Finish2 := Jump($E9, 0);
  Land(NotFit);
  Emit2($31, $C0);                       { xor eax, eax: Sub довший }
  Finish3 := Jump($E9, 0);
  Land(Empty);
  Emit2($31, $C0);                       { xor eax, eax: порожній Sub -> 0,
                                           як у FPC 3.2.2 }
  Land(Finish);
  Land(Finish2);
  Land(Finish3);
end;

function EnsureHeapArena(Node: TAstNodeId): Boolean; forward;

{ StringOfChar(C, N): рядок із N однакових символів C. Блок береться з
  купи SetLength (заголовок 24 байти, лічильник посилань 1, довжина, дані
  й нуль), дані заливаються `rep stosb`. Від'ємне N дає порожній рядок.
  Стіна: ui/src/vy_faily_view.pas:492 `StringOfChar(' ', Gap)`. }
function StringOfCharExpr(Node, Callee: TAstNodeId): TExpr;
var
  CharArg, CountArg: TAstNodeId;
  E: TExpr;
  NotNeg, Overflow, Finish: LongInt;
begin
  StringOfCharExpr := ExprOfDesc(AnsiStringDesc(Node));
  StringOfCharExpr.IsConst := False;
  CharArg := Tree^.Nodes[Callee].NextSibling;
  CountArg := -1;
  if CharArg >= 0 then
    CountArg := Tree^.Nodes[CharArg].NextSibling;
  if (CharArg < 0) or (CountArg < 0) or
     (Tree^.Nodes[CountArg].NextSibling >= 0) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  if not EnsureHeapArena(Node) then
    Exit;
  E := Expression(CharArg);
  if Failure <> ceNone then
    Exit;
  if E.Cls <> ecC then
  begin
    Fail(ceTypeMismatch, CharArg);
    Exit;
  end;
  Emit($50);                             { push rax: символ }
  E := Expression(CountArg);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(E.Cls) then
  begin
    Fail(ceTypeMismatch, CountArg);
    Exit;
  end;
  ExtendRaxTo(E.TypeId);
  Emit3($48, $89, $C6);                  { mov rsi, rax: N }
  Emit3($48, $85, $F6);                  { test rsi, rsi }
  NotNeg := Jump($0F, $89);              { jns: N >= 0 }
  Emit3($48, $31, $F6);                  { xor rsi, rsi: від'ємне -> 0 }
  Land(NotNeg);
  Emit3($48, $89, $F2);                  { mov rdx, rsi }
  Emit4($48, $83, $C2, 25);              { add rdx, 25: 24 + довжина + нуль }
  Emit4($48, $83, $C2, 7);               { add rdx, 7 }
  Emit4($48, $83, $E2, $F8);             { and rdx, -8 }
  EmitLoad(ttInt64, plGlobal, HeapUsedSlot, 0);  { rax := зайнято }
  Emit3($49, $89, $C0);                  { mov r8, rax }
  Emit3($49, $89, $D1);                  { mov r9, rdx }
  Emit3($4D, $01, $C1);                  { add r9, r8 }
  Emit3($49, $81, $F9);                  { cmp r9, imm32 }
  EmitNumber(KISTOCHKA_HEAP_ARENA, 4);
  Overflow := Jump($0F, $87);            { ja: купа скінчилась }
  Emit3($4D, $89, $8F);                  { mov [r15+HeapUsedSlot], r9 }
  EmitNumber(LongWord(HeapUsedSlot), 4);
  EmitAddress(plGlobal, HeapArenaDisp, 0);  { lea rax, [r15+база] }
  Emit3($4C, $01, $C0);                  { add rax, r8: заголовок }
  Emit3($48, $C7, $00);                  { mov qword [rax], 0 }
  EmitNumber(0, 4);
  Emit4($C6, $40, $02, 1);               { mov byte [rax+2], 1 }
  Emit4($48, $C7, $40, $08);             { mov qword [rax+8], 1 }
  EmitNumber(1, 4);
  Emit4($48, $89, $70, $10);             { mov [rax+16], rsi: довжина }
  Emit4($48, $8D, $78, $18);             { lea rdi, [rax+24]: дані }
  Emit3($48, $89, $FA);                  { mov rdx, rdi: запам'ятати дані }
  Emit($58);                             { pop rax: символ }
  Emit3($48, $89, $F1);                  { mov rcx, rsi: скільки }
  Emit2($F3, $AA);                       { rep stosb }
  Emit3($C6, $07, 0);                    { mov byte [rdi], 0: термінатор }
  Emit3($48, $89, $D0);                  { mov rax, rdx: дані }
  Finish := Jump($E9, 0);
  Land(Overflow);
  Emit($B8);                             { mov eax, 1 }
  EmitNumber(1, 4);
  EmitExit;
  Land(Finish);
end;

{ Порівняння двох AnsiString-операндів: та сама семантика, що в FPC - спершу
  спільний префікс побайтово (беззнаково), потім довжина. Довжини лежать у
  заголовку ([rax-8]), байти - за вказівником, тож зсуви на одиницю менші,
  ніж у ShortString, а довжини - 64-бітні. }
function AnsiStringCompare(Node: TAstNodeId; Op: LongInt): TExpr;
var
  Left, Right: TAstNodeId;
  Loop, LoopDone, Differ, SkipNeg, JePos, JaPos: LongInt;
begin
  AnsiStringCompare := ExprOfType(ttBoolean);
  AnsiStringCompare.IsConst := False;
  Left := Tree^.Nodes[Node].FirstChild;
  Right := Tree^.Nodes[Node].LastChild;

  if not EmitAnsiOperand(Left) then
  begin
    Fail(ceTypeMismatch, Left);
    Exit;
  end;
  Emit($50);                             { push rax - ліве }
  if not EmitAnsiOperand(Right) then
  begin
    Fail(ceTypeMismatch, Right);
    Exit;
  end;
  Emit3($48, $89, $C6);                  { mov rsi, rax - праве }
  Emit($58);                             { pop rax - ліве }

  Emit4($48, $8B, $48, $F8);             { mov rcx, [rax-8] - довжина ліворуч }
  Emit4($48, $8B, $56, $F8);             { mov rdx, [rsi-8] - праворуч }
  Emit3($49, $89, $C8);                  { mov r8, rcx }
  Emit3($48, $39, $D1);                  { cmp rcx, rdx }
  Emit4($4C, $0F, $4F, $C2);             { cmovg r8, rdx - r8 = min }
  Emit3($45, $31, $C9);                  { xor r9d, r9d - індекс }
  Emit3($45, $31, $DB);                  { xor r11d, r11d - результат }

  Loop := Size;
  Emit3($4D, $39, $C1);                  { cmp r9, r8 }
  LoopDone := Jump($0F, $83);            { jae LoopDone }
  Emit4($46, $0F, $B6, $14);             { movzx r10d, byte [rax+r9] }
  Emit($08);
  Emit4($42, $0F, $B6, $3C);             { movzx edi, byte [rsi+r9] }
  Emit($0E);
  Emit3($41, $39, $FA);                  { cmp r10d, edi }
  Differ := Jump($0F, $85);              { jne Differ }
  Emit3($49, $FF, $C1);                  { inc r9 }
  JumpBack($E9, 0, Loop);

  Land(Differ);
  Emit4($41, $BB, $01, $00);             { mov r11d, 1 }
  Emit2($00, $00);
  JePos := Jump($0F, $83);               { jae SkipNeg - ліве більше }
  Emit4($41, $BB, $FF, $FF);             { mov r11d, -1 }
  Emit2($FF, $FF);
  Land(JePos);
  SkipNeg := Jump($E9, 0);               { jmp Finish }

  Land(LoopDone);
  Emit3($48, $39, $D1);                  { cmp rcx, rdx }
  JePos := Jump($0F, $84);               { je Finish - рівні }
  Emit4($41, $BB, $01, $00);             { mov r11d, 1 }
  Emit2($00, $00);
  JaPos := Jump($0F, $87);               { ja Finish - ліве довше }
  Emit4($41, $BB, $FF, $FF);             { mov r11d, -1 }
  Emit2($FF, $FF);
  Land(JePos);
  Land(JaPos);
  Land(SkipNeg);

  Emit4($41, $83, $FB, $00);             { cmp r11d, 0 }
  Emit3($0F, ComparisonCode(Op, False), $C0);
  Emit3($0F, $B6, $C0);                  { movzx eax, al }
end;

{ Порівняння двох рядкових операндів: -1, 0 або 1 у r11d, далі один setcc.

  Порядок як у FPC: спершу спільний префікс побайтово (беззнаково), і лише
  якщо він збігся - за довжиною. Тому 'ab' < 'abc' і 'ab' = 'ab', хоч
  блоки в пам'яті різні. Регістри: rax/rsi - адреси, ecx/edx - довжини,
  r8 - min, r9 - індекс, r10 - байт лівого, edi - байт правого,
  r11d - результат. }
function StringCompare(Node: TAstNodeId; Op: LongInt): TExpr;
var
  Left, Right: TAstNodeId;
  Loop, LoopDone, Differ, SkipNeg, JePos, JaPos: LongInt;
begin
  StringCompare := ExprOfType(ttBoolean);
  StringCompare.IsConst := False;
  Left := Tree^.Nodes[Node].FirstChild;
  Right := Tree^.Nodes[Node].LastChild;

  if not EmitStringOperand(Left) then
  begin
    Fail(ceTypeMismatch, Left);
    Exit;
  end;
  Emit($50);                             { push rax - адреса лівого }
  if not EmitStringOperand(Right) then
  begin
    Fail(ceTypeMismatch, Right);
    Exit;
  end;
  Emit3($48, $89, $C6);                  { mov rsi, rax - праве }
  Emit($58);                             { pop rax - ліве }

  Emit3($0F, $B6, $08);                  { movzx ecx, byte [rax] }
  Emit3($0F, $B6, $16);                  { movzx edx, byte [rsi] }
  Emit3($41, $89, $C8);                  { mov r8d, ecx }
  Emit2($39, $D1);                       { cmp ecx, edx }
  Emit4($44, $0F, $4F, $C2);             { cmovg r8d, edx - r8 = min }
  Emit3($45, $31, $C9);                  { xor r9d, r9d - індекс }
  Emit3($45, $31, $DB);                  { xor r11d, r11d - результат }

  Loop := Size;
  Emit3($4D, $39, $C1);                  { cmp r9, r8 }
  LoopDone := Jump($0F, $83);            { jae LoopDone }
  Emit4($46, $0F, $B6, $54);             { movzx r10d, byte [rax+r9+1] }
  Emit2($08, $01);
  Emit4($42, $0F, $B6, $7C);             { movzx edi, byte [rsi+r9+1] }
  Emit2($0E, $01);
  Emit3($41, $39, $FA);                  { cmp r10d, edi }
  Differ := Jump($0F, $85);              { jne Differ }
  Emit3($49, $FF, $C1);                  { inc r9 }
  JumpBack($E9, 0, Loop);

  { Байти різні: прапорці cmp r10d, edi ще дійсні, jne їх не змінює. }
  Land(Differ);
  Emit4($41, $BB, $01, $00);             { mov r11d, 1 }
  Emit2($00, $00);
  JePos := Jump($0F, $83);               { jae SkipNeg - ліве більше }
  Emit4($41, $BB, $FF, $FF);             { mov r11d, -1 }
  Emit2($FF, $FF);
  Land(JePos);
  SkipNeg := Jump($E9, 0);               { jmp Finish }

  { Спільний префікс збігся - вирішує довжина. }
  Land(LoopDone);
  Emit2($39, $D1);                       { cmp ecx, edx }
  JePos := Jump($0F, $84);               { je Finish - рівні }
  Emit4($41, $BB, $01, $00);             { mov r11d, 1 }
  Emit2($00, $00);
  JaPos := Jump($0F, $87);               { ja Finish - ліве довше }
  Emit4($41, $BB, $FF, $FF);             { mov r11d, -1 }
  Emit2($FF, $FF);
  Land(JePos);
  Land(JaPos);
  Land(SkipNeg);

  Emit4($41, $83, $FB, $00);             { cmp r11d, 0 }
  Emit3($0F, ComparisonCode(Op, False), $C0);
  Emit3($0F, $B6, $C0);                  { movzx eax, al }
end;

function Binary(Node: TAstNodeId; Op: LongInt): TExpr;
var
  Left, Right: TAstNodeId;
  L, R: TExpr;
  Cls: TClass;
  Skip: LongInt;
  Code: Byte;
  Unsigned: Boolean;
  ElemSize: LongInt;
  PoolOffset: LongInt;
begin
  Binary := ConstExprOf(ecS, 0);
  Binary.IsConst := False;
  Left := Tree^.Nodes[Node].FirstChild;
  Right := Tree^.Nodes[Node].LastChild;

  { Порівняння рядків - окремий шлях: інакше `S = T` дійшло б до порівняння
    вказівників, а `S = 'abcd'` - до ceTypeMismatch. }
  if IsComparison(Op) and IsAnsiOperand(Left) and IsAnsiOperand(Right) then
    Exit(AnsiStringCompare(Node, Op));
  if IsComparison(Op) and IsStringOperand(Left) and IsStringOperand(Right) then
    Exit(StringCompare(Node, Op));

  { Конкатенація літералів - це рядок, а не арифметика: адреса з пулу.
    Лише в режимі коротких рядків (H-): у H+ `'ab' + 'cd'` - це AnsiString,
    і його робить гілка нижче. Доти ця гілка стояла першою й повертала
    вказівник на PChar-літерал, тож `S := 'ab' + 'cd'` для string чи
    ShortString відмовляв ceTypeMismatch, хоч `S := A + B` працював. }
  if (Op = Ord(tkPlus)) and (not ModuleLongStrings) and
     IsStringConcatNode(Node) then
  begin
    PoolOffset := PoolAddLiteral(Node);
    if Failure = ceNone then
      LoadPoolAddress(PoolOffset, Node);
    Binary := ExprOfDesc(PointerTo(Ord(ttChar), Node));
    Exit;
  end;

  { Конкатенація AnsiString: `Char + Char` (у H+), `S + ':'`, `S + T`,
    `S + ShortString-значення`. Без неї `Hex2 := HexNibble(..) + ...` у
    `kernel/wsm_block_info.pas` відмовляв ceTypeMismatch на присвоєнні
    ShortString у AnsiString, а `DecByte` і `Bdf` - на трьох доданках.

    FPC у H+ дає AnsiString, коли хоч один операнд AnsiString (літерал,
    змінна), або коли обидва - Char. У режимі без H+ (wsm.vmx.pas,
    режим objfpc) - лише коли хоч один операнд справжнє AnsiString:
    `Line := 'VMX: відмова, крок ' + Step` там AnsiString, а `'a' + 'b'`
    лишається ShortString. Межу тримає IsAnsiConcatPair. }
  if (Op = Ord(tkPlus)) and IsAnsiConcatPair(Left, Right) then
  begin
    EmitAnsiConcat(Node);
    if Failure = ceNone then
      Binary := ExprOfDesc(AnsiStringDesc(Node));
    Exit;
  end;

  { Конкатенація рядкових значень (змінна, параметр, літерал, результат
    виклику, а також символ-значення): результат - новий блок ShortString[255]
    в арені. Перевіряємо ДО Expression: літерал там дає адресу в пулі без
    байта довжини. Символ бере участь у H- режимі: `HexDigitChar(..) + ':'`
    у `wsm.kernel_hw.pas` давав ceTypeMismatch, хоч FPC друкує рядок. }
  if (Op = Ord(tkPlus)) and IsStringOrCharValue(Left) and
     IsStringOrCharValue(Right) then
  begin
    EmitConcat(Node);
    if Failure = ceNone then
      Binary := StringValueExpr(Node);
    Exit;
  end;

  if Op = Ord(tkIn) then
    Exit(InSet(Node));
  if (Op = Ord(tkShl)) or (Op = Ord(tkShr)) then
    Exit(Shift(Node, Op));

  L := Expression(Left);
  if Failure <> ceNone then
    Exit;

  { Логічні and/or над Boolean - із коротким замиканням, як у FPC. }
  if (L.Cls = ecB) and ((Op = Ord(tkAnd)) or (Op = Ord(tkOr))) then
  begin
    if Op = Ord(tkAnd) then
      Skip := JumpIfFalse
    else
      Skip := JumpIfTrue;
    R := Expression(Right);
    CheckClass(Right, R, ecB);
    Land(Skip);
    Binary := ExprOfType(ttBoolean);
    Exit;
  end;

  Emit($50);                             { push rax }
  R := Expression(Right);
  if Failure <> ceNone then
    Exit;
  Emit3($48, $89, $C1);                  { mov rcx, rax }
  Emit($58);                             { pop rax }

  { Запобіжник: AnsiString, що не пішов власним шляхом порівняння, - це
    відмова, а не `cmp` над двома адресами. Тут же відсікається арифметика
    над AnsiString (`S + 1`), яку FPC не приймає: інакше результат дістав би
    той самий опис, і змінна вказувала б у середину сталої. }
  if IsAnsiDesc(L.Desc) or IsAnsiDesc(R.Desc) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;

  if IsSetOperand(L.Desc, Left) or IsSetOperand(R.Desc, Right) then
  begin
    if not AreSetOperandsCompatible(L.Desc, Left, R.Desc, Right) then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
    { + - * над множинами у FPC - це побітові or / and / and not над маскою.
      Операнди вже в rax і rcx. }
    if (Op = Ord(tkPlus)) or (Op = Ord(tkMinus)) or (Op = Ord(tkStar)) then
    begin
      if Op = Ord(tkPlus) then
        Emit3($48, $09, $C8)             { or rax, rcx }
      else if Op = Ord(tkStar) then
        Emit3($48, $21, $C8)             { and rax, rcx }
      else
      begin
        Emit3($48, $F7, $D1);            { not rcx }
        Emit3($48, $21, $C8);            { and rax, rcx }
      end;
      if IsSetDesc(L.Desc) then
        Binary := ExprOfDesc(L.Desc)
      else if IsSetDesc(R.Desc) then
        Binary := ExprOfDesc(R.Desc)
      else
        Binary := ExprOfType(ttLongWord);
      Exit;
    end;
    if not IsComparison(Op) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
  end;

  if IsEnumerationDesc(L.Desc) or IsEnumerationDesc(R.Desc) then
  begin
    { Операнд без дескриптора - це типізована стала переліку: її
      значення і є порядковим номером, тож вона сумісна з будь-яким
      переліком. Вимагати збігу дескрипторів можна лише тоді, коли
      він є в ОБОХ. Інакше `const S: TStatus = stOk; S <> stOk`
      падало з ceTypeMismatch. }
    if not IsComparison(Op) or
       ((L.Desc >= 0) and (R.Desc >= 0) and (L.Desc <> R.Desc)) then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
  end;

  { Арифметика вказівників мусить бути ДО перевірки збігу класів:
    у PByte + 2 ліворуч ecP, праворуч ecS, і перевірка інакше падає. }
  if (L.Cls = ecP) and
     ((Op = Ord(tkPlus)) or (Op = Ord(tkMinus))) and
     ClassIsInt(R.Cls) then
  begin
    { FPC масштабує зсув на розмір цільового типу: ^LongInt + 1
      зсуває на 4 байти, PByte + 1 - на один. Перевірено на еталоні. }
    ElemSize := 1;
    if (L.Desc >= 0) and IsPointerDesc(L.Desc) and
       (Descs[L.Desc].Target >= 0) then
      ElemSize := Descs[Descs[L.Desc].Target].Size;
    if ElemSize < 1 then
      ElemSize := 1;
    if ElemSize > 1 then
    begin
      Emit3($48, $69, $C9);              { imul rcx, rcx, imm32 }
      EmitNumber(ElemSize, 4);
    end;
    if Op = Ord(tkPlus) then
      Emit3($48, $01, $C8)               { add rax, rcx }
    else
      Emit3($48, $29, $C8);              { sub rax, rcx }
    Binary := ExprOfDesc(L.Desc);
    Binary.IsConst := False;
    Exit;
  end;

  if L.Cls <> R.Cls then
  begin
    if not (ClassIsInt(L.Cls) and ClassIsInt(R.Cls)) then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
  end;

  if L.Cls = ecB then
  begin
    if Op = Ord(tkXor) then
    begin
      Emit3($48, $31, $C8);              { xor rax, rcx }
      Binary := ExprOfType(ttBoolean);
      Exit;
    end;
    Code := ComparisonCode(Op, False);
    if (Code = 0) or not ((Op = Ord(tkEqual)) or (Op = Ord(tkNotEqual))) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    Emit3($48, $39, $C8);
    Emit3($0F, Code, $C0);
    Emit3($0F, $B6, $C0);
    Binary := ExprOfType(ttBoolean);
    Exit;
  end;

  if L.Cls = ecC then
  begin
    Code := ComparisonCode(Op, False);
    if Code = 0 then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
    Emit3($48, $39, $C8);
    Emit3($0F, Code, $C0);
    Emit3($0F, $B6, $C0);
    Binary := ExprOfType(ttBoolean);
    Exit;
  end;

  if L.Cls = ecP then
  begin
    if ((Op <> Ord(tkEqual)) and (Op <> Ord(tkNotEqual))) or
       ((L.Desc >= 0) and (R.Desc >= 0) and (L.Desc <> R.Desc)) then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
    Emit3($48, $39, $C8);
    Emit3($0F, ComparisonCode(Op, False), $C0);
    Emit3($0F, $B6, $C0);
    Binary := ExprOfType(ttBoolean);
    Exit;
  end;

  { Порівняння QWord із 32-бітним операндом. FPC розширює вужчий операнд
    додаванням нулів, а не знака, і порівнює беззнаково: на 3.2.2
    QWord(5) > LongInt(-1) дає FALSE (бо -1 стає $FFFFFFFF), а
    QWord(2^32) > LongWord(4000000000) - TRUE. Тому обнуляємо старші 32 біти
    вужчого операнда й беремо беззнаковий код умовного переходу.
    QWord проти Int64 лишається відмовою: там обидва операнди 64-бітні,
    і знак справді не визначений. Сталі не чіпаємо - їх розбирає CombineInts. }
  if IsComparison(Op) and not L.IsConst and not R.IsConst and
     ((L.Cls = ecU) <> (R.Cls = ecU)) and
     (((L.Cls = ecU) and (L.Bits = 64) and (R.Bits <= 32)) or
      ((R.Cls = ecU) and (R.Bits = 64) and (L.Bits <= 32))) then
  begin
    if L.Cls = ecU then
      Emit2($89, $C9)                    { mov ecx, ecx: старші 32 біти - нулі }
    else
      Emit2($89, $C0);                   { mov eax, eax }
    Emit3($48, $39, $C8);                { cmp rax, rcx }
    Emit3($0F, ComparisonCode(Op, True), $C0);
    Emit3($0F, $B6, $C0);                { movzx eax, al }
    Binary := ExprOfType(ttBoolean);
    Exit;
  end;

  if not CombineInts(L, R, Cls, not IsComparison(Op)) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Unsigned := Cls = ecU;

  if IsComparison(Op) then
  begin
    Emit3($48, $39, $C8);                { cmp rax, rcx }
    Emit3($0F, ComparisonCode(Op, Unsigned), $C0);
    Emit3($0F, $B6, $C0);                { movzx eax, al }
    Binary := ExprOfType(ttBoolean);
    Exit;
  end;

  Binary.Cls := Cls;
  Binary.Bits := L.Bits;
  if R.Bits > Binary.Bits then
    Binary.Bits := R.Bits;
  Binary.Narrow := L.Narrow or R.Narrow;
  Binary.TypeId := ttNone;

  if Op = Ord(tkPlus) then
    Emit3($48, $01, $C8)
  else if Op = Ord(tkMinus) then
    Emit3($48, $29, $C8)
  else if Op = Ord(tkStar) then
    Emit4($48, $0F, $AF, $C1)
  else if Op = Ord(tkAnd) then
    Emit3($48, $21, $C8)
  else if Op = Ord(tkOr) then
    Emit3($48, $09, $C8)
  else if Op = Ord(tkXor) then
    Emit3($48, $31, $C8)
  else if (Op = Ord(tkDiv)) or (Op = Ord(tkMod)) then
  begin
    DivideByZeroTrap;
    if Unsigned then
    begin
      Emit2($31, $D2);                   { xor edx, edx }
      Emit3($48, $F7, $F1);              { div rcx }
    end
    else
    begin
      Emit2($48, $99);                   { cqo }
      Emit3($48, $F7, $F9);              { idiv rcx }
    end;
    if Op = Ord(tkMod) then
      Emit3($48, $89, $D0);              { mov rax, rdx }
  end
  else
    Fail(ceUnsupported, Node);
end;

{ Чи це адреса `const`-параметра-АГРЕГАТА (масиву або запису): тільки там
  `@X` у FPC дає справжнє місце, а не адресу копії. Основа десигнатора -
  перший ідентифікатор у ланцюжку `Payload`, `Payload[I]`, `Payload.Field`;
  `@PHw(X)^.Поле` сюди не входить (там основа - виклик приведення). }
function ConstAggregateAddress(Node: TAstNodeId): Boolean;
var
  Inner: TAstNodeId;
  Symbol: TSymbol;
begin
  ConstAggregateAddress := False;
  Inner := Node;
  while (Inner >= 0) and
        (Tree^.Nodes[Inner].Kind in [akExpression, akIndexExpression,
          akFieldExpression, akDereferenceExpression]) do
    Inner := Tree^.Nodes[Inner].FirstChild;
  if (Inner < 0) or (Tree^.Nodes[Inner].Kind <> akIdentifier) then
    Exit;
  if not FindSymbol(Inner, Symbol) or not Symbol.ReadOnly then
    Exit;
  if (Symbol.Desc < 0) or
     not (Descs[Symbol.Desc].Kind in [dkArray, dkRecord]) then
    Exit;
  ConstAggregateAddress := True;
end;

{ Чи це адреса елемента AnsiString: `@S[I]`, `@Name[1]`. Байти рядка лежать
  за вказівником, який тримає сама змінна чи параметр, тож адреса елемента
  справжня й тоді, коли рядок - `const`-параметр: FPC передає рядок
  покажчиком, а не копією значення (на відміну від `const`-скаляра, який
  передається значенням і лишається відмовою в refuse_write_const_param_elem).
  Запис у байти AnsiString і далі відхиляє refuse_ansistring_index_write:
  тут ідеться лише про взяту адресу для читання. }
function AnsiElementAddress(Node: TAstNodeId): Boolean;
var
  Inner: TAstNodeId;
begin
  AnsiElementAddress := False;
  Inner := Node;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  if (Inner < 0) or (Tree^.Nodes[Inner].Kind <> akIndexExpression) then
    Exit;
  AnsiElementAddress := IsAnsiDesc(DesignatorDesc(Tree^.Nodes[Inner].FirstChild));
end;

function Unary(Node: TAstNodeId; Op: LongInt): TExpr;
var
  E: TExpr;
  D: LongInt;
  Operand: TAstNodeId;
  Writable: Boolean;
begin
  if Op = Ord(tkAt) then
  begin
    Unary := ConstExprOf(ecS, 0);
    Unary.IsConst := False;
    Operand := Tree^.Nodes[Node].FirstChild;
    while (Tree^.Nodes[Operand].Kind = akExpression) and
          (Tree^.Nodes[Operand].FirstChild = Tree^.Nodes[Operand].LastChild) do
      Operand := Tree^.Nodes[Operand].FirstChild;
    if (Tree^.Nodes[Operand].Kind = akIdentifier) and
       (CalledRoutine(Operand) >= 0) then
    begin
      { @Підпрограма: адреса входу. Для cdecl вона сумісна й із процедурним
        типом; asm без cdecl - лише просте значення Pointer, і це стереже
        ExpressionForDesc на цілі з сигнатурою. }
      D := CalledRoutine(Operand);
      Emit3($48, $8D, $05);              { lea rax, [rip + disp32] }
      EmitCallTarget(D);
      Unary := ExprOfDesc(PointerTo(-1, Node));
      Exit;
    end;
    if not IsDesignatorNode(Tree^.Nodes[Node].FirstChild) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    Designator(Tree^.Nodes[Node].FirstChild, D, Writable);
    if Failure <> ceNone then
      Exit;
    { Взята адреса не вимагає права запису лише там, де адреса справжня:
      FPC передає `const`-параметр-АГРЕГАТ (масив, запис) покажчиком, тож
      `@Payload[0]` для `const Payload: TBlockPayload` - це адреса самого
      елемента. Саме так рахує контрольну суму `kernel/wsm_block.pas:262`;
      доти тут була відмова `ceTypeMismatch`, і через неї не
      кодогенерувався весь `wsm_block.pas` та тринадцять модулів, що його
      тягнуть.

      `const`-СКАЛЯР лишається відмовою: FPC передає його значенням, тож
      `@V` дає адресу копії, а не місця викликача - мовчки різний образ
      гірший за відмову (це стереже `refuse_write_const_param_elem`). }
    if (D < 0) or (not Writable and
       not ConstAggregateAddress(Tree^.Nodes[Node].FirstChild) and
       not AnsiElementAddress(Tree^.Nodes[Node].FirstChild)) then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
    Unary := ExprOfDesc(PointerTo(D, Node));
    Exit;
  end;
  E := Expression(Tree^.Nodes[Node].FirstChild);
  Unary := E;
  Unary.IsConst := False;
  Unary.TypeId := ttNone;
  if Failure <> ceNone then
    Exit;
  if IsEnumerationDesc(E.Desc) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  if Op = Ord(tkNot) then
  begin
    if E.Cls = ecB then
      Emit4($48, $83, $F0, $01)          { xor rax, 1 }
    else if ClassIsInt(E.Cls) then
    begin
      Emit3($48, $F7, $D0);              { not rax }
      { `not` лишається в типі операнда, як у FPC: `not Byte(5)` - це 250, а не
        -6, `not Word(0)` - 65535. Тому після інверсії звужуємо результат до
        ширини операнда; для знакових вузьких типів ще й розширюємо зі знаком,
        бо `not ShortInt(0)` - це -1, а не 255. Раніше вузький операнд давав
        ceUnsupported, і через це не кодогенерувався `wsm.frames.pas` (маска
        бітів стану кадру). }
      if E.Bits < 32 then
      begin
        Emit2($48, $25);                 { and rax, imm32 - маска ширини }
        EmitNumber((QWord(1) shl E.Bits) - 1, 4);
      end;
      if E.TypeId <> ttNone then
        ExtendRaxTo(E.TypeId);
    end
    else
      Fail(ceUnsupported, Node);
  end
  else if Op = Ord(tkMinus) then
  begin
    if E.Cls = ecS then
    begin
      Emit3($48, $F7, $D8);              { neg rax }
      Unary.Narrow := False;
      if Unary.Bits < 32 then
        Unary.Bits := 32;
    end
    else
      Fail(ceUnsupported, Node);
  end
  else if Op = Ord(tkPlus) then
  begin
    if not ClassIsInt(E.Cls) then
      Fail(ceTypeMismatch, Node);
  end
  else
    Fail(ceUnsupported, Node);
end;

{ ParamCount returns argc minus argv[0]. }
procedure EmitParamCount;
begin
  Emit3($49, $8B, $87);  { mov rax, [r15+ArgvSlot] }
  EmitNumber(LongWord(ArgvSlot), 4);
  Emit2($8B, $00);       { mov eax, [rax] - argc }
  Emit2($FF, $C8);       { dec eax - argc - 1 }
end;

{ ParamStr(Index): N-й аргумент командного рядка як AnsiString у режимі H+
  (0 - шлях програми). Джерело - той самий argv, що й у ParamCount: він
  лежить на початковому стеку, [r15+ArgvSlot]. Поза межами argc (і для
  від'ємного Index) FPC віддає порожній рядок, а не помилку.

  Результат - блок із тим самим 24-байтовим заголовком, що в Copy і
  конкатенації: кодова сторінка, розмір елемента, лічильник посилань -1,
  64-бітна довжина. Дані вкладаються у 231 байт (блок 256 мінус заголовок
  і термінатор), довший аргумент обрізається - та сама межа, що в Copy. }
function EmitParamStr(Node, Callee: TAstNodeId): TExpr;
const
  ParamStrBlock = 256;
  ParamStrDataMax = ParamStrBlock - 25;
var
  Argument: TAstNodeId;
  E: TExpr;
  Offset, OutOfRange, OutOfRange2, ScanLoop, ScanEnd, ZeroEnd, Done: LongInt;
begin
  EmitParamStr := ExprOfType(ttLongInt);
  Argument := Tree^.Nodes[Callee].NextSibling;
  if (Argument < 0) or (Tree^.Nodes[Argument].NextSibling >= 0) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  E := Expression(Argument);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(E.Cls) then
  begin
    Fail(ceTypeMismatch, Argument);
    Exit;
  end;
  Emit3($48, $89, $C1);                  { mov rcx, rax: Index }
  Emit3($49, $8B, $87);                  { mov rax, [r15+ArgvSlot] }
  EmitNumber(LongWord(ArgvSlot), 4);
  Emit2($8B, $10);                       { mov edx, [rax]: argc }
  Emit3($48, $85, $C9);                  { test rcx, rcx }
  OutOfRange := Jump($0F, $88);          { js: Index < 0 }
  Emit3($48, $39, $D1);                  { cmp rcx, rdx }
  OutOfRange2 := Jump($0F, $8D);         { jge: Index >= argc }
  Emit4($48, $8B, $7C, $C8);             { mov rdi, [rax+rcx*8+8] }
  Emit($08);                             { disp8: argv[Index] }
  Emit3($4D, $31, $C0);                  { xor r8, r8: довжина }
  ScanLoop := Size;
  Emit3($49, $81, $F8);                  { cmp r8, DataMax }
  EmitNumber(ParamStrDataMax, 4);
  ScanEnd := Jump($0F, $83);             { jae: межа блока }
  Emit2($8A, $07);                       { mov al, [rdi] }
  Emit2($84, $C0);                       { test al, al }
  ZeroEnd := Jump($0F, $84);             { jz: кінець аргумента }
  Emit3($48, $FF, $C7);                  { inc rdi }
  Emit3($49, $FF, $C0);                  { inc r8 }
  JumpBack($E9, 0, ScanLoop);
  Land(ScanEnd);
  Land(ZeroEnd);
  Emit3($48, $89, $FE);                  { mov rsi, rdi: кінець даних }
  Emit3($4C, $29, $C6);                  { sub rsi, r8: початок даних }
  Offset := AllocTemp(ParamStrBlock);
  if Offset < 0 then
  begin
    Fail(ceTooLarge, Node);
    Exit;
  end;
  EmitTempAddress(Offset);               { rax: заголовок блока }
  Emit3($48, $C7, $00);                  { mov qword [rax], 0 }
  EmitNumber(0, 4);
  Emit4($C6, $40, $02, $01);             { mov byte [rax+2], 1: розмір елемента }
  Emit4($48, $C7, $40, $08);             { mov qword [rax+8], -1: посилань -1 }
  EmitNumber($FFFFFFFF, 4);
  Emit4($4C, $89, $40, $10);             { mov [rax+16], r8: довжина }
  Emit4($48, $8D, $78, $18);             { lea rdi, [rax+24]: дані }
  Emit3($4C, $89, $C1);                  { mov rcx, r8 }
  Emit2($F3, $A4);                       { rep movsb }
  Emit3($C6, $07, $00);                  { mov byte [rdi], 0: термінатор }
  Emit4($48, $8D, $40, $18);             { lea rax, [rax+24]: дані результату }
  Done := Jump($E9, 0);
  Land(OutOfRange);
  Land(OutOfRange2);
  Offset := AnsiEmptyOffset(Node);
  if Failure = ceNone then
    LoadPoolAddress(Offset, Node);
  Land(Done);
  EmitParamStr := ExprOfDesc(AnsiStringDesc(Node));
end;

{ Ord і Chr. }
function Intrinsic(Node: TAstNodeId; Callee: TAstNodeId): TExpr;
var
  Argument, Inner: TAstNodeId;
  E: TExpr;
  Symbol: TSymbol;
  D, D2, Index, Disp, NilJump: LongInt;
  Writable, HeaderLen, DynArr: Boolean;
  NameNode: TAstNodeId;
begin
  Intrinsic := ConstExprOf(ecS, 0);
  Intrinsic.IsConst := False;
  Argument := Tree^.Nodes[Callee].NextSibling;
  { `System.Length(S)` тощо: ім'я вбудованої читаємо з поля System.X, а
    аргумент - з NextSibling вузла Callee (у поля це вже перший аргумент). }
  NameNode := Callee;
  if SystemNameNode(Callee) >= 0 then
    NameNode := SystemNameNode(Callee);
  if (Argument < 0) or (Tree^.Nodes[Argument].NextSibling >= 0) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  { Low(X)/High(X) - межі масиву X. Expression на масиві відмовляє
    (символ має TypeId = ttNone і не є вказівником), тому межі беремо
    з дескриптора символу, як SizeOf бере Size. Значення кладемо в rax
    самі: контракт Intrinsic - "значення вже в rax". }
  if NameIs(NameNode, 'low') or NameIs(NameNode, 'high') then
  begin
    Inner := Argument;
    while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
      Inner := Tree^.Nodes[Inner].LastChild;
    D := -1;
    FillChar(Symbol, SizeOf(Symbol), 0);
    if (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akIdentifier) and
       FindSymbol(Inner, Symbol) then
      D := Symbol.Desc;
    { High(List) для відкритого масиву: довжина лежить у прихованому слоті
      рамки, тож беремо її звідти, а не з дескриптора типу. }
    if (D >= 0) and IsOpenArrayDesc[D] and (Current >= 0) then
    begin
      Index := Routines[Current].ParameterCount - 1 -
        ((Symbol.Displacement - 16) div 8);
      if (Index >= 0) and (Index < Routines[Current].ParameterCount) and
         (Routines[Current].HiddenOf[Index] >= 0) then
      begin
        Disp := 16 + 8 * (Routines[Current].ParameterCount - 1 -
          Routines[Current].HiddenOf[Index]);
        EmitLoad(ttInt64, plFrame, Disp, 0);
        if NameIs(NameNode, 'high') then
        begin
          LoadImmediate(2, 1);
          Emit3($48, $29, $D0);          { sub rax, rdx: High = Length - 1 }
        end
        else
          Emit2($31, $C0);               { xor eax, eax: Low завжди 0 }
        Intrinsic := ExprOfType(ttLongInt);
        Intrinsic.IsConst := False;
        Exit;
      end;
    end;
    if (D >= 0) and (Descs[D].Kind = dkArray) then
    begin
      if NameIs(NameNode, 'high') then
        LoadImmediate(0, Descs[D].Hi)
      else
        LoadImmediate(0, Descs[D].Lo);
      Intrinsic := ExprOfType(ttLongInt);
      Intrinsic.IsConst := False;
      Exit;
    end;
    { Межі масиву в полі запису чи в елементі масиву: High(G.Cell),
      High(A[K].Items). Вище ім'я шукалося лише як akIdentifier, тож
      `High(G.Cell)` падало ceTypeMismatch (стіна ui/src/vy_cells.pas:85).
      Опис без емісії коду дає той самий обхід ланцюжка поле/індекс/^, що
      й у AnsiOperandDesc; динамічний масив іде своїм шляхом нижче - йому
      потрібна довжина з заголовка, а не межі типу. }
    if (D < 0) and (Inner >= 0) and
       (Tree^.Nodes[Inner].Kind in [akFieldExpression, akIndexExpression,
         akDereferenceExpression]) then
    begin
      D := AnsiOperandDesc(Inner);
      if (D >= 0) and (Descs[D].Kind = dkArray) and not IsDynArrayDesc[D] then
      begin
        if NameIs(NameNode, 'high') then
          LoadImmediate(0, Descs[D].Hi)
        else
          LoadImmediate(0, Descs[D].Lo);
        Intrinsic := ExprOfType(ttLongInt);
        Intrinsic.IsConst := False;
        Exit;
      end;
      D := -1;
    end;
    { High(X)/Low(X) для динамічного масиву: довжина в заголовку [ptr-8],
      nil - 0. X - змінна (дескриптор символу в D) або вираз, який Expression
      лишає в rax: поле запису (`High(S.Items)`) чи елемент масиву
      (`High(A[K].Items)`). Далі обидва шляхи однакові: rax - вказівник на
      дані. }
    DynArr := (D >= 0) and IsDynArrayDesc[D];
    if DynArr then
    begin
      Designator(Inner, D2, Writable);
      if Failure <> ceNone then
        Exit;
      EmitLoadAtRax(ttInt64);            { mov rax, [rax]: вказівник на дані }
    end
    else if (Inner >= 0) and
            (Tree^.Nodes[Inner].Kind in [akFieldExpression, akIndexExpression,
              akDereferenceExpression]) then
    begin
      E := Expression(Inner);
      if Failure <> ceNone then
        Exit;
      DynArr := (E.Cls = ecP) and (E.Desc >= 0) and IsDynArrayDesc[E.Desc];
    end;
    if DynArr then
    begin
      Emit3($48, $85, $C0);              { test rax, rax }
      NilJump := Jump($0F, $84);         { je: nil - довжина 0 }
      Emit4($48, $8B, $40, $F8);         { mov rax, [rax-8] }
      Land(NilJump);
      if NameIs(NameNode, 'high') then
      begin
        LoadImmediate(2, 1);
        Emit3($48, $29, $D0);            { sub rax, rdx: High = Length - 1 }
      end
      else
        Emit2($31, $C0);                 { xor eax, eax: Low завжди 0 }
      Intrinsic := ExprOfType(ttLongInt);
      Intrinsic.IsConst := False;
      Exit;
    end;
    { High(T)/Low(T) для типу: межі самого типу, як High(QWord).
      Ім'я переліку в дужках приходить як akIdentifier, а не akNamedType,
      тож ResolveType його не знає: спершу пробуємо ім'я оголошеного типу. }
    D := -1;
    if Inner >= 0 then
      if (Tree^.Nodes[Inner].Kind = akIdentifier) and
         IsKnownTypeName(Tree^.Nodes[Inner].StartOffset, NodeLength(Inner)) then
        D := NamedTypeDesc(Inner)
      else
        D := ResolveType(Inner);
    if D >= 0 then
    begin
      { Межі є лише в скалярів і переліків; запис чи масив тут - відмова,
        як у FPC, а не тихий нуль. }
      if not (Descs[D].Kind in [dkScalar, dkEnum]) then
      begin
        Fail(ceTypeMismatch, Inner);
        Exit;
      end;
      if NameIs(NameNode, 'high') then
        LoadImmediate(0, TypeLimit(D, True))
      else
        LoadImmediate(0, TypeLimit(D, False));
      { Перелік лишається переліком: Ord(High(TEnum)) має бачити той самий
        дескриптор, інакше Ord відмовить на беззнаковому значенні. }
      Intrinsic := ExprOfDesc(D);
      Intrinsic.IsConst := False;
      Exit;
    end;
    Fail(ceTypeMismatch, Node);
    Exit;
  end;

  { Length: довжина ShortString - байт [0] блока, довжина AnsiString і
    динамічного масиву - заголовок [ptr-8] за вказівником на дані (nil - 0).
    Джерело вказівника буває чотирьох видів: змінна-символ (akIdentifier),
    елемент масиву (`Length(M[K])`, akIndexExpression), поле запису чи
    розіменований вказівник (`Length(R.Name)`, `Length(P^.Items)`,
    akFieldExpression/akDereferenceExpression) і будь-що інше, що
    Expression лишає в rax (результат виклику, конкатенація). HeaderLen
    означає "довжина вже в rax із заголовка"; байт [0] читає лише
    ShortString. }
  if NameIs(NameNode, 'length') then
  begin
    Inner := Argument;
    while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
      Inner := Tree^.Nodes[Inner].LastChild;
    D := -1;
    FillChar(Symbol, SizeOf(Symbol), 0);
    HeaderLen := False;
    if (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akIdentifier) and
       FindSymbol(Inner, Symbol) then
    begin
      D := Symbol.Desc;
      { Відкритий масив, що прийшов параметром (`Length(A)` у `Sum(const A:
        array of LongInt)`): довжина лежить у прихованому слоті рамки, а не в
        заголовку за вказівником, тож її читає та сама гілка, що й у
        `High(A)` - лише без `- 1`. }
      if (D >= 0) and IsOpenArrayDesc[D] and (Current >= 0) then
      begin
        Index := Routines[Current].ParameterCount - 1 -
          ((Symbol.Displacement - 16) div 8);
        if (Index >= 0) and (Index < Routines[Current].ParameterCount) and
           (Routines[Current].HiddenOf[Index] >= 0) then
        begin
          Disp := 16 + 8 * (Routines[Current].ParameterCount - 1 -
            Routines[Current].HiddenOf[Index]);
          EmitLoad(ttInt64, plFrame, Disp, 0);
          Intrinsic := ExprOfType(ttLongInt);
          Intrinsic.IsConst := False;
          Exit;
        end;
      end;
      HeaderLen := (D >= 0) and (IsAnsiDesc(D) or IsDynArrayDesc[D]);
      if (D < 0) or (not Descs[D].ShortStr and not HeaderLen) then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      Designator(Inner, D2, Writable);
      { AnsiString і динамічний масив: спершу вказівник на дані, потім
        довжина з заголовка. nil у FPC - це порожній рядок (порожній
        масив), тож довжина 0. }
      if HeaderLen and (Failure = ceNone) then
      begin
        EmitLoadAtRax(ttInt64);              { mov rax, [rax] }
        Emit3($48, $85, $C0);                { test rax, rax }
        NilJump := Jump($0F, $84);           { je NilJump }
        Emit4($48, $8B, $40, $F8);           { mov rax, [rax-8] }
        Land(NilJump);
      end;
    end
    else if (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akIndexExpression) then
    begin
      Designator(Inner, D2, Writable);
      if Failure <> ceNone then
        Exit;
      { Елемент масиву (`Length(A[K])`): Designator лишає в rax адресу місця,
        де лежить вказівник на дані, тож довжина - у заголовку за ним, як у
        змінної. Без цієї гілки такий Length відмовляв ceUnsupported, хоч
        той самий Length над змінною працював. }
      if (D2 >= 0) and (IsAnsiDesc(D2) or IsDynArrayDesc[D2]) then
      begin
        HeaderLen := True;
        EmitLoadAtRax(ttInt64);              { mov rax, [rax] }
        Emit3($48, $85, $C0);                { test rax, rax }
        NilJump := Jump($0F, $84);           { je NilJump }
        Emit4($48, $8B, $40, $F8);           { mov rax, [rax-8] }
        Land(NilJump);
      end
      else if (D2 < 0) or not Descs[D2].ShortStr then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
    end
    else if (Inner >= 0) and
       (Tree^.Nodes[Inner].Kind in [akFieldExpression, akDereferenceExpression]) then
    begin
      { Поле запису й розіменований вказівник: `Length(R.Name)`,
        `Length(P^.Name)`. Символу в такого вузла немає (FindSymbol його не
        бачить), а Expression на полі-рядку не дає ні ecP, ні ShortString,
        тож раніше Length поля відмовляв ceTypeMismatch (стіна
        kernel/wsm_ahci.pas:679 `Length(D.Model)`). Дескриптор поля дає
        DesignatorDesc, адресу - Designator, а далі все те саме, що для
        змінної: байт [0] у ShortString, заголовок [ptr-8] в AnsiString і
        в динамічного масиву. }
      D := DesignatorDesc(Inner);
      HeaderLen := (D >= 0) and (IsAnsiDesc(D) or IsDynArrayDesc[D]);
      if (D < 0) or (not Descs[D].ShortStr and not HeaderLen) then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      Designator(Inner, D2, Writable);
      if HeaderLen and (Failure = ceNone) then
      begin
        EmitLoadAtRax(ttInt64);              { mov rax, [rax] }
        Emit3($48, $85, $C0);                { test rax, rax }
        NilJump := Jump($0F, $84);           { je NilJump }
        Emit4($48, $8B, $40, $F8);           { mov rax, [rax-8] }
        Land(NilJump);
      end;
    end
    else
    begin
      { Результат виклику, конкатенація: Expression уже лишає в rax
        вказівник на дані, тож довжина - у заголовку, як у змінної. }
      E := Expression(Inner);
      if Failure <> ceNone then
        Exit;
      if (E.Cls = ecP) and (E.Desc >= 0) and
         (IsAnsiDesc(E.Desc) or IsDynArrayDesc[E.Desc]) then
      begin
        HeaderLen := True;
        Emit3($48, $85, $C0);              { test rax, rax }
        NilJump := Jump($0F, $84);         { je NilJump: nil - порожній }
        Emit4($48, $8B, $40, $F8);         { mov rax, [rax-8] }
        Land(NilJump);
      end
      else if (E.Cls <> ecP) or (E.Desc < 0) or not Descs[E.Desc].ShortStr then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
    end;
    { AnsiString і динамічний масив уже мають довжину в rax - байт [0]
      читає лише ShortString. }
    if (Failure = ceNone) and not HeaderLen then
      Emit3($0F, $B6, $00);              { movzx eax, byte [rax] }
    Intrinsic := ExprOfType(ttLongInt);
    Intrinsic.IsConst := False;
    Exit;
  end;

  { Assigned для звичайних і процедурних вказівників: true тоді й лише тоді,
    коли значення не nil. Method pointers тут не представлені backend-ом. }
  if NameIs(NameNode, 'assigned') then
  begin
    E := Expression(Argument);
    if Failure <> ceNone then
      Exit;
    if E.Cls <> ecP then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
    Emit3($48, $85, $C0);                 { test rax, rax }
    Emit3($0F, $95, $C0);                 { setne al }
    Emit3($0F, $B6, $C0);                 { movzx eax, al }
    Intrinsic := ExprOfType(ttBoolean);
    Intrinsic.IsConst := False;
    Exit;
  end;

  { Odd(X) - молодший біт цілого: true, якщо непарне. FPC бере знакові й
    беззнакові цілі, а Char/Boolean/покажчик - ні ("expected Byte"); стіна
    була в ui/src/vy_fat.pas:310: `if Odd(C) then` з C: LongWord. }
  if BuiltinNameIs(Callee, 'odd') then
  begin
    E := Expression(Argument);
    if Failure <> ceNone then
      Exit;
    if not (E.Cls in [ecS, ecU]) then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
    Emit2($A8, $01);                      { test al, 1 }
    Emit3($0F, $95, $C0);                 { setne al }
    Emit3($0F, $B6, $C0);                 { movzx eax, al }
    Intrinsic := ExprOfType(ttBoolean);
    Intrinsic.IsConst := False;
    Exit;
  end;

  { Abs(X) - модуль цілого. FPC бере знакові й беззнакові цілі (Char,
    Boolean і покажчик - ні, як і Odd). Для беззнакового значення модуль -
    це самі біти; для знакового - дзеркало двійкового доповнення:
    mov rdx, rax / sar rdx, 63 / xor rax, rdx / sub rax, rdx. Значення в
    rax уже розширене зі знаком, тож маска знака 63-бітним sar - це весь
    старший біт. Стіна була в ui/src/vy_events.pas:357,
    `(Abs(X - T.X) <= DblSlop)`: Кісточка відмовляла ceUnknownName
    (звіт писав "немає в дереві: Math"), і через це не кодогенерувалося
    п'ять модулів - wsm.boot_desktop, wsm.desktop, wsm.entry,
    wsm.kernel_input і wsm.scene_bridge. }
  if BuiltinNameIs(Callee, 'abs') then
  begin
    E := Expression(Argument);
    if Failure <> ceNone then
      Exit;
    { QWord у FPC 3.3.1 неоднозначний: "Can't determine which overloaded
      function to call" (LongWord, Byte, Word і знакові цілі приймаються).
      Кісточка відмовляє так само, а не приймає програму, яку FPC не збирає;
      дзеркало refuse_abs_qword. }
    if not (E.Cls in [ecS, ecU]) or ((E.Cls = ecU) and (E.Bits >= 64)) then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
    if E.Cls = ecS then
    begin
      Emit3($48, $89, $C2);              { mov rdx, rax }
      Emit4($48, $C1, $FA, $3F);         { sar rdx, 63 - маска знака }
      Emit3($48, $31, $D0);              { xor rax, rdx }
      Emit3($48, $29, $D0);              { sub rax, rdx }
      { Abs(Low(LongInt)) не вміщається в тип: FPC лишає ті самі 32 біти
        (Low(LongInt) = -2147483648), тож звужуємо й розширюємо назад зі
        знаком - інакше порівняння 64-бітним rax бачило б 2147483648. }
      if E.TypeId <> ttNone then
        ExtendRaxTo(E.TypeId);
    end;
    Intrinsic := E;
    Intrinsic.IsConst := False;
    Exit;
  end;

  E := Expression(Argument);
  if Failure <> ceNone then
    Exit;
  if NameIs(NameNode, 'ord') then
  begin
    if (E.Cls = ecU) and not IsEnumerationDesc(E.Desc) then
      Fail(ceUnsupported, Node);
    Intrinsic := ExprOfType(ttLongInt);
  end
  else
  begin
    { Chr приймає знакове й беззнакове ціле, як FPC: результат - молодший
      байт (Chr(QWord(300)) - це ',', Chr(Int64(-1)) - 255). Раніше гілка
      вимагала лише ecS, і `Chr(Ord('0') + V mod 10)` з V: QWord у
      wsm_hwinfo.pas відмовляв ceTypeMismatch. Boolean і Char Chr у FPC
      3.2.2 не бере ("expected Byte"), тож вони й тут - ceTypeMismatch;
      покажчик теж. }
    if not (E.Cls in [ecS, ecU]) then
      Fail(ceTypeMismatch, Node);
    Emit3($0F, $B6, $C0);                { movzx eax, al }
    Intrinsic := ExprOfType(ttChar);
  end;
end;

{ Приведення цілого до цілого типу: T(X). Розширення чи обрізання в rax. }
{ Ім'я типу-вказівника для приведення PQ(X), Pointer(X), PByte(X); -1, якщо це не він. }
function CastPointerDesc(Callee: TAstNodeId): LongInt;
var
  Offset, Length, Index: LongInt;
begin
  CastPointerDesc := -1;
  Offset := Tree^.Nodes[Callee].StartOffset;
  Length := NodeLength(Callee);
  { `Pointer` - ключове слово, тож вузол може бути не akIdentifier.
    Перевіряємо його ДО перевірки виду, інакше Pointer(X) не працює
    взагалі, хоч PointerTo(-1) для нього вже є. }
  if WordIs(Offset, Length, 'pointer') then
  begin
    CastPointerDesc := PointerTo(-1, Callee);
    Exit;
  end;
  if Tree^.Nodes[Callee].Kind <> akIdentifier then
    Exit;
  if WordIs(Offset, Length, 'pointer') then CastPointerDesc := PointerTo(-1, Callee)
  else if WordIs(Offset, Length, 'pbyte') then CastPointerDesc := PointerTo(Ord(ttByte), Callee)
  else if WordIs(Offset, Length, 'pword') then CastPointerDesc := PointerTo(Ord(ttWord), Callee)
  else if WordIs(Offset, Length, 'plongword') or WordIs(Offset, Length, 'pdword') then
    CastPointerDesc := PointerTo(Ord(ttLongWord), Callee)
  else if WordIs(Offset, Length, 'pqword') then CastPointerDesc := PointerTo(Ord(ttQWord), Callee)
  else if WordIs(Offset, Length, 'plongint') then CastPointerDesc := PointerTo(Ord(ttLongInt), Callee)
  else if WordIs(Offset, Length, 'pint64') then CastPointerDesc := PointerTo(Ord(ttInt64), Callee)
  else if WordIs(Offset, Length, 'pansichar') or WordIs(Offset, Length, 'pchar') then
    CastPointerDesc := PointerTo(Ord(ttChar), Callee)
  else if WordIs(Offset, Length, 'punicodechar') or
          WordIs(Offset, Length, 'pwidechar') then
    CastPointerDesc := PointerTo(Ord(ttWord), Callee)
  else if WordIs(Offset, Length, 'peventstate') or
          WordIs(Offset, Length, 'prtlevent') then
    CastPointerDesc := OpaquePointerDesc(Callee)
  else
  begin
    Index := FindUserType(Offset, Length);
    if (Index >= 0) and (Descs[UserTypes[Index].Desc].Kind = dkPointer) then
      CastPointerDesc := UserTypes[Index].Desc;
  end;
end;

{ Приведення вказівника: з іншого вказівника чи з цілого (адреса). }
function PointerCast(Node, Callee: TAstNodeId; D: LongInt): TExpr;
var
  Argument, ValueNode: TAstNodeId;
  E: TExpr;
  Symbol: TSymbol;
  Writable: Boolean;
  Desc: LongInt;
begin
  PointerCast := ConstExprOf(ecS, 0);
  PointerCast.IsConst := False;
  Argument := Tree^.Nodes[Callee].NextSibling;
  if (Argument < 0) or (Tree^.Nodes[Argument].NextSibling >= 0) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  { Приведення масиву до вказівника: PByte(Buf), PChar(Arr). Скалярного
    значення в масиву немає, тож Expression відмовляє, а FPC це приведення
    приймає: PByte(Buf)[I] - те саме, що PByte(@Buf[0])[I], у rax лягає
    адреса змінної. Адресу дає Designator. Запис сюди не входить: у FPC
    PByte(Rec) перечитує байти запису як значення вказівника (перевірено -
    падає з runtime error 216), а не дає адресу. }
  ValueNode := Argument;
  while (ValueNode >= 0) and (Tree^.Nodes[ValueNode].Kind = akExpression) do
    ValueNode := Tree^.Nodes[ValueNode].LastChild;
  if (ValueNode >= 0) and (Tree^.Nodes[ValueNode].Kind = akIdentifier) and
     FindSymbol(ValueNode, Symbol) and (not Symbol.IsConst) and
     (Symbol.TypeId = ttNone) and (Symbol.Desc >= 0) and
     (Descs[Symbol.Desc].Kind = dkArray) then
  begin
    Designator(ValueNode, Desc, Writable);
    if Failure <> ceNone then
      Exit;
    PointerCast := ExprOfDesc(D);
    Exit;
  end;
  E := Expression(Argument);
  if Failure <> ceNone then
    Exit;
  if (E.Cls <> ecP) and (E.Cls <> ecS) and (E.Cls <> ecU) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  PointerCast := ExprOfDesc(D);
end;

{ Приведення до власного типу-переліку: `TCode(I)`. FPC приймає його
  всюди, де чекають порядкове значення, зокрема як індекс масиву
  (`Counts[TCode(I)] := 0` - саме так рахує kistochka_kernel_report.pas).
  TypeByName знає лише вбудовані скаляри, тож ім'я переліку там давало
  ttNone, і весь вираз падав у ceUnknownName.

  Для кодогенерації це приведення до того скалярного типу, яким FPC
  зберігає перелік (у режимі fpc без компактного переліку - LongWord, див.
  EnumDesc), тож звуження й розширення ті самі, що для явного приведення
  до цього скаляра, а не власна, нічим не перевірена семантика.

  Окремої підпрограми під пошук переліку немає навмисно:
  `kistochka_codegen.pas` мав рівно 256 підпрограм при старій межі
  `KISTOCHKA_MAX_ROUTINES`, і нова підпрограма в ньому - це ceTooLarge
  на самозборі драйвера. Межу піднято до 512 окремо
  (фікстура kernel_routines_above_256), але нових підпрограм тут
  усе одно не заводимо: перевірка імені стоїть у тих двох місцях,
  де вона справді потрібна. }
function CastExpression(Node: TAstNodeId; Callee: TAstNodeId): TExpr;
var
  Argument: TAstNodeId;
  E: TExpr;
  T: TTypeId;
  TypeIndex: LongInt;
begin
  CastExpression := ConstExprOf(ecS, 0);
  CastExpression.IsConst := False;
  Argument := Tree^.Nodes[Callee].NextSibling;
  if (Argument < 0) or (Tree^.Nodes[Argument].NextSibling >= 0) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  T := TypeByName(Tree^.Nodes[Callee].StartOffset, NodeLength(Callee));
  if T = ttNone then
  begin
    TypeIndex := FindUserType(Tree^.Nodes[Callee].StartOffset,
      NodeLength(Callee));
    if (TypeIndex >= 0) and (Descs[UserTypes[TypeIndex].Desc].Kind = dkEnum) then
      T := Descs[UserTypes[TypeIndex].Desc].Scalar;
  end;
  E := Expression(Argument);
  if Failure <> ceNone then
    Exit;
  { Вказівник - це вже 64-бітне значення, тож приведення до цілого
    нічого не кодує, лише змінює тип. Саме так ядро рахує
    PtrUInt(P) і LongInt(P). }
  if (E.Cls <> ecS) and (E.Cls <> ecU) and (E.Cls <> ecC) and
     (E.Cls <> ecP) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  case T of
    ttByte, ttChar: Emit3($0F, $B6, $C0);          { movzx eax, al }
    ttWord: Emit3($0F, $B7, $C0);                  { movzx eax, ax }
    ttLongWord: Emit2($89, $C0);                   { mov eax, eax }
    ttShortInt: Emit4($48, $0F, $BE, $C0);         { movsx rax, al }
    ttSmallInt: Emit4($48, $0F, $BF, $C0);         { movsx rax, ax }
    ttLongInt: Emit3($48, $63, $C0);               { movsxd rax, eax }
  end;
  CastExpression := ExprOfType(T);
end;

{ ---------- вбудована Copy для ShortString ---------- }

{ Copy(S, Index, Count) - саме виклик, а не ім'я змінної чи типу. }
function IsCopyCall(Node: TAstNodeId): Boolean;
begin
  IsCopyCall := (Node >= 0) and (Tree^.Nodes[Node].Kind = akCallExpression) and
    BuiltinNameIs(Tree^.Nodes[Node].FirstChild, 'copy');
end;

{ Copy(S, Index, Count) пише ПРЯМО в місце призначення: на вході rax -
  адреса ShortString-призначення.

  Окремого буфера під результат немає навмисно. Спільний буфер зробив би
  два Copy в одному виразі тихо залежними один від одного (`F(Copy(A,...),
  Copy(B,...))` - перший аргумент почав би читати дані другого), а буфер
  на майданчик виклику вимагав би знати наперед, скільки їх у тілі. Тому
  Copy підтримана рівно там, де призначення вже відоме - `X := Copy(...)`
  і `Exit(Copy(...))`; у решті місць Expression відмовляє, а не вигадує
  буфер.

  Семантика - як у FPC: Index < 1 зводиться до 1, Count <= 0 або
  Index > Length(S) дають порожній рядок, довжина обрізається до
  Length(S) - Index + 1. }
procedure EmitCopyToDest(Node: TAstNodeId; DestinationDesc: LongInt);
var
  Callee, Source, IndexNode, CountNode, Inner: TAstNodeId;
  Symbol: TSymbol;
  D, D2, ClampIndex, ClampCount, ClampCapacity, None, Empty, Done: LongInt;
  Writable: Boolean;
  E: TExpr;
begin
  Callee := Tree^.Nodes[Node].FirstChild;
  Source := Tree^.Nodes[Callee].NextSibling;
  IndexNode := -1;
  CountNode := -1;
  if Source >= 0 then
    IndexNode := Tree^.Nodes[Source].NextSibling;
  if IndexNode >= 0 then
    CountNode := Tree^.Nodes[IndexNode].NextSibling;
  if (CountNode < 0) or (Tree^.Nodes[CountNode].NextSibling >= 0) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  { Джерело - місце ShortString: змінна, параметр чи елемент. }
  Inner := Source;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  D := -1;
  FillChar(Symbol, SizeOf(Symbol), 0);
  if (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akIdentifier) and
     FindSymbol(Inner, Symbol) then
    D := Symbol.Desc;
  if (D < 0) or not Descs[D].ShortStr then
  begin
    Fail(ceTypeMismatch, Source);
    Exit;
  end;
  Emit($50);                             { push rax: призначення }
  Designator(Inner, D2, Writable);       { rax: адреса джерела }
  if Failure <> ceNone then
    Exit;
  Emit($50);                             { push rax: джерело }
  E := Expression(IndexNode);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(E.Cls) then
  begin
    Fail(ceTypeMismatch, IndexNode);
    Exit;
  end;
  Emit($50);                             { push rax: Index }
  E := Expression(CountNode);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(E.Cls) then
  begin
    Fail(ceTypeMismatch, CountNode);
    Exit;
  end;
  Emit($50);                             { push rax: Count }
  Emit($5A);                             { pop rdx: Count }
  Emit($59);                             { pop rcx: Index }
  Emit($5E);                             { pop rsi: джерело }
  Emit($5F);                             { pop rdi: призначення }
  Emit3($0F, $B6, $06);                  { movzx eax, byte [rsi]: Length(S) }
  Emit4($48, $83, $F9, $01);             { cmp rcx, 1 }
  ClampIndex := Jump($0F, $8D);          { jge: Index уже >= 1 }
  Emit($B9); EmitNumber(1, 4);           { mov ecx, 1 }
  Land(ClampIndex);
  Emit3($49, $89, $C0);                  { mov r8, rax }
  Emit3($49, $29, $C8);                  { sub r8, rcx }
  Emit3($49, $FF, $C0);                  { inc r8: Length - Index + 1 }
  Empty := Jump($0F, $8E);               { jle: за кінцем рядка }
  Emit3($4C, $39, $C2);                  { cmp rdx, r8 }
  ClampCount := Jump($0F, $8E);          { jle: Count менший за лишок }
  Emit3($4C, $89, $C2);                  { mov rdx, r8 }
  Land(ClampCount);
  Emit3($48, $81, $FA);                  { cmp rdx, межа призначення }
  EmitNumber(Descs[DestinationDesc].Hi, 4);
  ClampCapacity := Jump($0F, $8E);       { jle: уже вміщується }
  Emit($BA);                             { mov edx, межа призначення }
  EmitNumber(Descs[DestinationDesc].Hi, 4);
  Land(ClampCapacity);
  Emit3($48, $85, $D2);                  { test rdx, rdx }
  None := Jump($0F, $8E);                { jle: Count <= 0 }
  Emit2($88, $17);                       { mov [rdi], dl: довжина }
  Emit4($48, $8D, $34, $0E);             { lea rsi, [rsi+rcx] }
  Emit3($48, $FF, $C7);                  { inc rdi }
  Emit3($48, $89, $D1);                  { mov rcx, rdx }
  Emit2($F3, $A4);                       { rep movsb }
  Done := Jump($E9, 0);
  Land(Empty);
  Land(None);
  Emit3($C6, $07, $00);                  { mov byte [rdi], 0: '' }
  Land(Done);
end;

{ Чи джерело Copy(S, ...) - ShortString-значення (змінна, поле, виклик,
  конкатенація). AnsiString і динамічний масив мають свої гілки. }
function CopySourceIsShortString(Node: TAstNodeId): Boolean;
var
  Source: TAstNodeId;
  D: LongInt;
begin
  CopySourceIsShortString := False;
  if not IsCopyCall(Node) then
    Exit;
  Source := Tree^.Nodes[Tree^.Nodes[Node].FirstChild].NextSibling;
  if Source < 0 then
    Exit;
  D := AnsiOperandDesc(Source);
  if (D >= 0) and Descs[D].ShortStr then
    Exit(True);
  CopySourceIsShortString := IsStringOperandNode(Source);
end;

{ Copy(S, Index, Count) над ShortString як ЗНАЧЕННЯ: блок ShortString[255]
  із тимчасової арени, адреса в rax. EmitCopyToDest пише прямо в місце
  призначення й знає лише джерело-ім'я; тут джерело - будь-який
  ShortString-операнд (EmitStringOperandAddress), а результат іде в
  аргумент чи вираз: `TextWidthUtf8(Copy(C.Text, ...))` у
  ui/src/vy_ctrl.pas:214. Семантика - та сама, що в EmitCopyToDest. }
procedure EmitCopyShortStringValue(Node: TAstNodeId);
var
  Callee, Source, IndexNode, CountNode: TAstNodeId;
  Offset, ClampIndex, ClampCount, ClampCapacity, Empty, None, Done: LongInt;
  E: TExpr;
begin
  Callee := Tree^.Nodes[Node].FirstChild;
  Source := Tree^.Nodes[Callee].NextSibling;
  IndexNode := -1;
  CountNode := -1;
  if Source >= 0 then
    IndexNode := Tree^.Nodes[Source].NextSibling;
  if IndexNode >= 0 then
    CountNode := Tree^.Nodes[IndexNode].NextSibling;
  if (CountNode < 0) or (Tree^.Nodes[CountNode].NextSibling >= 0) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  EmitStringOperandAddress(Source);
  if Failure <> ceNone then
    Exit;
  Emit($50);                             { push rax: джерело }
  E := Expression(IndexNode);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(E.Cls) then
  begin
    Fail(ceTypeMismatch, IndexNode);
    Exit;
  end;
  Emit($50);                             { push rax: Index }
  E := Expression(CountNode);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(E.Cls) then
  begin
    Fail(ceTypeMismatch, CountNode);
    Exit;
  end;
  Emit($50);                             { push rax: Count }
  Offset := AllocTemp(256);
  if Offset < 0 then
  begin
    Fail(ceTooLarge, Node);
    Exit;
  end;
  EmitTempAddress(Offset);               { rax: призначення }
  Emit($50);                             { push rax: призначення }
  Emit($5F);                             { pop rdi: призначення }
  Emit($5A);                             { pop rdx: Count }
  Emit($59);                             { pop rcx: Index }
  Emit($5E);                             { pop rsi: джерело }
  Emit3($0F, $B6, $06);                  { movzx eax, byte [rsi]: Length(S) }
  Emit4($48, $83, $F9, $01);             { cmp rcx, 1 }
  ClampIndex := Jump($0F, $8D);          { jge: Index уже >= 1 }
  Emit($B9); EmitNumber(1, 4);           { mov ecx, 1 }
  Land(ClampIndex);
  Emit3($49, $89, $C0);                  { mov r8, rax }
  Emit3($49, $29, $C8);                  { sub r8, rcx }
  Emit3($49, $FF, $C0);                  { inc r8: Length - Index + 1 }
  Empty := Jump($0F, $8E);               { jle: за кінцем рядка }
  Emit3($4C, $39, $C2);                  { cmp rdx, r8 }
  ClampCount := Jump($0F, $8E);          { jle: Count менший за лишок }
  Emit3($4C, $89, $C2);                  { mov rdx, r8 }
  Land(ClampCount);
  Emit3($48, $81, $FA);                  { cmp rdx, 255 }
  EmitNumber(255, 4);
  ClampCapacity := Jump($0F, $8E);       { jle: уже вміщується }
  Emit($BA);                             { mov edx, 255 }
  EmitNumber(255, 4);
  Land(ClampCapacity);
  Emit3($48, $85, $D2);                  { test rdx, rdx }
  None := Jump($0F, $8E);                { jle: Count <= 0 }
  Emit2($88, $17);                       { mov [rdi], dl: довжина }
  Emit4($48, $8D, $34, $0E);             { lea rsi, [rsi+rcx] }
  Emit3($48, $FF, $C7);                  { inc rdi }
  Emit3($48, $89, $D1);                  { mov rcx, rdx }
  Emit2($F3, $A4);                       { rep movsb }
  Done := Jump($E9, 0);
  Land(Empty);
  Land(None);
  Emit3($C6, $07, $00);                  { mov byte [rdi], 0: '' }
  Land(Done);
  if Failure <> ceNone then
    Exit;
  EmitTempAddress(Offset);               { rax: адреса блока результату }
end;

{ Опис динамічного масиву-операнда Copy: -1, якщо це не динамічний масив. }
function DynArrayOperandDesc(Node: TAstNodeId): LongInt;
var
  Inner: TAstNodeId;
  Symbol: TSymbol;
begin
  DynArrayOperandDesc := -1;
  Inner := Node;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  if (Inner < 0) or (Tree^.Nodes[Inner].Kind <> akIdentifier) then
    Exit;
  if not FindSymbol(Inner, Symbol) then
    Exit;
  if (Symbol.Desc >= 0) and IsDynArrayDesc[Symbol.Desc] then
    DynArrayOperandDesc := Symbol.Desc;
end;

{ Copy(R, Index, Count) для динамічного масиву: новий блок з арени з
  заголовком довжини. Index 0-базовий; від'ємний зводиться до 0; Index за
  межами або Count <= 0 дають порожній масив; Count обрізається до лишку. }
function DynArrayCopy(Node, Callee: TAstNodeId): TExpr;
var
  Source, IndexNode, CountNode, D, D2, ElemSize: LongInt;
  Writable: Boolean;
  E: TExpr;
  NilJump, IdxNeg, IdxOk, IdxOkDone, SkipClamp, OverflowJump, DoneJump: LongInt;
begin
  DynArrayCopy := ConstExprOf(ecS, 0);
  DynArrayCopy.IsConst := False;
  Source := Tree^.Nodes[Callee].NextSibling;
  IndexNode := -1;
  CountNode := -1;
  if Source >= 0 then
    IndexNode := Tree^.Nodes[Source].NextSibling;
  if IndexNode >= 0 then
    CountNode := Tree^.Nodes[IndexNode].NextSibling;
  if (Source < 0) or (IndexNode < 0) or
     ((CountNode >= 0) and (Tree^.Nodes[CountNode].NextSibling >= 0)) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  D := DynArrayOperandDesc(Source);
  if D < 0 then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  if not EnsureHeapArena(Node) then
    Exit;
  ElemSize := Descs[Descs[D].Target].Size;
  if ElemSize < 1 then
    ElemSize := 1;
  while (Source >= 0) and (Tree^.Nodes[Source].Kind = akExpression) do
    Source := Tree^.Nodes[Source].LastChild;
  Designator(Source, D2, Writable);
  if Failure <> ceNone then
    Exit;
  EmitLoadAtRax(ttInt64);              { mov rax, [rax]: вказівник на дані }
  Emit($50);                           { push: дані }
  Emit3($48, $85, $C0);                { test rax, rax }
  NilJump := Jump($0F, $84);           { je: nil - довжина 0 }
  Emit4($48, $8B, $40, $F8);           { mov rax, [rax-8] }
  Land(NilJump);
  Emit($50);                           { push: довжина }
  E := Expression(IndexNode);          { rax = Index }
  if Failure <> ceNone then
    Exit;
  Emit($50);                           { push: Index }
  if CountNode >= 0 then
  begin
    E := Expression(CountNode);        { rax = Count }
    if Failure <> ceNone then
      Exit;
  end
  else
    Emit2($31, $C0);                   { xor eax, eax: без Count - порожній }
  Emit3($49, $89, $C1);                { mov r9, rax: Count }
  Emit2($41, $58);                     { pop r8: Index }
  Emit($59);                           { pop rcx: довжина }
  Emit($5A);                           { pop rdx: дані }
  Emit3($4D, $85, $C0);                { test r8, r8 }
  IdxNeg := Jump($0F, $89);            { jns: Index >= 0 }
  Emit3($45, $31, $C0);                { xor r8d, r8d }
  Land(IdxNeg);
  Emit3($49, $39, $C8);                { cmp r8, rcx: Index < Length? }
  IdxOk := Jump($0F, $82);             { jb }
  Emit3($45, $31, $C9);                { xor r9d, r9d: Count = 0 }
  IdxOkDone := Jump($E9, 0);
  Land(IdxOk);
  Emit3($4C, $29, $C1);                { sub rcx, r8: лишок }
  Emit3($49, $39, $C9);                { cmp r9, rcx }
  SkipClamp := Jump($0F, $86);         { jbe: Count <= лишок }
  Emit3($49, $89, $C9);                { mov r9, rcx }
  Land(SkipClamp);
  Land(IdxOkDone);
  Emit3($49, $89, $D2);                { mov r10, rdx: дані }
  Emit3($4D, $89, $C3);                { mov r11, r8: Index }
  { Байтів: 8 заголовка + Count * розмір елемента, до 8. }
  Emit3($4C, $89, $CA);                { mov rdx, r9 }
  if ElemSize > 1 then
  begin
    if ElemSize <= 127 then
      Emit4($48, $6B, $D2, ElemSize)
    else
    begin
      Emit3($48, $69, $D2);
      EmitNumber(ElemSize, 4);
    end;
  end;
  Emit4($48, $83, $C2, 8);             { add rdx, 8 }
  Emit4($48, $83, $C2, 7);             { add rdx, 7 }
  Emit4($48, $83, $E2, $F8);           { and rdx, -8 }
  Emit2($41, $51);                     { push r9: Count }
  EmitLoad(ttInt64, plGlobal, HeapUsedSlot, 0);  { rax := зайнято }
  Emit3($49, $89, $C0);                { mov r8, rax }
  Emit3($49, $89, $D1);                { mov r9, rdx }
  Emit3($4D, $01, $C1);                { add r9, r8 }
  Emit3($49, $81, $F9);                { cmp r9, imm32 }
  EmitNumber(KISTOCHKA_HEAP_ARENA, 4);
  OverflowJump := Jump($0F, $87);      { ja: купа скінчилась }
  Emit3($4D, $89, $8F);                { mov [r15+HeapUsedSlot], r9 }
  EmitNumber(LongWord(HeapUsedSlot), 4);
  EmitAddress(plGlobal, HeapArenaDisp, 0);
  Emit3($4C, $01, $C0);                { add rax, r8: адреса заголовка }
  Emit2($41, $59);                     { pop r9: Count }
  Emit3($4C, $89, $08);                { mov [rax], r9: довжина }
  Emit4($48, $8D, $50, 8);             { lea rdx, [rax+8]: нові дані }
  Emit3($4C, $89, $C9);                { mov rcx, r9 }
  if ElemSize > 1 then
  begin
    if ElemSize <= 127 then
      Emit4($48, $6B, $C9, ElemSize)
    else
    begin
      Emit3($48, $69, $C9);
      EmitNumber(ElemSize, 4);
    end;
  end;
  Emit3($4C, $89, $D6);                { mov rsi, r10 }
  if ElemSize > 1 then
  begin
    if ElemSize <= 127 then
      Emit4($4D, $6B, $DB, ElemSize)   { imul r11, r11, imm8 }
    else
    begin
      Emit3($4D, $69, $DB);
      EmitNumber(ElemSize, 4);
    end;
  end;
  Emit3($4C, $01, $DE);                { add rsi, r11 }
  Emit3($48, $89, $D7);                { mov rdi, rdx }
  Emit2($F3, $A4);                     { rep movsb }
  Emit3($48, $89, $D0);                { mov rax, rdx: результат }
  DoneJump := Jump($E9, 0);
  Land(OverflowJump);
  Emit($B8);
  EmitNumber(1, 4);
  EmitExit;
  Land(DoneJump);
  DynArrayCopy := ExprOfDesc(D);
  DynArrayCopy.IsConst := False;
end;

{ Значення лишається в rax. }
function Expression(Node: TAstNodeId): TExpr;
var
  Kind: TAstNodeKind;
  Operation, Routine: LongInt;
  Symbol: TSymbol;
  Callee: TAstNodeId;
  Folded: TExpr;
  Writable: Boolean;
begin
  Expression := ConstExprOf(ecS, 0);
  if (Failure <> ceNone) or (Node < 0) then
    Exit;
  if TryConst(Node, Folded) then
  begin
    if Failure = ceNone then
    begin
      LoadImmediate(0, Folded.Value);
      Expression := Folded;
    end;
    Exit;
  end;
  if Failure <> ceNone then
    Exit;

  Kind := Tree^.Nodes[Node].Kind;
  Operation := Tree^.Nodes[Node].OperatorCode;

  case Kind of
    { Значення виразу - останній нащадок обгортки. }
    akExpression:
      if Operation = Ord(tkLBracket) then
        { Нестала множина: у цій підмножині множина завжди стала. }
        Fail(ceUnsupported, Node)
      else
        Expression := Expression(Tree^.Nodes[Node].LastChild);

    akSetLiteral:
      begin
        { Множина як значення: стала маска. Несталі елементи
          відхиляємо - у цій підмножині множина завжди стала. }
        if TryConst(Node, Folded) then
          Expression := Folded
        else
          Fail(ceUnsupported, Node);
      end;

    akIdentifier:
      if FindSymbol(Node, Symbol) then
      begin
        if Symbol.IsConst then
          Fail(ceUnsupported, Node)
        else if Symbol.TypeId <> ttNone then
        begin
          EmitLoad(StoreType(Symbol.Desc), Symbol.Place, Symbol.Displacement,
            Symbol.Level);
          Expression := ExprOfDesc(Symbol.Desc);
        end
        else if IsPointerDesc(Symbol.Desc) or IsAnsiDesc(Symbol.Desc) or
           IsUnicodeDesc(Symbol.Desc) then
        begin
          { Значення змінної-рядка - вказівник на її дані (для UnicodeString
            це той самий вказівник, що й для AnsiString, лише елемент
            16-бітний). Читання тут нічого не перекодовує, тож гілка та
            сама; довжину й елементи UnicodeString поки не рахуємо. }
          EmitLoad(ttInt64, Symbol.Place, Symbol.Displacement, Symbol.Level);
          Expression := ExprOfDesc(Symbol.Desc);
        end
        else
          Fail(ceTypeMismatch, Node);
      end
      else
      begin
        { Функція без аргументів викликається самим іменем. }
        if BuiltinIs(Node, 'paramcount') then
        begin
          if Target <> ctLinux then
            Fail(ceUnsupported, Node)
          else
          begin
            EmitParamCount;
            Expression := ExprOfType(ttLongInt);
          end;
          Exit;
        end;
        if BuiltinIs(Node, 'ioresult') then
        begin
          if Target <> ctLinux then
            Fail(ceUnsupported, Node)
          else
          begin
            Emit3($49, $8B, $87);          { mov rax, [r15+IoResultSlot] }
            EmitNumber(LongWord(IoResultSlot), 4);
            Emit3($49, $C7, $87);          { mov qword [r15+IoResultSlot], 0 }
            EmitNumber(LongWord(IoResultSlot), 4);
            EmitNumber(0, 4);
            Expression := ExprOfType(ttLongInt);
          end;
          Exit;
        end;
        Routine := CalledRoutine(Node);
        if Routine < 0 then
          Fail(ceUnknownName, Node)
        else if not Routines[Routine].IsFunction then
          Fail(ceTypeMismatch, Node)
        else if Routines[Routine].ResultByRef then
        begin
          MaterializeResult(Routine, -1, Node);
          Expression := ExprOfDesc(Routines[Routine].ResultDesc);
        end
        else
        begin
          Invoke(Routine, -1, Node);
          Expression := ExprOfDesc(Routines[Routine].ResultDesc);
        end;
      end;

    akCallExpression:
      begin
        Callee := Tree^.Nodes[Node].FirstChild;
        if BuiltinNameIs(Callee, 'copy') then
        begin
          { Copy для AnsiString обчислюється в будь-якому виразі: блок
            результату береться з тимчасової арени, а не з місця
            призначення. ShortString лишається на шляху призначення: там
            Copy пише прямо в нього, і окремий буфер зробив би два Copy в
            одному виразі тихо залежними один від одного. }
          if AnsiOperandDesc(Node) >= 0 then
          begin
            if EmitAnsiOperand(Node) then
              Expression := ExprOfDesc(AnsiStringDesc(Node))
            else
            begin
              if Failure = ceNone then
                Fail(ceTypeMismatch, Node);
              Exit;
            end;
          end
          else if DynArrayOperandDesc(Tree^.Nodes[Callee].NextSibling) >= 0 then
            Expression := DynArrayCopy(Node, Callee)
          else if CopySourceIsShortString(Node) then
          begin
            { Copy(ShortString, ...) як значення: блок ShortString[255] із
              тимчасової арени, адреса в rax. }
            EmitStringOperandAddress(Node);
            if Failure = ceNone then
              Expression := StringValueExpr(Node);
          end
          else
          begin
            Fail(ceUnsupported, Node);
            Exit;
          end;
        end
        else if BuiltinNameIs(Callee, 'pos') then
          Expression := PosExpr(Node, Callee)
        else if BuiltinNameIs(Callee, 'stringofchar') then
          Expression := StringOfCharExpr(Node, Callee)
        else if BuiltinNameIs(Callee, 'paramstr') then
          Expression := EmitParamStr(Node, Callee)
        else if NameIs(Callee, 'ord') or NameIs(Callee, 'chr') or
           BuiltinNameIs(Callee, 'low') or BuiltinNameIs(Callee, 'high') or
           BuiltinNameIs(Callee, 'length') or BuiltinNameIs(Callee, 'assigned') or
           BuiltinNameIs(Callee, 'odd') or BuiltinNameIs(Callee, 'abs') then
          Expression := Intrinsic(Node, Callee)
        else if BuiltinNameIs(Callee, 'comparebyte') then
          Expression := CompareByteExpr(Node, Callee)
        else if IsAnsiCastName(Callee) then
          Expression := AnsiCastExpr(Node, Callee)
        else if IsCastTarget(TypeByName(Tree^.Nodes[Callee].StartOffset,
          NodeLength(Callee))) or
          { Власний перелік: ім'я є в UserTypes і його вид - dkEnum. }
          ((FindUserType(Tree^.Nodes[Callee].StartOffset,
             NodeLength(Callee)) >= 0) and
           (Descs[UserTypes[FindUserType(Tree^.Nodes[Callee].StartOffset,
              NodeLength(Callee))].Desc].Kind = dkEnum)) then
          Expression := CastExpression(Node, Callee)
        else if CastPointerDesc(Callee) >= 0 then
          Expression := PointerCast(Node, Callee, CastPointerDesc(Callee))
        else
        begin
          Routine := IndirectRoutine(Callee);
          if Routine < 0 then
            Routine := CalledRoutine(Callee);
          if Routine < 0 then
            Fail(ceUnknownName, Node)
          else if not Routines[Routine].IsFunction then
            Fail(ceTypeMismatch, Node)
          else if Routines[Routine].ResultByRef then
          begin
            MaterializeResult(Routine, Tree^.Nodes[Callee].NextSibling, Node);
            Expression := ExprOfDesc(Routines[Routine].ResultDesc);
          end
          else
          begin
            Invoke(Routine, Tree^.Nodes[Callee].NextSibling, Node);
            Expression := ExprOfDesc(Routines[Routine].ResultDesc);
          end;
        end;
      end;

    akStringLiteral:
      begin
        Routine := PoolAddLiteral(Node);
        if Failure = ceNone then
          LoadPoolAddress(Routine, Node);
        Expression := ExprOfDesc(PointerTo(Ord(ttChar), Node));
      end;

    akUnaryExpression:
      Expression := Unary(Node, Operation);

    akBinaryExpression:
      Expression := Binary(Node, Operation);

    { Дійсний літерал: Double не підтримано, тож відмова. Сюди не
      доходить, коли TryConst уже відмовив: Expression тоді вийшов вище. }
    akRealLiteral:
      Fail(ceUnsupported, Node);

    akFieldExpression, akIndexExpression, akDereferenceExpression:
      begin
        Designator(Node, Routine, Writable);
        Expression := LoadValue(Routine, Node);
      end;
  else
    Fail(ceUnsupported, Node);
  end;
end;

{ ---------- оператори ---------- }

procedure Statement(Node: TAstNodeId); forward;

procedure StoreTo(const Symbol: TSymbol);
begin
  EmitStore(Symbol.TypeId, Symbol.Place, Symbol.Displacement, Symbol.Level);
end;

{ Inc(x) / Inc(x, n) і Dec над будь-яким цілим місцем. }
procedure IncDec(Node, Callee, Argument: TAstNodeId; Decrement: Boolean);
var
  Step, Target: TAstNodeId;
  D, PtrSize: LongInt;
  Writable: Boolean;
  E: TExpr;
  T: TTypeId;
begin
  if (Argument < 0) or (Tree^.Nodes[Argument].Kind <> akExpression) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  Step := Tree^.Nodes[Argument].NextSibling;
  if (Step >= 0) and (Tree^.Nodes[Step].NextSibling >= 0) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Target := Tree^.Nodes[Argument].LastChild;
  if ((Tree^.Nodes[Target].Kind = akIdentifier) and
      (Text[Tree^.Nodes[Target].StartOffset] = '(')) or
     not IsDesignatorNode(Target) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  Designator(Target, D, Writable);
  if Failure <> ceNone then
    Exit;
  PtrSize := 0;
  if IsPointerDesc(D) and (Descs[D].Target >= 0) then
  begin
    { Inc(P) / Inc(P, N) рухає вказівник на розмір цілі. }
    T := ttInt64;
    PtrSize := Descs[Descs[D].Target].Size;
  end
  else
    T := ScalarOf(D);
  if (not Writable) or ((PtrSize = 0) and not IsInteger(T)) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  Emit($50);                             { push rax: адреса }
  EmitLoadAtRax(T);
  if Step >= 0 then
  begin
    Emit($50);                           { push rax: значення }
    E := Expression(Step);
    if Failure <> ceNone then
      Exit;
    { Крок може бути беззнаковим: `Inc(Cursor, BlockBytes)`, де обидва -
      PtrUInt, - це звичайний код wsm.kheap. Додавання в регістрі від
      знаковості не залежить (той самий бітовий результат), тож ecU тут
      такий самий придатний, як ecS; відмовляємо лише на нечисловому. }
    if (E.Cls <> ecS) and (E.Cls <> ecU) then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
    if PtrSize > 1 then
    begin
      Emit3($48, $69, $C0);              { imul rax, rax, розмір цілі }
      EmitNumber(PtrSize, 4);
    end;
    Emit3($48, $89, $C2);                { mov rdx, rax }
    Emit($58);                           { pop rax }
    if Decrement then
      Emit3($48, $29, $D0)               { sub rax, rdx }
    else
      Emit3($48, $01, $D0);              { add rax, rdx }
  end
  else if PtrSize > 1 then
  begin
    if Decrement then
      Emit2($48, $2D)                    { sub rax, розмір цілі }
    else
      Emit2($48, $05);                   { add rax, розмір цілі }
    EmitNumber(PtrSize, 4);
  end
  else if Decrement then
    Emit4($48, $83, $E8, $01)            { sub rax, 1 }
  else
    Emit4($48, $83, $C0, $01);           { add rax, 1 }
  Emit($59);                             { pop rcx }
  EmitStoreAtRcx(T);
end;

{ `P^` на нетипізованому Pointer: розіменування не має типу, але адреса -
  це значення самого P. Саме так Move і FillChar отримують буфер у ядрі. }
function UntypedPointerDeref(Node: TAstNodeId): Boolean;
var
  Base: TAstNodeId;
  Symbol: TSymbol;
begin
  UntypedPointerDeref := False;
  if (Node < 0) or (Tree^.Nodes[Node].Kind <> akDereferenceExpression) then
    Exit;
  Base := Tree^.Nodes[Node].FirstChild;
  if (Base < 0) or (Tree^.Nodes[Base].Kind <> akIdentifier) then
    Exit;
  if not FindSymbol(Base, Symbol) then
    Exit;
  UntypedPointerDeref := IsPointerDesc(Symbol.Desc) and
    (Descs[Symbol.Desc].Target < 0);
end;

{ CompareByte(Buf1, Buf2, Len): лексикографічне порівняння Len байтів, як у
  FPC (System.CompareByte). Перші два аргументи - за посиланням (const), тож
  беремо їхні адреси; третій - довжина. Повертає Byte(a[i]) - Byte(b[i]) на
  першому розбіжному байті, 0 - коли всі Len байтів рівні.
  Стіна: wsm_komora_read.pas:731 (перевірка впорядкованості ключів індексу). }
function CompareByteExpr(Node, Callee: TAstNodeId): TExpr;
var
  A1, A2, A3, Inner: TAstNodeId;
  D: LongInt;
  Writable: Boolean;
  Loop, Diff, Done, SkipDiff: LongInt;
begin
  CompareByteExpr := ExprOfType(ttInt64);
  CompareByteExpr.IsConst := False;
  A1 := Tree^.Nodes[Callee].NextSibling;
  A2 := -1;
  A3 := -1;
  if A1 >= 0 then
    A2 := Tree^.Nodes[A1].NextSibling;
  if A2 >= 0 then
    A3 := Tree^.Nodes[A2].NextSibling;
  if (A1 < 0) or (A2 < 0) or (A3 < 0) or (Tree^.Nodes[A3].NextSibling >= 0) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  ExpressionFor(A3, ttLongInt);          { довжина }
  if Failure <> ceNone then
    Exit;
  Emit($50);                             { push rax: Len }
  Inner := A1;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  if UntypedPointerDeref(Inner) then
    Expression(Tree^.Nodes[Inner].FirstChild)
  else
    Designator(Inner, D, Writable);
  if Failure <> ceNone then
    Exit;
  Emit($50);                             { push rax: адреса першого }
  Inner := A2;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  if UntypedPointerDeref(Inner) then
    Expression(Tree^.Nodes[Inner].FirstChild)
  else
    Designator(Inner, D, Writable);
  if Failure <> ceNone then
    Exit;
  Emit3($48, $89, $C6);                  { mov rsi, rax: другий буфер }
  Emit($59);                             { pop rcx: перший буфер }
  Emit3($48, $89, $CF);                  { mov rdi, rcx: перший }
  Emit($59);                             { pop rcx: довжина }
  Emit2($31, $C0);                       { xor eax, eax: рівні }
  Emit3($48, $85, $C9);                  { test rcx, rcx }
  Done := Jump($0F, $84);                { jz done }
  Loop := Size;
  Emit3($0F, $B6, $17);                  { movzx edx, byte [rdi] }
  Emit4($44, $0F, $B6, $06);             { movzx r8d, byte [rsi] }
  Emit3($44, $29, $C2);                  { sub edx, r8d }
  Diff := Jump($0F, $85);                { jnz diff }
  Emit3($48, $FF, $C7);                  { inc rdi }
  Emit3($48, $FF, $C6);                  { inc rsi }
  Emit3($48, $FF, $C9);                  { dec rcx }
  JumpBack($0F, $85, Loop);              { jnz loop }
  SkipDiff := Jump($E9, 0);              { jmp done: усі байти рівні }
  Land(Diff);
  Emit2($89, $D0);                       { mov eax, edx: різниця байтів }
  Land(SkipDiff);
  Land(Done);
end;

{ ---------- вбудовані Write і WriteLn ---------- }

{ Записати Length байтів за адресою в rsi у WriteFd: write(fd, rsi, Length). }
procedure EmitWriteSyscall(Length: LongInt);
begin
  Emit($BA); EmitNumber(QWord(Length), 4);   { mov edx, Length }
  Emit($BF); EmitNumber(QWord(WriteFd), 4);  { mov edi, WriteFd }
  Emit($B8); EmitNumber(1, 4);               { mov eax, 1 - write }
  Emit2($0F, $05);                           { syscall }
end;

{ Літерал уже в пулі: rax - його адреса, довжина відома з пулу. }
procedure EmitWriteLiteral(Node: TAstNodeId);
var
  Offset, Length: LongInt;
begin
  Offset := PoolAddLiteral(Node);
  if Failure <> ceNone then
    Exit;
  Length := PoolLength - Offset - 1;         { пул дописує нуль у кінець }
  LoadPoolAddress(Offset, Node);
  if Failure <> ceNone then
    Exit;
  Emit3($48, $89, $C6);                      { mov rsi, rax }
  EmitWriteSyscall(Length);
end;

{ rax - ціле; друкуємо десятковим, як FPC для знакових типів. Буфер на 40
  байтів на стеку, цифри пишемо з кінця назад, потім один write. }
{ rax - ціле; друкуємо десятковим. Signed=False - беззнакове: тоді старший
  біт це звичайна цифра, а не мінус. Саме так FPC друкує QWord:
  18446744073709551615, а не -1. }
procedure EmitWriteInteger(Signed: Boolean);
var
  Positive, Digits, WriteStart: LongInt;
begin
  Emit4($48, $83, $EC, 40);                  { sub rsp, 40 }
  Emit4($4C, $8D, $4C, $24); Emit(40);       { lea r9, [rsp+40] - кінець буфера }
  Emit3($4D, $89, $C8);                      { mov r8, r9 }
  Emit3($45, $31, $DB);                      { xor r11d, r11d - знак не потрібен }
  if Signed then
  begin
    Emit3($48, $85, $C0);                    { test rax, rax }
    Positive := Jump($0F, $89);              { jns - число додатне }
    Emit3($48, $F7, $D8);                    { neg rax }
    Emit2($41, $BB); EmitNumber(1, 4);       { mov r11d, 1 }
    Land(Positive);
  end;
  Emit3($48, $C7, $C1); EmitNumber(10, 4);   { mov rcx, 10 }
  Digits := Size;
  Emit2($31, $D2);                           { xor edx, edx }
  Emit3($48, $F7, $F1);                      { div rcx: rax - частка, rdx - остача }
  Emit3($80, $C2, 48);                       { add dl, '0' }
  Emit3($49, $FF, $C9);                      { dec r9 }
  Emit3($41, $88, $11);                      { mov [r9], dl }
  Emit3($48, $85, $C0);                      { test rax, rax }
  JumpBack($0F, $85, Digits);                { jnz - ще є цифри }
  Emit3($45, $85, $DB);                      { test r11d, r11d }
  WriteStart := Jump($0F, $84);              { jz - мінус не потрібен }
  Emit3($49, $FF, $C9);                      { dec r9 }
  Emit4($41, $C6, $01, 45);                  { mov byte [r9], '-' }
  Land(WriteStart);
  Emit3($4C, $89, $CE);                      { mov rsi, r9 - початок цифр }
  Emit3($4C, $89, $C2);                      { mov rdx, r8 - кінець буфера }
  Emit3($48, $29, $F2);                      { sub rdx, rsi - довжина }
  Emit($BF); EmitNumber(QWord(WriteFd), 4);               { mov edi, WriteFd }
  Emit($B8); EmitNumber(1, 4);               { mov eax, 1 }
  Emit2($0F, $05);                           { syscall }
  Emit4($48, $83, $C4, 40);                  { add rsp, 40 }
end;

{ rax - адреса ShortString; довжина лежить у байті [0], як у FPC. }
procedure EmitWriteShortString;
begin
  Emit3($0F, $B6, $10);                      { movzx edx, byte [rax] }
  Emit3($48, $FF, $C0);                      { inc rax - байти йдуть за [0] }
  Emit3($48, $89, $C6);                      { mov rsi, rax }
  Emit($BF); EmitNumber(QWord(WriteFd), 4);               { mov edi, WriteFd }
  Emit($B8); EmitNumber(1, 4);               { mov eax, 1 }
  Emit2($0F, $05);                           { syscall }
end;

{ rax - вказівник на дані AnsiString; довжина лежить у заголовку перед ними
  ([rax-8]). nil - порожній рядок: FPC тоді не пише нічого. }
procedure EmitWriteAnsiString;
var
  Skip: LongInt;
begin
  Emit3($48, $85, $C0);                      { test rax, rax }
  Skip := Jump($0F, $84);                    { je Skip - nil }
  Emit4($48, $8B, $50, $F8);                 { mov rdx, [rax-8] }
  Emit3($48, $89, $C6);                      { mov rsi, rax }
  Emit($BF); EmitNumber(QWord(WriteFd), 4);               { mov edi, WriteFd }
  Emit($B8); EmitNumber(1, 4);               { mov eax, 1 - write }
  Emit2($0F, $05);                           { syscall }
  Land(Skip);
end;

{ rax - адреса PChar: рядок закінчується нулем, як у FPC. Довжину беремо
  з самого рядка, бо Write(PChar) у FPC пише байти до першого #0. }
procedure EmitWritePChar;
var
  Again, Done: LongInt;
begin
  Emit3($48, $89, $C6);                      { mov rsi, rax - початок рядка }
  Emit2($31, $D2);                           { xor edx, edx - довжина }
  Again := Size;
  Emit4($80, $3C, $16, 0);                   { cmp byte [rsi+rdx], 0 }
  Done := Jump($0F, $84);                    { je - рядок скінчився }
  Emit3($48, $FF, $C2);                      { inc rdx }
  JumpBack($E9, 0, Again);                   { jmp - наступний байт }
  Land(Done);
  Emit($BF); EmitNumber(QWord(WriteFd), 4);               { mov edi, WriteFd }
  Emit($B8); EmitNumber(1, 4);               { mov eax, 1 - write }
  Emit2($0F, $05);                           { syscall }
end;

{ rax - символ у al; друкуємо один байт із стека. }
procedure EmitWriteChar;
begin
  Emit4($48, $83, $EC, 8);                   { sub rsp, 8 }
  Emit3($88, $04, $24);                      { mov [rsp], al }
  Emit3($48, $89, $E6);                      { mov rsi, rsp }
  Emit($BA); EmitNumber(1, 4);               { mov edx, 1 }
  Emit($BF); EmitNumber(QWord(WriteFd), 4);               { mov edi, WriteFd }
  Emit($B8); EmitNumber(1, 4);               { mov eax, 1 }
  Emit2($0F, $05);                           { syscall }
  Emit4($48, $83, $C4, 8);                   { add rsp, 8 }
end;

{ rax - Boolean (0 або 1, як у FPC); FPC друкує TRUE або FALSE. Обидві
  сталі кладемо в пул рядків і вибираємо перевіркою молодшого байта. }
procedure EmitWriteBoolean(Node: TAstNodeId);
var
  TrueOffset, FalseOffset, IsFalse, Done: LongInt;
begin
  TrueOffset := PoolBegin;
  PoolByte(Ord('T'), Node);
  PoolByte(Ord('R'), Node);
  PoolByte(Ord('U'), Node);
  PoolByte(Ord('E'), Node);
  PoolByte(0, Node);
  FalseOffset := PoolBegin;
  PoolByte(Ord('F'), Node);
  PoolByte(Ord('A'), Node);
  PoolByte(Ord('L'), Node);
  PoolByte(Ord('S'), Node);
  PoolByte(Ord('E'), Node);
  PoolByte(0, Node);
  if Failure <> ceNone then
    Exit;
  Emit2($84, $C0);                         { test al, al }
  IsFalse := Jump($0F, $84);               { jz - FALSE }
  LoadPoolAddress(TrueOffset, Node);
  if Failure <> ceNone then
    Exit;
  Emit3($48, $89, $C6);                    { mov rsi, rax }
  Emit($BA); EmitNumber(4, 4);             { mov edx, 4 }
  Done := Jump($E9, 0);                    { jmp - кінець }
  Land(IsFalse);
  LoadPoolAddress(FalseOffset, Node);
  if Failure <> ceNone then
    Exit;
  Emit3($48, $89, $C6);                    { mov rsi, rax }
  Emit($BA); EmitNumber(5, 4);             { mov edx, 5 }
  Land(Done);
  Emit($BF); EmitNumber(QWord(WriteFd), 4);  { mov edi, WriteFd }
  Emit($B8); EmitNumber(1, 4);             { mov eax, 1 - write }
  Emit2($0F, $05);                         { syscall }
end;

procedure EmitWriteNewLine(Node: TAstNodeId);
var
  Offset: LongInt;
begin
  Offset := PoolBegin;
  PoolByte(10, Node);
  PoolByte(0, Node);
  if Failure <> ceNone then
    Exit;
  LoadPoolAddress(Offset, Node);
  if Failure <> ceNone then
    Exit;
  Emit3($48, $89, $C6);                      { mov rsi, rax }
  EmitWriteSyscall(1);
end;

{ Дескриптор результату, якщо Node - прямий виклик підпрограми, чий
  результат повертається прихованим вказівником; інакше -1. Потрібен там,
  де вираз читають не за типом, а за місцем: Write і WriteLn беруть
  ShortString адресою блока, а не значенням. }
function ByRefCallResultDesc(Node: TAstNodeId): LongInt;
var
  Callee, Routine: LongInt;
begin
  ByRefCallResultDesc := -1;
  if Node < 0 then
    Exit;
  if Tree^.Nodes[Node].Kind = akCallExpression then
  begin
    Callee := Tree^.Nodes[Node].FirstChild;
    if Callee < 0 then
      Exit;
  end
  else if Tree^.Nodes[Node].Kind = akIdentifier then
    Callee := Node
  else
    Exit;
  Routine := CalledRoutine(Callee);
  if (Routine >= 0) and Routines[Routine].ResultByRef then
    ByRefCallResultDesc := Routines[Routine].ResultDesc;
end;

{ Write(a, b, ...) і WriteLn(a, b, ...). Кожен аргумент друкується окремо,
  як у FPC: рядок - своїми байтами, ShortString - довжиною з [0], ціле -
  десятковим, Char - одним байтом. WriteLn дописує #10. }
procedure WriteStatement(Node, Callee, Argument: TAstNodeId);
var
  Arg, Inner: TAstNodeId;
  D: LongInt;
  Writable: Boolean;
  E: TExpr;
begin
  if Target <> ctLinux then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  WriteFd := 1;
  Arg := Argument;
  { Перший аргумент може бути файлом виводу: WriteLn(StdErr, X). StdErr і
    StdOut - це Text-змінні RTL, а Text у підмножині немає, тож як звичайний
    вираз ім'я дійшло б до Designator і дало б ceUnknownName. Приймаємо саме
    ці два імені тут, як імена файлів, і пишемо в їхні дескриптори. }
  if Arg >= 0 then
  begin
    Inner := Arg;
    while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
      Inner := Tree^.Nodes[Inner].LastChild;
    if (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akIdentifier) then
    begin
      if NameIs(Inner, 'stderr') or NameIs(Inner, 'stdout') then
      begin
        if NameIs(Inner, 'stderr') then
          WriteFd := 2;
        Arg := Tree^.Nodes[Arg].NextSibling;
      end;
    end;
  end;
  while (Arg >= 0) and (Failure = ceNone) do
  begin
    Inner := Arg;
    while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
      Inner := Tree^.Nodes[Inner].LastChild;
    if Inner < 0 then
    begin
      Fail(ceUnsupported, Arg);
      Exit;
    end;
    if Tree^.Nodes[Inner].Kind = akStringLiteral then
      EmitWriteLiteral(Inner)
    else if IsDesignatorNode(Inner) then
    begin
      Designator(Inner, D, Writable);
      if Failure <> ceNone then
        Exit;
      if Descs[D].ShortStr then
        EmitWriteShortString
      else if IsAnsiDesc(D) then
      begin
        EmitLoadAtRax(ttInt64);                { rax: вказівник на дані }
        EmitWriteAnsiString;
      end
      else if IsPointerDesc(D) and (Descs[D].Target = Ord(ttChar)) then
      begin
        { PChar: адреса рядка в rax, довжина - до першого нуля. }
        EmitLoadAtRax(StoreType(D));
        EmitWritePChar;
      end
      else if Descs[D].Kind in [dkScalar, dkEnum] then
      begin
        EmitLoadAtRax(StoreType(D));
        if ScalarOf(D) = ttBoolean then
          EmitWriteBoolean(Arg)
        else if ScalarOf(D) = ttChar then
          EmitWriteChar
        else
          EmitWriteInteger(not IsUnsignedScalar(ScalarOf(D)));
      end
      else
        Fail(ceUnsupported, Arg);
    end
    else
    begin
      { Виклик із результатом-ShortString: rax - адреса блока з довжиною в
        [0], як у змінної, тож друкуємо його тим самим шляхом. }
      D := ByRefCallResultDesc(Inner);
      E := Expression(Inner);
      if Failure <> ceNone then
        Exit;
      if (D >= 0) and Descs[D].ShortStr then
        EmitWriteShortString
      else if (E.Desc >= 0) and Descs[E.Desc].ShortStr then
        { Конкатенація: rax - адреса блока з довжиною в [0], як у змінної. }
        EmitWriteShortString
      else if E.Cls = ecB then
        EmitWriteBoolean(Arg)
      else if E.Cls = ecC then
        EmitWriteChar
      else if (E.Cls = ecP) and (E.Desc >= 0) and IsAnsiDesc(E.Desc) then
        EmitWriteAnsiString
      else if (E.Cls = ecP) and (E.Desc >= 0) and
              (Descs[E.Desc].Target = Ord(ttChar)) then
        EmitWritePChar
      else if (E.Cls = ecS) or (E.Cls = ecU) then
      begin
        ExtendRaxTo(E.TypeId);
        EmitWriteInteger(E.Cls <> ecU);
      end
      else
        Fail(ceUnsupported, Arg);
    end;
    Arg := Tree^.Nodes[Arg].NextSibling;
  end;
  if (Failure = ceNone) and NameIs(Callee, 'writeln') then
    EmitWriteNewLine(Node);
end;

{ Val(S, V, Code): розібрати ціле число з рядка. FPC 3.3.1: пропускає
  провідні пробіли, знак +/-, префікс $ або 0x для шістнадцяткових. Вихід за
  межі цілі - Code := позиція цифри, що переповнила (з 1), і V := 0; шістнадцяткове
  значення загортається в розрядність цілі ($FFFFFFFF у LongInt дає -1), а за
  розрядність - така сама відмова з позицією. Беззнаковій цілі '-' не можна:
  Code := позиція знака, V := 0. На першому нецифровому символі Code := його
  позиція (з 1) і V := 0; інакше Code := 0. 64-бітні цілі - відмова backend-у:
  накопичення в 64 бітах не ловить вихід за 2^63 без окремої арифметики.
  Стіна: ui/src/vy_events.pas:277 `Val(Copy(N, 2, Length(N)), F, Code)`. }
procedure ValStatement(Node, Argument: TAstNodeId);
var
  SArg, VArg, CArg, Inner: TAstNodeId;
  VSym, CSym: TSymbol;
  LSpace, LDigitLoop: LongInt;
  JAfterSpace1, JAfterSpace2, JSignCheck1, JSign1, JCheckPlus, JBase1,
  JBase2, JHex1, JHex2, JHex3, JHex4, JHex5, JHex6, JDigits1, JDigits2,
  JDigits3, JDigits4, JDigits5, JDigits6, JDigits7, JDigits8, JDigits9,
  JDigits10, JDigits11, JDigitsDone1, JDigitsDone2, JDigitsDone3,
  JDigitsDone4, JDigitsDone5, JHaveDigit, JNoNeg, JError, JDone: LongInt;
  JOverflow, JUnsignedSign, JHexCmp, JPosLimit, JNegDone, JNotHex: LongInt;
  TargetType: TTypeId;
  Signed: Boolean;
  PosLimit, NegLimit, HexLimit: QWord;
begin
  SArg := Argument;
  VArg := -1;
  CArg := -1;
  if SArg >= 0 then
    VArg := Tree^.Nodes[SArg].NextSibling;
  if VArg >= 0 then
    CArg := Tree^.Nodes[VArg].NextSibling;
  if (SArg < 0) or (VArg < 0) or (CArg < 0) or
     (Tree^.Nodes[CArg].NextSibling >= 0) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Inner := VArg;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  if (Inner < 0) or (Tree^.Nodes[Inner].Kind <> akIdentifier) or
     not FindSymbol(Inner, VSym) or VSym.IsConst then
  begin
    Fail(ceUnsupported, VArg);
    Exit;
  end;
  Inner := CArg;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  if (Inner < 0) or (Tree^.Nodes[Inner].Kind <> akIdentifier) or
     not FindSymbol(Inner, CSym) or CSym.IsConst then
  begin
    Fail(ceUnsupported, CArg);
    Exit;
  end;
  { Межі цілі з її типу: додатна - TypeMax, від'ємна - |TypeMin| для знакових,
    для беззнакових межа та сама, а '-' уже відмова на місці знака. Шістнадцяткові
    обмежені беззнаковим максимумом розрядності: так FPC загортає $FFFFFFFF у -1. }
  TargetType := StoreType(VSym.Desc);
  Signed := TargetType in [ttShortInt, ttSmallInt, ttLongInt];
  case TargetType of
    ttByte, ttChar, ttShortInt: HexLimit := 255;
    ttWord, ttSmallInt: HexLimit := 65535;
    ttLongWord, ttLongInt: HexLimit := 4294967295;
  else
    begin
      Fail(ceUnsupported, VArg);
      Exit;
    end;
  end;
  PosLimit := QWord(TypeMax(TargetType));
  if Signed then
    NegLimit := QWord(-TypeMin(TargetType))
  else
    NegLimit := PosLimit;
  JUnsignedSign := -1;
  if not EmitAnsiOperand(SArg) then
  begin
    Fail(ceTypeMismatch, SArg);
    Exit;
  end;
  Emit4($48, $8B, $48, $F8);             { mov rcx, [rax-8]: довжина }
  Emit2($31, $F6);                       { xor esi, esi: i }
  Emit2($31, $FF);                       { xor edi, edi: значення }
  Emit3($45, $31, $DB);                  { xor r11d, r11d: мінус }
  LSpace := Size;
  Emit3($48, $39, $CE);                  { cmp rsi, rcx }
  JAfterSpace1 := Jump($0F, $83);        { jae AfterSpace }
  Emit4($44, $0F, $B6, $14); Emit($30);  { movzx r10d, byte [rax+rsi] }
  Emit4($41, $83, $FA, 32);              { cmp r10d, ' ' }
  JAfterSpace2 := Jump($0F, $85);        { jne AfterSpace }
  Emit3($48, $FF, $C6);                  { inc rsi }
  JumpBack($E9, 0, LSpace);
  Land(JAfterSpace1);
  Land(JAfterSpace2);
  Emit3($48, $39, $CE);                  { cmp rsi, rcx }
  JDigits1 := Jump($0F, $83);            { jae Digits }
  Emit4($44, $0F, $B6, $14); Emit($30);  { movzx r10d, byte [rax+rsi] }
  Emit4($41, $83, $FA, 45);              { cmp r10d, '-' }
  JCheckPlus := Jump($0F, $85);          { jne CheckPlus }
  if not Signed then
    JUnsignedSign := Jump($E9, 0);       { беззнакова ціль: '-' - відмова на місці знака }
  Emit3($41, $BB, 1); EmitNumber(0, 3);  { mov r11d, 1 }
  Emit3($48, $FF, $C6);                  { inc rsi }
  JSign1 := Jump($E9, 0);                { jmp Base }
  Land(JCheckPlus);
  Emit4($41, $83, $FA, 43);              { cmp r10d, '+' }
  JBase1 := Jump($0F, $85);              { jne Base }
  Emit3($48, $FF, $C6);                  { inc rsi }
  Land(JSign1);
  Land(JBase1);
  Emit3($41, $B8, 10); EmitNumber(0, 3); { mov r8d, 10: основа }
  Emit3($48, $39, $CE);                  { cmp rsi, rcx }
  JDigits2 := Jump($0F, $83);            { jae Digits }
  Emit4($44, $0F, $B6, $14); Emit($30);  { movzx r10d, byte [rax+rsi] }
  Emit4($41, $83, $FA, 36);              { cmp r10d, '$' }
  JHex1 := Jump($0F, $85);               { jne Hex0 }
  Emit3($41, $B8, 16); EmitNumber(0, 3); { mov r8d, 16 }
  Emit3($48, $FF, $C6);                  { inc rsi }
  JDigits3 := Jump($E9, 0);              { jmp Digits }
  Land(JHex1);
  Emit4($41, $83, $FA, 48);              { cmp r10d, '0' }
  JDigits4 := Jump($0F, $85);            { jne Digits }
  Emit4($48, $8D, $56, 1);               { lea rdx, [rsi+1] }
  Emit3($48, $39, $CA);                  { cmp rdx, rcx }
  JDigits5 := Jump($0F, $83);            { jae Digits }
  Emit4($44, $0F, $B6, $14); Emit($10);  { movzx r10d, byte [rax+rdx] }
  Emit4($41, $83, $FA, 120);             { cmp r10d, 'x' }
  JHex2 := Jump($0F, $84);               { je SetHex }
  Emit4($41, $83, $FA, 88);              { cmp r10d, 'X' }
  JDigits6 := Jump($0F, $85);            { jne Digits }
  Land(JHex2);
  Emit3($41, $B8, 16); EmitNumber(0, 3); { mov r8d, 16 }
  Emit4($48, $83, $C6, 2);               { add rsi, 2 }
  Land(JDigits1);
  Land(JDigits2);
  Land(JDigits3);
  Land(JDigits4);
  Land(JDigits5);
  Land(JDigits6);
  Emit3($45, $31, $C9);                  { xor r9d, r9d: цифр ще нема }
  LDigitLoop := Size;
  Emit3($48, $39, $CE);                  { cmp rsi, rcx }
  JDigitsDone1 := Jump($0F, $83);        { jae DigitsDone }
  Emit4($44, $0F, $B6, $14); Emit($30);  { movzx r10d, byte [rax+rsi] }
  Emit3($44, $89, $D2);                  { mov edx, r10d }
  Emit3($83, $EA, 48);                   { sub edx, '0' }
  Emit3($83, $FA, 9);                    { cmp edx, 9 }
  JHaveDigit := Jump($0F, $86);          { jbe HaveDigit }
  Emit4($41, $83, $F8, 16);              { cmp r8d, 16 }
  JDigitsDone2 := Jump($0F, $85);        { jne DigitsDone }
  Emit3($44, $89, $D2);                  { mov edx, r10d }
  Emit3($83, $CA, 32);                   { or edx, 32 }
  Emit3($83, $EA, 87);                   { sub edx, 87: 'a' -> 10 }
  Emit3($83, $FA, 10);                   { cmp edx, 10 }
  JDigitsDone3 := Jump($0F, $82);        { jb DigitsDone }
  Emit3($83, $FA, 15);                   { cmp edx, 15 }
  JDigitsDone4 := Jump($0F, $87);        { ja DigitsDone }
  Land(JHaveDigit);
  Emit4($49, $0F, $AF, $F8);             { imul rdi, r8 }
  Emit3($48, $01, $D7);                  { add rdi, rdx }
  { Переповнення: r10 - межа для цієї основи й знака; вихід за неї - відмова
    з позицією поточної цифри (rsi+1), як у FPC. }
  Emit4($41, $83, $F8, 16);              { cmp r8d, 16 }
  JNotHex := Jump($0F, $85);             { jne Decimal }
  Emit2($49, $BA); EmitNumber(HexLimit, 8);   { mov r10, межа шістнадцяткових }
  JHexCmp := Jump($E9, 0);
  Land(JNotHex);
  Emit3($45, $85, $DB);                  { test r11d, r11d }
  JPosLimit := Jump($0F, $84);           { jz: додатне }
  Emit2($49, $BA); EmitNumber(NegLimit, 8);   { mov r10, межа від'ємного }
  JNegDone := Jump($E9, 0);
  Land(JPosLimit);
  Emit2($49, $BA); EmitNumber(PosLimit, 8);   { mov r10, межа додатного }
  Land(JNegDone);
  Land(JHexCmp);
  Emit3($4C, $39, $D7);                  { cmp rdi, r10 }
  JOverflow := Jump($0F, $87);           { ja: переповнення }
  Emit3($49, $FF, $C1);                  { inc r9 }
  Emit3($48, $FF, $C6);                  { inc rsi }
  JumpBack($E9, 0, LDigitLoop);
  Land(JDigitsDone1);
  Land(JDigitsDone2);
  Land(JDigitsDone3);
  Land(JDigitsDone4);
  Emit3($4D, $85, $C9);                  { test r9, r9 }
  JDigits8 := Jump($0F, $84);            { jz Error: цифр не було }
  Emit3($48, $39, $CE);                  { cmp rsi, rcx: рядок до кінця? }
  JDigits9 := Jump($0F, $85);            { jne Error: хвіст - помилка }
  Emit3($45, $85, $DB);                  { test r11d, r11d }
  JNoNeg := Jump($0F, $84);              { jz NoNeg }
  Emit3($48, $F7, $DF);                  { neg rdi }
  Land(JNoNeg);
  Emit3($48, $89, $F8);                  { mov rax, rdi }
  EmitStore(StoreType(VSym.Desc), VSym.Place, VSym.Displacement, VSym.Level);
  Emit2($31, $C0);                       { xor eax, eax: Code := 0 }
  EmitStore(StoreType(CSym.Desc), CSym.Place, CSym.Displacement, CSym.Level);
  JDone := Jump($E9, 0);
  Land(JDigits8);
  Land(JDigits9);
  Land(JOverflow);
  if JUnsignedSign >= 0 then
    Land(JUnsignedSign);
  Emit4($48, $8D, $46, 1);               { lea rax, [rsi+1]: позиція з 1 }
  Emit($50);                             { push rax }
  Emit2($31, $C0);                       { xor eax, eax: V := 0 }
  EmitStore(StoreType(VSym.Desc), VSym.Place, VSym.Displacement, VSym.Level);
  Emit($58);                             { pop rax }
  EmitStore(StoreType(CSym.Desc), CSym.Place, CSym.Displacement, CSym.Level);
  Land(JDone);
end;

{ Str(V, S): десятковий запис числа в AnsiString-змінну. Цифри будуються
  в буфері на стеку (як у WriteLn), потім копіюються в новий блок купи
  SetLength (заголовок 24 байти, лічильник посилань 1, довжина, дані й
  нуль) - так само, як робить SetLength(S, N). Від'ємне число отримує
  мінус. Ширини (третій аргумент) і ShortString-цілі поки немає - відмова.
  Стіна: ui/src/vy_faily_view.pas:91 `Str(V, Num)`. }
procedure StrStatement(Node, Argument: TAstNodeId);
var
  Arg1, Arg2, Inner: TAstNodeId;
  TargetDesc: LongInt;
  Writable: Boolean;
  E: TExpr;
  Digits, Positive, NoSign, Overflow, DoneJump: LongInt;
begin
  Arg1 := Argument;
  Arg2 := -1;
  if Arg1 >= 0 then
    Arg2 := Tree^.Nodes[Arg1].NextSibling;
  if (Arg1 < 0) or (Arg2 < 0) or (Tree^.Nodes[Arg2].NextSibling >= 0) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  if not EnsureHeapArena(Node) then
    Exit;
  Inner := Arg2;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  if (Inner < 0) or not IsDesignatorNode(Inner) then
  begin
    Fail(ceTypeMismatch, Arg2);
    Exit;
  end;
  Designator(Inner, TargetDesc, Writable);
  if Failure <> ceNone then
    Exit;
  if (TargetDesc < 0) or not IsAnsiDesc(TargetDesc) or not Writable then
  begin
    Fail(ceUnsupported, Arg2);
    Exit;
  end;
  Emit($50);                             { push rax: адреса слота цілі }
  E := Expression(Arg1);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(E.Cls) then
  begin
    Fail(ceTypeMismatch, Arg1);
    Exit;
  end;
  ExtendRaxTo(E.TypeId);
  Emit4($48, $83, $EC, 40);              { sub rsp, 40: буфер цифр }
  Emit4($4C, $8D, $4C, $24); Emit(40);   { lea r9, [rsp+40] - кінець }
  Emit3($4D, $89, $C8);                  { mov r8, r9 }
  Emit3($45, $31, $DB);                  { xor r11d, r11d: знак не потрібен }
  if E.Cls = ecS then
  begin
    Emit3($48, $85, $C0);                { test rax, rax }
    Positive := Jump($0F, $89);          { jns: додатне }
    Emit3($48, $F7, $D8);                { neg rax }
    Emit2($41, $BB); EmitNumber(1, 4);   { mov r11d, 1 }
    Land(Positive);
  end;
  Emit3($48, $C7, $C1); EmitNumber(10, 4);   { mov rcx, 10 }
  Digits := Size;
  Emit2($31, $D2);                       { xor edx, edx }
  Emit3($48, $F7, $F1);                  { div rcx: rax - частка, rdx - остача }
  Emit3($80, $C2, 48);                   { add dl, '0' }
  Emit3($49, $FF, $C9);                  { dec r9 }
  Emit3($41, $88, $11);                  { mov [r9], dl }
  Emit3($48, $85, $C0);                  { test rax, rax }
  JumpBack($0F, $85, Digits);            { jnz: ще є цифри }
  Emit3($45, $85, $DB);                  { test r11d, r11d }
  NoSign := Jump($0F, $84);              { jz: мінус не потрібен }
  Emit3($49, $FF, $C9);                  { dec r9 }
  Emit4($41, $C6, $01, 45);              { mov byte [r9], '-' }
  Land(NoSign);
  { rdi = початок цифр, rsi = довжина (r8 - r9). }
  Emit3($4C, $89, $CF);                  { mov rdi, r9 }
  Emit3($4C, $89, $C6);                  { mov rsi, r8 }
  Emit3($48, $29, $FE);                  { sub rsi, rdi }
  Emit3($48, $89, $F0);                  { mov rax, rsi }
  Emit4($48, $83, $C0, 25);              { add rax, 25: 24 + довжина + нуль }
  Emit4($48, $83, $C0, 7);               { add rax, 7 }
  Emit4($48, $83, $E0, $F8);             { and rax, -8 }
  Emit3($48, $89, $C2);                  { mov rdx, rax: розмір блока }
  EmitLoad(ttInt64, plGlobal, HeapUsedSlot, 0);  { rax := зайнято }
  Emit3($49, $89, $C0);                  { mov r8, rax }
  Emit3($49, $89, $D1);                  { mov r9, rdx }
  Emit3($4D, $01, $C1);                  { add r9, r8 }
  Emit3($49, $81, $F9);                  { cmp r9, imm32 }
  EmitNumber(KISTOCHKA_HEAP_ARENA, 4);
  Overflow := Jump($0F, $87);            { ja: купа скінчилась }
  Emit3($4D, $89, $8F);                  { mov [r15+HeapUsedSlot], r9 }
  EmitNumber(LongWord(HeapUsedSlot), 4);
  EmitAddress(plGlobal, HeapArenaDisp, 0);  { lea rax, [r15+база] }
  Emit3($4C, $01, $C0);                  { add rax, r8: заголовок }
  Emit3($48, $C7, $00);                  { mov qword [rax], 0 }
  EmitNumber(0, 4);
  Emit4($C6, $40, $02, 1);               { mov byte [rax+2], 1 }
  Emit4($48, $C7, $40, $08);             { mov qword [rax+8], 1 }
  EmitNumber(1, 4);
  Emit4($48, $89, $70, $10);             { mov [rax+16], rsi: довжина }
  Emit4($48, $8D, $50, $18);             { lea rdx, [rax+24]: дані }
  Emit3($48, $89, $F1);                  { mov rcx, rsi: довжина }
  Emit3($48, $89, $FE);                  { mov rsi, rdi: джерело }
  Emit3($48, $89, $D7);                  { mov rdi, rdx: призначення }
  Emit($51);                             { push rcx: довжина }
  Emit2($F3, $A4);                       { rep movsb }
  Emit($59);                             { pop rcx }
  Emit4($C6, $04, $0A, 0);               { mov byte [rdx+rcx], 0 }
  Emit4($48, $83, $C4, 40);              { add rsp, 40: прибрати буфер }
  Emit($58);                             { pop rax: адреса слота цілі }
  Emit3($48, $89, $10);                  { mov [rax], rdx: новий вказівник }
  DoneJump := Jump($E9, 0);
  Land(Overflow);
  Emit($B8);                             { mov eax, 1 }
  EmitNumber(1, 4);
  EmitExit;
  Land(DoneJump);
end;

{ Delete(S, Index, Count) над AnsiString: прибирає Count знаків,
  починаючи з 1-базового Index. Семантика FPC 3.2.2: Index < 1 або
  Index > Length(S) - нічого; Count <= 0 - нічого; Count більший за
  Length(S) - Index + 1 обрізається до нього. Спершу copy-on-write
  (EmitUniqueAnsiSlot): стала пулу чи спільний блок копіюється в купу,
  тож `T := S; Delete(T, ...)` не зачіпає S. Далі зсув байтів усередині
  блоку (rep movsb), нова довжина в заголовку [ptr-8] і нуль у кінці. }
{ Insert(T, S, Index) для ShortString-призначення. FPC вставляє рядок T у S
  перед позицією Index (з 1): Index < 1 зводиться до 1, Index > Length(S) -
  до Length(S) + 1 (тобто дописує в кінець), довжина обрізається до місткості
  S (string[127] приймає не більше 127 байтів). T - будь-яке рядкове
  значення ShortString (літерал, змінна, поле, Copy, конкатенація) або
  символ: його блок дає EmitStringOperandAddress.

  Стіна - ui/src/vy_ctrl.pas:393 `Insert(T, C.Text, C.Caret + 1)`, поле
  C.Text: string[127]. }
procedure InsertStatement(Node, Argument: TAstNodeId);
var
  Arg1, Arg2, Arg3, Inner: TAstNodeId;
  TargetDesc, Cap, ClampLo, ClampHi, DoneFit, DoneEmpty, TailLoop, TailDone,
  CopyDone, TmpOff: LongInt;
  Writable: Boolean;
  E: TExpr;
begin
  Arg1 := Argument;
  Arg2 := -1;
  Arg3 := -1;
  if Arg1 >= 0 then
    Arg2 := Tree^.Nodes[Arg1].NextSibling;
  if Arg2 >= 0 then
    Arg3 := Tree^.Nodes[Arg2].NextSibling;
  if (Arg1 < 0) or (Arg2 < 0) or (Arg3 < 0) or
     (Tree^.Nodes[Arg3].NextSibling >= 0) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Inner := Arg2;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  if (Inner < 0) or not IsDesignatorNode(Inner) then
  begin
    Fail(ceTypeMismatch, Arg2);
    Exit;
  end;
  Designator(Inner, TargetDesc, Writable);
  if Failure <> ceNone then
    Exit;
  if (TargetDesc < 0) or not Descs[TargetDesc].ShortStr or not Writable then
  begin
    Fail(ceUnsupported, Arg2);
    Exit;
  end;
  Cap := Descs[TargetDesc].Hi;
  Emit($50);                             { push rax: адреса призначення }
  { Джерело T: рядкове значення ShortString - блок дає
    EmitStringOperandAddress; AnsiString (у режимі H+ `T: string`) FPC теж
    приймає - тоді робимо з нього тимчасовий блок ShortString[255] у арені
    (довжина з заголовка [ptr-8], обрізана до 255). }
  if IsAnsiOperand(Arg1) then
  begin
    if not EmitAnsiOperand(Arg1) then
    begin
      if Failure = ceNone then
        Fail(ceTypeMismatch, Arg1);
      Exit;
    end;
    Emit($50);                           { push rax: дані AnsiString }
    TmpOff := AllocTemp(256);
    if TmpOff < 0 then
    begin
      Fail(ceTooLarge, Arg1);
      Exit;
    end;
    Emit($5E);                           { pop rsi: дані AnsiString }
    Emit4($48, $8B, $4E, $F8);           { mov rcx, [rsi-8]: довжина }
    Emit3($48, $81, $F9);                { cmp rcx, 255 }
    EmitNumber(255, 4);
    ClampLo := Jump($0F, $8E);           { jle: довжина вже <= 255 }
    Emit($B9); EmitNumber(255, 4);       { mov ecx, 255 }
    Land(ClampLo);
    Emit($51);                           { push rcx: довжина }
    EmitTempAddress(TmpOff);             { rax: блок ShortString }
    Emit3($48, $89, $C7);                { mov rdi, rax: блок }
    Emit($59);                           { pop rcx: довжина }
    Emit2($88, $0F);                     { mov [rdi], cl: довжина блока }
    Emit3($48, $FF, $C7);                { inc rdi: байти після довжини }
    Emit2($F3, $A4);                     { rep movsb: байти AnsiString }
    EmitTempAddress(TmpOff);             { rax: блок ShortString }
  end
  else
  begin
    EmitStringOperandAddress(Arg1);      { rax: блок джерела T }
    if Failure <> ceNone then
      Exit;
  end;
  Emit($50);                             { push rax: джерело }
  E := Expression(Arg3);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(E.Cls) then
  begin
    Fail(ceTypeMismatch, Arg3);
    Exit;
  end;
  ExtendRaxTo(E.TypeId);
  Emit3($48, $89, $C1);                  { mov rcx, rax: Index (не на стеку) }
  Emit($5E);                             { pop rsi: джерело T }
  Emit($5F);                             { pop rdi: призначення S }
  Emit3($0F, $B6, $07);                  { movzx eax, byte [rdi]: Length(S) }
  Emit3($0F, $B6, $16);                  { movzx edx, byte [rsi]: Length(T) }
  Emit4($48, $83, $F9, 1);               { cmp rcx, 1 }
  ClampLo := Jump($0F, $8D);             { jge: Index уже >= 1 }
  Emit($B9); EmitNumber(1, 4);           { mov ecx, 1 }
  Land(ClampLo);
  Emit3($49, $89, $C1);                  { mov r9, rax }
  Emit3($49, $FF, $C1);                  { inc r9: Length(S) + 1 }
  Emit3($4C, $39, $C9);                  { cmp rcx, r9 }
  ClampHi := Jump($0F, $8E);             { jle: Index у межах }
  Emit3($4C, $89, $C9);                  { mov rcx, r9: у кінець }
  Land(ClampHi);
  Emit3($49, $C7, $C0);                  { mov r8, місткість S }
  EmitNumber(Cap, 4);
  Emit3($49, $29, $C0);                  { sub r8, rax: скільки місця лишилось }
  Emit3($4C, $39, $C2);                  { cmp rdx, r8 }
  DoneFit := Jump($0F, $8E);             { jle: увесь T уміщається }
  Emit3($4C, $89, $C2);                  { mov rdx, r8: обрізати T }
  Land(DoneFit);
  Emit3($48, $85, $D2);                  { test rdx, rdx }
  DoneEmpty := Jump($0F, $8E);           { jle: місця немає - нічого }
  { Хвіст S[Index..Length(S)] зсувається праворуч на Length(T), від кінця. }
  Emit3($49, $89, $C3);                  { mov r11, rax }
  Emit3($49, $29, $CB);                  { sub r11, rcx }
  Emit3($49, $FF, $C3);                  { inc r11: Length(S) - Index + 1 }
  TailDone := Jump($0F, $8E);            { jle: хвоста немає }
  Emit4($4C, $8D, $04, $07);             { lea r8, [rdi + rax]: останній байт S }
  Emit4($4D, $8D, $0C, $10);             { lea r9, [r8 + rdx] }
  TailLoop := Size;
  Emit4($45, $0F, $B6, $10);             { movzx r10d, byte [r8] }
  Emit3($45, $88, $11);                  { mov [r9], r10b }
  Emit3($49, $FF, $C8);                  { dec r8 }
  Emit3($49, $FF, $C9);                  { dec r9 }
  Emit3($49, $FF, $CB);                  { dec r11 }
  JumpBack($0F, $85, TailLoop);          { jnz TailLoop }
  Land(TailDone);
  { Байти T у позицію Index: [rdi+Index] <- [rsi+1], Length(T) байтів. }
  Emit4($4C, $8D, $04, $0F);             { lea r8, [rdi + rcx] }
  Emit4($4C, $8D, $4E, $01);             { lea r9, [rsi + 1] }
  Emit3($49, $89, $D3);                  { mov r11, rdx }
  CopyDone := Size;
  Emit4($45, $0F, $B6, $11);             { movzx r10d, byte [r9] }
  Emit3($45, $88, $10);                  { mov [r8], r10b }
  Emit3($49, $FF, $C0);                  { inc r8 }
  Emit3($49, $FF, $C1);                  { inc r9 }
  Emit3($49, $FF, $CB);                  { dec r11 }
  JumpBack($0F, $85, CopyDone);          { jnz CopyLoop }
  { Нова довжина. }
  Emit3($48, $01, $D0);                  { add rax, rdx }
  Emit2($88, $07);                       { mov [rdi], al }
  Land(DoneEmpty);
end;

{ Delete(S, Index, Count) для ShortString-призначення (на вході rax - адреса
  блока S, її вже поклав Designator). FPC: Index < 1 зводиться до 1, Index
  за кінцем або Count <= 0 - нічого, Count обрізається до Length(S) - Index
  + 1; хвіст зсувається ліворуч, довжина зменшується.

  Стіна - ui/src/vy_ctrl.pas:406 `Delete(C.Text, P, C.Caret - P + 1)`:
  Delete знав лише AnsiString і відмовляв ceUnsupported на string[127]. }
procedure DeleteShortString(Node, Arg2, Arg3: TAstNodeId);
var
  E: TExpr;
  DoneHigh, DoneCnt, DoneClamp, ClampIdx, TailDone: LongInt;
begin
  Emit($50);                             { push rax: адреса блока S }
  E := Expression(Arg2);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(E.Cls) then
  begin
    Fail(ceTypeMismatch, Arg2);
    Exit;
  end;
  ExtendRaxTo(E.TypeId);
  Emit($50);                             { push rax: Index }
  E := Expression(Arg3);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(E.Cls) then
  begin
    Fail(ceTypeMismatch, Arg3);
    Exit;
  end;
  ExtendRaxTo(E.TypeId);
  Emit3($48, $89, $C2);                  { mov rdx, rax: Count }
  Emit($5E);                             { pop rsi: Index }
  Emit($5F);                             { pop rdi: блок S }
  Emit3($0F, $B6, $07);                  { movzx eax, byte [rdi]: Length(S) }
  Emit4($48, $83, $FE, 1);               { cmp rsi, 1 }
  ClampIdx := Jump($0F, $8C);            { jl: Index < 1 - нічого (як FPC) }
  { (перевірено на FPC 3.2.2: Delete('hello world', 0, 2) лишає рядок) }
  Emit3($48, $39, $C6);                  { cmp rsi, rax }
  DoneHigh := Jump($0F, $8F);            { jg: Index за кінцем - нічого }
  Emit3($48, $85, $D2);                  { test rdx, rdx }
  DoneCnt := Jump($0F, $8E);             { jle: Count <= 0 - нічого }
  Emit3($48, $89, $C1);                  { mov rcx, rax }
  Emit3($48, $29, $F1);                  { sub rcx, rsi }
  Emit3($48, $FF, $C1);                  { inc rcx: лишилось від Index }
  Emit3($48, $39, $CA);                  { cmp rdx, rcx }
  DoneClamp := Jump($0F, $8E);           { jle: Count у межах }
  Emit3($48, $89, $CA);                  { mov rdx, rcx }
  Land(DoneClamp);
  { Нова довжина й блок S у r10/r11: хвіст може бути порожній, а довжину
    все одно треба записати. }
  Emit3($49, $89, $C3);                  { mov r11, rax }
  Emit3($49, $29, $D3);                  { sub r11, rdx: нова довжина }
  Emit3($49, $89, $FA);                  { mov r10, rdi: блок S }
  { Скільки байтів зсунути: Length - Index - Count + 1. }
  Emit3($48, $89, $C1);                  { mov rcx, rax }
  Emit3($48, $29, $F1);                  { sub rcx, rsi }
  Emit3($48, $29, $D1);                  { sub rcx, rdx }
  Emit3($48, $FF, $C1);                  { inc rcx }
  TailDone := Jump($0F, $8E);            { jle: хвоста немає }
  Emit4($4C, $8D, $04, $37);             { lea r8, [rdi + rsi]: dst }
  Emit4($4C, $8D, $0C, $37);             { lea r9, [rdi + rsi] }
  Emit3($49, $01, $D1);                  { add r9, rdx: src }
  Emit3($4C, $89, $C7);                  { mov rdi, r8 }
  Emit3($4C, $89, $CE);                  { mov rsi, r9 }
  Emit2($F3, $A4);                       { rep movsb }
  Land(TailDone);
  Emit3($45, $88, $1A);                  { mov [r10], r11b: нова довжина }
  Land(DoneCnt);
  Land(DoneHigh);
  Land(ClampIdx);
end;

procedure DeleteStatement(Node, Argument: TAstNodeId);
var
  Arg1, Arg2, Arg3, Inner: TAstNodeId;
  TargetDesc: LongInt;
  Writable: Boolean;
  E: TExpr;
  DoneNil, DoneLow, DoneHigh, DoneCnt, SkipClamp: LongInt;
begin
  Arg1 := Argument;
  Arg2 := -1;
  Arg3 := -1;
  if Arg1 >= 0 then
    Arg2 := Tree^.Nodes[Arg1].NextSibling;
  if Arg2 >= 0 then
    Arg3 := Tree^.Nodes[Arg2].NextSibling;
  if (Arg1 < 0) or (Arg2 < 0) or (Arg3 < 0) or
     (Tree^.Nodes[Arg3].NextSibling >= 0) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  if not EnsureHeapArena(Node) then
    Exit;
  Inner := Arg1;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  if (Inner < 0) or not IsDesignatorNode(Inner) then
  begin
    Fail(ceTypeMismatch, Arg1);
    Exit;
  end;
  Designator(Inner, TargetDesc, Writable);
  if Failure <> ceNone then
    Exit;
  if (TargetDesc >= 0) and Descs[TargetDesc].ShortStr and Writable then
  begin
    DeleteShortString(Node, Arg2, Arg3);
    Exit;
  end;
  if (TargetDesc < 0) or not IsAnsiDesc(TargetDesc) or not Writable then
  begin
    Fail(ceUnsupported, Arg1);
    Exit;
  end;
  EmitUniqueAnsiSlot(Node);
  if Failure <> ceNone then
    Exit;
  Emit($50);                             { push rax: адреса слота }
  E := Expression(Arg2);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(E.Cls) then
  begin
    Fail(ceTypeMismatch, Arg2);
    Exit;
  end;
  ExtendRaxTo(E.TypeId);
  Emit($50);                             { push rax: Index }
  E := Expression(Arg3);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(E.Cls) then
  begin
    Fail(ceTypeMismatch, Arg3);
    Exit;
  end;
  ExtendRaxTo(E.TypeId);
  Emit3($48, $89, $C1);                  { mov rcx, rax: Count }
  Emit($5E);                             { pop rsi: Index }
  Emit($5F);                             { pop rdi: адреса слота }
  Emit3($48, $8B, $17);                  { mov rdx, [rdi]: вказівник на дані }
  Emit3($48, $85, $D2);                  { test rdx, rdx }
  DoneNil := Jump($0F, $84);             { jz: nil - нічого }
  Emit4($4C, $8B, $42, $F8);             { mov r8, [rdx-8]: довжина }
  Emit4($48, $83, $FE, 1);               { cmp rsi, 1 }
  DoneLow := Jump($0F, $8C);             { jl: Index < 1 }
  Emit3($4C, $39, $C6);                  { cmp rsi, r8 }
  DoneHigh := Jump($0F, $8F);            { jg: Index > довжина }
  Emit3($48, $85, $C9);                  { test rcx, rcx }
  DoneCnt := Jump($0F, $8E);             { jle: Count <= 0 }
  Emit3($4C, $89, $C0);                  { mov rax, r8 }
  Emit3($48, $29, $F0);                  { sub rax, rsi }
  Emit4($48, $83, $C0, 1);               { add rax, 1: найбільший Count }
  Emit3($48, $39, $C1);                  { cmp rcx, rax }
  SkipClamp := Jump($0F, $8E);           { jle: Count у межах }
  Emit3($48, $89, $C1);                  { mov rcx, rax }
  Land(SkipClamp);
  Emit3($4D, $89, $C1);                  { mov r9, r8 }
  Emit3($49, $29, $C9);                  { sub r9, rcx: нова довжина }
  Emit3($4C, $89, $C8);                  { mov rax, r9 }
  Emit3($48, $29, $F0);                  { sub rax, rsi }
  Emit4($48, $83, $C0, 1);               { add rax, 1: скільки копіювати }
  Emit3($48, $89, $D7);                  { mov rdi, rdx }
  Emit3($48, $01, $F7);                  { add rdi, rsi }
  Emit3($48, $FF, $CF);                  { dec rdi: S[Index] }
  Emit3($48, $89, $FE);                  { mov rsi, rdi }
  Emit3($48, $01, $CE);                  { add rsi, rcx: S[Index+Count] }
  Emit3($48, $89, $C1);                  { mov rcx, rax }
  Emit2($F3, $A4);                       { rep movsb }
  Emit4($4C, $89, $4A, $F8);             { mov [rdx-8], r9: нова довжина }
  Emit4($42, $C6, $04, $0A);             { mov byte [rdx+r9], 0 }
  Emit(0);
  Land(DoneNil);
  Land(DoneLow);
  Land(DoneHigh);
  Land(DoneCnt);
  LastStoreEnd := -1;
end;

{ SetLength(S, N) над AnsiString. FPC виділяє новий блок і лишає старі
  байти в перших min(стара, нова) позиціях. Тут блок береться з bump-купи
  в .bss (KISTOCHKA_HEAP_ARENA): заголовок 24 байти, як у сталої з пулу
  (розмір елемента 1, лічильник посилань -1, 64-бітна довжина), далі дані
  й нуль. Старий блок не звільняється: його могла тримати інша змінна, а
  в цій підмножині рядок не має власного лічильника посилань.

  Слот S - адреса змінної (8 байтів, у ній вказівник на дані). Новий
  вказівник пишеться в слот після копіювання, тож S := S + ... і
  SetLength(S, Length(S) + 1) бачать старий рядок до кінця операції. }
{ SetLength(R, N) для динамічного масиву: новий блок з арени з заголовком
  довжини (8 байт) і даними; копіюємо min(стара, нова) * розмір елемента
  байтів. Адреса слота вже в rax (Designator). }
procedure SetLengthDynArray(Node, Arg1, Arg2, ArgDesc: LongInt);
var
  E: TExpr;
  SkipNeg, SkipOld, SkipOldDone, SkipMin, OverflowJump, DoneJump: LongInt;
  EmptyJump, ExitJump: LongInt;
  ElemSize: LongInt;
begin
  ElemSize := Descs[Descs[ArgDesc].Target].Size;
  if ElemSize < 1 then
    ElemSize := 1;
  Emit($50);                             { push rax: адреса слота }
  E := Expression(Arg2);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(E.Cls) then
  begin
    Fail(ceTypeMismatch, Arg2);
    Exit;
  end;
  Emit($59);                             { pop rcx: адреса слота }
  Emit3($48, $85, $C0);                  { test rax, rax }
  SkipNeg := Jump($0F, $89);             { jns: довжина >= 0 }
  { Від'ємна довжина динамічного масиву - Runtime error 201 (ERangeError),
    як у FPC: SetLength(A, -1) там не затискається до нуля, а завершує
    програму кодом 201. Для рядків (AnsiString/ShortString) FPC, навпаки,
    дає порожній рядок - ці гілки лишаються зі своїм затиском. }
  Emit($B8);                             { mov eax, 201 }
  EmitNumber(201, 4);
  EmitExit;
  Land(SkipNeg);
  Emit3($48, $89, $C6);                  { mov rsi, rax: нова довжина }
  Emit3($48, $89, $CF);                  { mov rdi, rcx: адреса слота }
  { Порожній масив: FPC після SetLength(A, 0) звільняє блок і лишає в
    слоті nil, тож `A = nil` істинне. Арена блок не звільняє, але вказівник
    мусить стати nil: інакше перевірка на nil розходиться з FPC. }
  Emit3($48, $85, $F6);                  { test rsi, rsi }
  EmptyJump := Jump($0F, $84);           { jz: довжина 0 - у слот nil }
  Emit3($48, $8B, $07);                  { mov rax, [rdi]: старий вказівник }
  Emit3($49, $89, $C2);                  { mov r10, rax }
  Emit3($48, $85, $C0);                  { test rax, rax }
  SkipOld := Jump($0F, $84);             { jz: стара = nil }
  Emit4($48, $8B, $48, $F8);             { mov rcx, [rax-8]: стара довжина }
  SkipOldDone := Jump($E9, 0);
  Land(SkipOld);
  Emit2($31, $C9);                       { xor ecx, ecx }
  Land(SkipOldDone);
  { Байтів: 8 заголовка + N * розмір елемента, до 8. }
  Emit3($48, $89, $F2);                  { mov rdx, rsi }
  if ElemSize > 1 then
  begin
    if ElemSize <= 127 then
      Emit4($48, $6B, $D2, ElemSize)     { imul rdx, rdx, imm8 }
    else
    begin
      Emit3($48, $69, $D2);              { imul rdx, rdx, imm32 }
      EmitNumber(ElemSize, 4);
    end;
  end;
  Emit4($48, $83, $C2, 8);               { add rdx, 8 }
  Emit4($48, $83, $C2, 7);               { add rdx, 7 }
  Emit4($48, $83, $E2, $F8);             { and rdx, -8 }
  EmitLoad(ttInt64, plGlobal, HeapUsedSlot, 0);  { rax := зайнято }
  Emit3($49, $89, $C0);                  { mov r8, rax }
  Emit3($49, $89, $D1);                  { mov r9, rdx }
  Emit3($4D, $01, $C1);                  { add r9, r8 }
  Emit3($49, $81, $F9);                  { cmp r9, imm32 }
  EmitNumber(KISTOCHKA_HEAP_ARENA, 4);
  OverflowJump := Jump($0F, $87);        { ja: купа скінчилась }
  Emit3($4D, $89, $8F);                  { mov [r15+HeapUsedSlot], r9 }
  EmitNumber(LongWord(HeapUsedSlot), 4);
  EmitAddress(plGlobal, HeapArenaDisp, 0);  { lea rax, [r15+база] }
  Emit3($4C, $01, $C0);                  { add rax, r8: адреса заголовка }
  Emit3($48, $89, $30);                  { mov [rax], rsi: довжина }
  Emit4($48, $8D, $50, 8);               { lea rdx, [rax+8]: дані }
  Emit3($48, $39, $F1);                  { cmp rcx, rsi }
  SkipMin := Jump($0F, $86);             { jbe: стара не більша }
  Emit3($48, $89, $F1);                  { mov rcx, rsi }
  Land(SkipMin);
  Emit($57);                             { push rdi: адреса слота }
  Emit($56);                             { push rsi: нова довжина }
  Emit3($48, $89, $D7);                  { mov rdi, rdx: призначення }
  Emit3($4C, $89, $D6);                  { mov rsi, r10: джерело }
  if ElemSize > 1 then
  begin
    if ElemSize <= 127 then
      Emit4($48, $6B, $C9, ElemSize)     { imul rcx, rcx, imm8 }
    else
    begin
      Emit3($48, $69, $C9);              { imul rcx, rcx, imm32 }
      EmitNumber(ElemSize, 4);
    end;
  end;
  Emit2($F3, $A4);                       { rep movsb }
  Emit($5E);                             { pop rsi }
  Emit($5F);                             { pop rdi }
  Emit3($48, $89, $17);                  { mov [rdi], rdx: новий вказівник }
  DoneJump := Jump($E9, 0);
  Land(OverflowJump);
  Emit($B8);                             { mov eax, 1 }
  EmitNumber(1, 4);
  EmitExit;
  Land(DoneJump);
  ExitJump := Jump($E9, 0);
  Land(EmptyJump);
  Emit3($48, $C7, $07);                  { mov qword [rdi], 0: nil }
  EmitNumber(0, 4);
  Land(ExitJump);
  LastStoreEnd := -1;
end;

{ Арена для SetLength: зайнятий слот і сама арена (KISTOCHKA_HEAP_ARENA
  байтів у .bss) виділяються один раз, при першому SetLength. }
function EnsureHeapArena(Node: TAstNodeId): Boolean;
begin
  EnsureHeapArena := True;
  if HeapArenaDisp = 0 then
  begin
    Inc(GlobalSlots);
    HeapUsedSlot := -8 * GlobalSlots;
    Inc(GlobalSlots, KISTOCHKA_HEAP_ARENA div 8);
    if GlobalSlots * 8 > GlobalLimit then
    begin
      Fail(ceTooLarge, Node);
      EnsureHeapArena := False;
      Exit;
    end;
    HeapArenaDisp := -8 * GlobalSlots;
  end;
end;

{ Copy-on-write перед записом в елемент AnsiString (`S[i] := x`,
  `Move(..., S[i], n)`). rax на вході й виході - адреса слота змінної
  AnsiString. Якщо блок рядка не унікальний (лічильник посилань [ptr-16]
  не 1 - стала пулу чи інший спільний блок), копіюємо його в купу
  SetLength і кладемо новий вказівник у слот: писати в сталу пулу не
  можна, вона спільна. Свіжі блоки SetLength мають лічильник 1, тож
  звичайний шлях копії не робить. }
procedure EmitUniqueAnsiSlot(Node: TAstNodeId);
var
  SkipNil, SkipUnique, Overflow, DoneJump, Done2: LongInt;
begin
  if not EnsureHeapArena(Node) then
    Exit;
  Emit($50);                             { push rax: адреса слота }
  Emit3($48, $8B, $38);                  { mov rdi, [rax]: дані рядка }
  Emit3($48, $85, $FF);                  { test rdi, rdi }
  SkipNil := Jump($0F, $84);             { jz: nil }
  Emit4($48, $83, $7F, $F0);             { cmp qword [rdi-16], 1 }
  Emit(1);
  SkipUnique := Jump($0F, $84);          { je: блок унікальний }
  Emit4($48, $8B, $4F, $F8);             { mov rcx, [rdi-8]: довжина }
  Emit3($48, $89, $CA);                  { mov rdx, rcx }
  Emit4($48, $83, $C2, 25);              { add rdx, 25 }
  Emit4($48, $83, $C2, 7);               { add rdx, 7 }
  Emit4($48, $83, $E2, $F8);             { and rdx, -8 }
  EmitLoad(ttInt64, plGlobal, HeapUsedSlot, 0);  { rax := зайнято }
  Emit3($49, $89, $C0);                  { mov r8, rax }
  Emit3($49, $89, $D1);                  { mov r9, rdx }
  Emit3($4D, $01, $C1);                  { add r9, r8 }
  Emit3($49, $81, $F9);                  { cmp r9, imm32 }
  EmitNumber(KISTOCHKA_HEAP_ARENA, 4);
  Overflow := Jump($0F, $87);            { ja: купа скінчилась }
  Emit3($4D, $89, $8F);                  { mov [r15+HeapUsedSlot], r9 }
  EmitNumber(LongWord(HeapUsedSlot), 4);
  EmitAddress(plGlobal, HeapArenaDisp, 0);  { lea rax, [r15+база] }
  Emit3($4C, $01, $C0);                  { add rax, r8: заголовок }
  Emit3($48, $C7, $00);                  { mov qword [rax], 0 }
  EmitNumber(0, 4);
  Emit4($C6, $40, $02, 1);               { mov byte [rax+2], 1 }
  Emit4($48, $C7, $40, $08);             { mov qword [rax+8], 1: унікальний }
  EmitNumber(1, 4);
  Emit4($48, $89, $48, $10);             { mov [rax+16], rcx: довжина }
  Emit4($48, $8D, $50, $18);             { lea rdx, [rax+24]: дані }
  Emit($52);                             { push rdx: нові дані }
  Emit3($48, $89, $FE);                  { mov rsi, rdi: джерело }
  Emit3($48, $89, $D7);                  { mov rdi, rdx: призначення }
  Emit($51);                             { push rcx: довжина }
  Emit2($F3, $A4);                       { rep movsb }
  Emit($59);                             { pop rcx }
  Emit($5A);                             { pop rdx: нові дані }
  Emit4($C6, $04, $0A, 0);               { mov byte [rdx+rcx], 0 }
  Emit($58);                             { pop rax: адреса слота }
  Emit3($48, $89, $10);                  { mov [rax], rdx: новий вказівник }
  DoneJump := Jump($E9, 0);
  Land(SkipNil);
  Land(SkipUnique);
  Emit($58);                             { pop rax: адреса слота }
  Done2 := Jump($E9, 0);
  Land(Overflow);
  Emit($B8);                             { mov eax, 1 }
  EmitNumber(1, 4);
  EmitExit;
  Land(DoneJump);
  Land(Done2);
end;

{ SetLength(S, N) над ShortString: у FPC довжина - байт [0] блока, тож
  нового блока не треба. N < 0 дає 0, N більший за місткість обрізається до
  неї; байти за новою довжиною не чіпаємо - FPC їх теж не занулює. }
procedure SetLengthShortString(Node, Arg2: TAstNodeId; Capacity: LongInt);
var
  E: TExpr;
  NotNeg, NotBig: LongInt;
begin
  Emit($50);                             { push rax: адреса блока ShortString }
  E := Expression(Arg2);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(E.Cls) then
  begin
    Fail(ceTypeMismatch, Arg2);
    Exit;
  end;
  Emit3($48, $85, $C0);                  { test rax, rax }
  NotNeg := Jump($0F, $89);              { jns: довжина >= 0 }
  Emit3($48, $31, $C0);                  { xor rax, rax }
  Land(NotNeg);
  Emit2($48, $3D);                       { cmp rax, місткість }
  EmitNumber(Capacity, 4);
  NotBig := Jump($0F, $8E);              { jle: в межах місткості }
  Emit($B8);                             { mov eax, місткість }
  EmitNumber(Capacity, 4);
  Land(NotBig);
  Emit($59);                             { pop rcx: адреса блока }
  Emit2($88, $01);                       { mov [rcx], al: довжина }
  LastStoreEnd := -1;
end;
procedure SetLengthStatement(Node, Argument: TAstNodeId);
var
  Arg1, Arg2, ArgInner, ArgDesc: LongInt;
  Writable: Boolean;
  E: TExpr;
  SkipNeg, SkipOld, SkipOldDone, SkipMin, OverflowJump, DoneJump: LongInt;
begin
  if Target <> ctLinux then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Arg1 := Argument;
  Arg2 := -1;
  if Arg1 >= 0 then
    Arg2 := Tree^.Nodes[Arg1].NextSibling;
  if (Arg1 < 0) or (Arg2 < 0) or (Tree^.Nodes[Arg2].NextSibling >= 0) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  if not EnsureHeapArena(Node) then
    Exit;
  { Аргумент приходить обгорткою akExpression; справжній десигнатор -
    її остання дитина (так само робить Move з `Q^`). }
  ArgInner := Arg1;
  while (ArgInner >= 0) and
    (Tree^.Nodes[ArgInner].Kind = akExpression) do
    ArgInner := Tree^.Nodes[ArgInner].LastChild;
  Designator(ArgInner, ArgDesc, Writable);
  if Failure <> ceNone then
    Exit;
  if (ArgDesc >= 0) and IsDynArrayDesc[ArgDesc] then
  begin
    if not Writable then
      Fail(ceUnsupported, Arg1)
    else
      SetLengthDynArray(Node, Arg1, Arg2, ArgDesc);
    Exit;
  end;
  if (ArgDesc >= 0) and Descs[ArgDesc].ShortStr then
  begin
    { ShortString: довжина - байт [0], місткість беремо з опису. }
    if not Writable then
      Fail(ceUnsupported, Arg1)
    else
      SetLengthShortString(Node, Arg2, Descs[ArgDesc].Hi);
    Exit;
  end;
  if (ArgDesc < 0) or not IsAnsiDesc(ArgDesc) then
  begin
    Fail(ceTypeMismatch, Arg1);
    Exit;
  end;
  if not Writable then
  begin
    Fail(ceUnsupported, Arg1);
    Exit;
  end;
  Emit($50);                             { push rax: адреса слота }
  E := Expression(Arg2);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(E.Cls) then
  begin
    Fail(ceTypeMismatch, Arg2);
    Exit;
  end;
  Emit($59);                             { pop rcx: адреса слота }
  { Від'ємна довжина - порожній рядок, як у FPC для string. }
  Emit3($48, $85, $C0);                  { test rax, rax }
  SkipNeg := Jump($0F, $89);             { jns: довжина >= 0 }
  Emit2($31, $C0);                       { xor eax, eax }
  Land(SkipNeg);
  Emit3($48, $89, $C6);                  { mov rsi, rax: нова довжина }
  Emit3($48, $89, $CF);                  { mov rdi, rcx: адреса слота }
  { Стара довжина: вказівник [rdi], довжина [вказівник-8]. nil - нуль. }
  Emit3($48, $8B, $07);                  { mov rax, [rdi] }
  Emit3($49, $89, $C2);                  { mov r10, rax: старий вказівник }
  Emit3($48, $85, $C0);                  { test rax, rax }
  SkipOld := Jump($0F, $84);             { jz: стара = nil }
  Emit4($48, $8B, $48, $F8);             { mov rcx, [rax-8] }
  SkipOldDone := Jump($E9, 0);
  Land(SkipOld);
  Emit2($31, $C9);                       { xor ecx, ecx }
  Land(SkipOldDone);
  { Потрібно байтів: 24 заголовка + довжина + 1 термінатор, до 8. }
  Emit3($48, $89, $F2);                  { mov rdx, rsi }
  Emit4($48, $83, $C2, 25);              { add rdx, 25 }
  Emit4($48, $83, $C2, 7);               { add rdx, 7 }
  Emit4($48, $83, $E2, $F8);             { and rdx, -8 }
  EmitLoad(ttInt64, plGlobal, HeapUsedSlot, 0);  { rax := зайнято }
  Emit3($49, $89, $C0);                  { mov r8, rax }
  Emit3($49, $89, $D1);                  { mov r9, rdx }
  Emit3($4D, $01, $C1);                  { add r9, r8 }
  Emit3($49, $81, $F9);                  { cmp r9, imm32 }
  EmitNumber(KISTOCHKA_HEAP_ARENA, 4);
  OverflowJump := Jump($0F, $87);        { ja: купа скінчилась }
  Emit3($4D, $89, $8F);                  { mov [r15+HeapUsedSlot], r9 }
  EmitNumber(LongWord(HeapUsedSlot), 4);
  EmitAddress(plGlobal, HeapArenaDisp, 0);  { lea rax, [r15+база] }
  Emit3($4C, $01, $C0);                  { add rax, r8: адреса заголовка }
  Emit3($48, $C7, $00);                  { mov qword [rax], 0 }
  EmitNumber(0, 4);
  Emit4($C6, $40, $02, $01);             { mov byte [rax+2], 1 }
  Emit4($48, $C7, $40, $08);             { mov qword [rax+8], 1: свіжий блок
                                           унікальний, тож copy-on-write
                                           його не копіює }
  EmitNumber(1, 4);
  Emit4($48, $89, $70, $10);             { mov [rax+16], rsi: довжина }
  Emit4($48, $8D, $50, $18);             { lea rdx, [rax+24]: дані }
  { Скопіювати min(стара, нова) байтів. }
  Emit3($48, $39, $F1);                  { cmp rcx, rsi }
  SkipMin := Jump($0F, $86);             { jbe: стара не більша }
  Emit3($48, $89, $F1);                  { mov rcx, rsi }
  Land(SkipMin);
  Emit($57);                             { push rdi: адреса слота }
  Emit($56);                             { push rsi: нова довжина }
  Emit3($48, $89, $D7);                  { mov rdi, rdx: призначення }
  Emit3($4C, $89, $D6);                  { mov rsi, r10: джерело }
  Emit2($F3, $A4);                       { rep movsb }
  Emit($5E);                             { pop rsi }
  Emit($5F);                             { pop rdi }
  Emit4($C6, $04, $32, 0);               { mov byte [rdx+rsi], 0 }
  Emit3($48, $89, $17);                  { mov [rdi], rdx: новий вказівник }
  DoneJump := Jump($E9, 0);
  Land(OverflowJump);
  Emit($B8);                             { mov eax, 1 }
  EmitNumber(1, 4);
  EmitExit;
  Land(DoneJump);
  LastStoreEnd := -1;
end;

{ ---------- нетипізований файл: Assign, Reset, BlockRead, Close ---------- }

{ Зняти обгортку akExpression: справжній вираз - остання дитина. }
function UnwrapArg(Node: TAstNodeId): TAstNodeId;
begin
  UnwrapArg := Node;
  while (UnwrapArg >= 0) and
        (Tree^.Nodes[UnwrapArg].Kind = akExpression) do
    UnwrapArg := Tree^.Nodes[UnwrapArg].LastChild;
end;

{ Адреса файлової змінної в rax; D - її опис. Не `file` - ceTypeMismatch. }
procedure FileVarAddress(Arg: TAstNodeId; var D: LongInt);
var
  Inner: TAstNodeId;
  Writable: Boolean;
begin
  D := -1;
  Inner := UnwrapArg(Arg);
  if (Inner < 0) or not IsDesignatorNode(Inner) then
  begin
    Fail(ceTypeMismatch, Arg);
    Exit;
  end;
  Designator(Inner, D, Writable);
  if Failure <> ceNone then
    Exit;
  if (D < 0) or (Descs[D].Kind <> dkFile) or not Writable then
  begin
    Fail(ceTypeMismatch, Arg);
    D := -1;
  end;
end;

{ Шлях для Assign: rax - байти, rdx - довжина. Розуміє AnsiString, рядковий
  літерал і ShortString-змінну; решта - ceTypeMismatch. }
function EmitFilePathOperand(Arg: TAstNodeId): Boolean;
var
  Inner: TAstNodeId;
  D: LongInt;
begin
  EmitFilePathOperand := False;
  Inner := UnwrapArg(Arg);
  if Inner < 0 then
  begin
    Fail(ceUnsupported, Arg);
    Exit;
  end;
  D := AnsiOperandDesc(Inner);
  if ((D >= 0) and IsAnsiDesc(D)) or ((D = -2) and ModuleLongStrings) then
  begin
    if not EmitAnsiOperand(Inner) then
    begin
      if Failure = ceNone then
        Fail(ceTypeMismatch, Inner);
      Exit;
    end;
    Emit4($48, $8B, $50, $F8);           { mov rdx, [rax-8]: довжина }
    EmitFilePathOperand := True;
    Exit;
  end;
  if (D = -2) or ((D >= 0) and Descs[D].ShortStr) then
  begin
    EmitStringOperandAddress(Inner);
    if Failure <> ceNone then
      Exit;
    Emit3($0F, $B6, $10);                { movzx edx, byte [rax] }
    Emit3($48, $FF, $C0);                { inc rax: байти після довжини }
    EmitFilePathOperand := True;
    Exit;
  end;
  Fail(ceTypeMismatch, Inner);
end;

{ Assign(F, Name) / AssignFile(F, Name): запам'ятати шлях у змінній файла.
  Як у FPC: файл при цьому закритий, розмір запису - 128. }
procedure FileAssign(Node, Callee, Argument: TAstNodeId);
var
  FArg, PArg: TAstNodeId;
  D, Clamp: LongInt;
begin
  if Target <> ctLinux then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  FArg := Argument;
  PArg := -1;
  if FArg >= 0 then
    PArg := Tree^.Nodes[FArg].NextSibling;
  if (FArg < 0) or (PArg < 0) or (Tree^.Nodes[PArg].NextSibling >= 0) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  FileVarAddress(FArg, D);
  if Failure <> ceNone then
    Exit;
  Emit($50);                             { push rax: &F }
  if not EmitFilePathOperand(PArg) then
    Exit;
  Emit($5F);                             { pop rdi: &F }
  Emit3($48, $C7, $07);                  { mov qword [rdi], 0: закритий }
  EmitNumber(0, 4);
  { Assign скидає розмір запису на 128 (як FPC): після нього Reset(F)
    без розміру читає записи по 128 байтів. }
  Emit4($48, $C7, $47, FileRecSizeOffset);   { mov qword [rdi+8], 128 }
  EmitNumber(FileDefaultRecSize, 4);
  Emit4($48, $8D, $7F, FilePathOffset);  { lea rdi, [rdi+16]: буфер шляху }
  Emit3($48, $81, $FA);                  { cmp rdx, 255 }
  EmitNumber(FilePathCapacity, 4);
  Clamp := Jump($0F, $86);               { jbe: довжина в межах буфера }
  Emit($BA);                             { mov edx, 255 }
  EmitNumber(FilePathCapacity, 4);
  Land(Clamp);
  Emit3($48, $85, $C0);                  { test rax, rax }
  Clamp := Jump($0F, $84);               { je: шляху немає (nil) }
  Emit3($48, $89, $C6);                  { mov rsi, rax }
  Emit3($48, $89, $D1);                  { mov rcx, rdx }
  Emit2($F3, $A4);                       { rep movsb }
  Land(Clamp);
  Emit3($C6, $07, 0);                    { mov byte [rdi], 0: кінець шляху }
end;

{ Reset(F [, RecSize]): open(2) на читання. IOResult - 0 або код помилки
  (додатний errno), як у FPC. }
procedure FileReset(Node, Callee, Argument: TAstNodeId);
var
  FArg, RArg: TAstNodeId;
  D, Positive, Failed, Done: LongInt;
begin
  if Target <> ctLinux then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  FArg := Argument;
  RArg := -1;
  if FArg >= 0 then
    RArg := Tree^.Nodes[FArg].NextSibling;
  if (FArg < 0) or
     ((RArg >= 0) and (Tree^.Nodes[RArg].NextSibling >= 0)) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  FileVarAddress(FArg, D);
  if Failure <> ceNone then
    Exit;
  Emit($50);                             { push rax: &F }
  if RArg >= 0 then
  begin
    ExpressionFor(RArg, ttLongInt);
    if Failure <> ceNone then
      Exit;
    Emit($5F);                           { pop rdi: &F }
    Emit3($48, $85, $C0);                { test rax, rax }
    Positive := Jump($0F, $8F);          { jg: розмір уже додатний }
    Emit($B8);                           { mov eax, 1 }
    EmitNumber(1, 4);
    Land(Positive);
  end
  else
  begin
    { Без розміру запису FPC бере збережений; якщо його ще не задавали
      (нуль), то 128. Assign скидає розмір на 128, тому після нього
      Reset(F) читає записи по 128 байтів. }
    Emit($5F);                           { pop rdi: &F }
    Emit4($48, $8B, $47, FileRecSizeOffset);   { mov rax, [rdi+8] }
    Emit3($48, $85, $C0);                { test rax, rax }
    Positive := Jump($0F, $8F);          { jg: розмір уже заданий }
    Emit($B8);                           { mov eax, 128 }
    EmitNumber(FileDefaultRecSize, 4);
    Land(Positive);
  end;
  Emit4($48, $89, $47, FileRecSizeOffset);   { mov [rdi+8], rax }
  Emit($57);                             { push rdi: &F на час open }
  Emit4($48, $8D, $7F, FilePathOffset);  { lea rdi, [rdi+16]: шлях }
  Emit2($31, $F6);                       { xor esi, esi: O_RDONLY }
  Emit2($31, $D2);                       { xor edx, edx }
  Emit($B8);                             { mov eax, 2 - open }
  EmitNumber(2, 4);
  Emit2($0F, $05);                       { syscall }
  Emit($5F);                             { pop rdi: &F }
  Emit3($48, $85, $C0);                  { test rax, rax }
  Failed := Jump($0F, $88);              { js: відкрити не вдалося }
  Emit4($48, $8D, $48, $01);             { lea rcx, [rax+1]: fd+1 }
  Emit3($48, $89, $0F);                  { mov [rdi], rcx }
  Emit3($49, $C7, $87);                  { mov qword [r15+slot], 0 }
  EmitNumber(LongWord(IoResultSlot), 4);
  EmitNumber(0, 4);
  Done := Jump($E9, 0);
  Land(Failed);
  Emit3($48, $F7, $D8);                  { neg rax: код помилки додатний }
  Emit3($49, $89, $87);                  { mov [r15+slot], rax }
  EmitNumber(LongWord(IoResultSlot), 4);
  Emit3($48, $C7, $07);                  { mov qword [rdi], 0 }
  EmitNumber(0, 4);
  Land(Done);
end;

{ BlockRead(F, Buf, Count [, Got]): read(2) на Count записів. Got - скільки
  повних записів прочитано (байтів div розмір запису), як у FPC. }
procedure FileBlockRead(Node, Callee, Argument: TAstNodeId);
var
  FArg, BArg, CArg, GArg, Inner: TAstNodeId;
  D, NotOpen, Failed, Store, NoGot, GotSkip, Done: LongInt;
  Writable: Boolean;
begin
  if Target <> ctLinux then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  FArg := Argument;
  BArg := -1;
  CArg := -1;
  GArg := -1;
  if FArg >= 0 then
    BArg := Tree^.Nodes[FArg].NextSibling;
  if BArg >= 0 then
    CArg := Tree^.Nodes[BArg].NextSibling;
  if CArg >= 0 then
    GArg := Tree^.Nodes[CArg].NextSibling;
  if (FArg < 0) or (BArg < 0) or (CArg < 0) or
     ((GArg >= 0) and (Tree^.Nodes[GArg].NextSibling >= 0)) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  FileVarAddress(FArg, D);
  if Failure <> ceNone then
    Exit;
  Emit($50);                             { push &F }
  Inner := UnwrapArg(BArg);
  if (Inner < 0) or not IsDesignatorNode(Inner) then
  begin
    Fail(ceTypeMismatch, BArg);
    Exit;
  end;
  Designator(Inner, D, Writable);
  if Failure <> ceNone then
    Exit;
  if (D < 0) or (Descs[D].Kind <> dkArray) then
  begin
    Fail(ceTypeMismatch, BArg);
    Exit;
  end;
  Emit($50);                             { push адреса буфера }
  ExpressionFor(CArg, ttLongInt);
  if Failure <> ceNone then
    Exit;
  Emit($50);                             { push кількість записів }
  if GArg >= 0 then
  begin
    Inner := UnwrapArg(GArg);
    if (Inner < 0) or not IsDesignatorNode(Inner) then
    begin
      Fail(ceTypeMismatch, GArg);
      Exit;
    end;
    Designator(Inner, D, Writable);
    if Failure <> ceNone then
      Exit;
    if (D < 0) or not (Descs[D].Kind in [dkScalar, dkEnum]) or
       not Writable then
    begin
      Fail(ceTypeMismatch, GArg);
      Exit;
    end;
    Emit($50);                           { push адреса Got }
  end
  else
  begin
    Emit($6A);                           { push 0: Got немає }
    Emit(0);
  end;
  Emit2($41, $59);                       { pop r9: адреса Got або 0 }
  Emit($59);                             { pop rcx: кількість }
  Emit($5E);                             { pop rsi: буфер }
  Emit($5F);                             { pop rdi: &F }
  Emit3($48, $8B, $07);                  { mov rax, [rdi]: fd+1 }
  Emit3($48, $85, $C0);                  { test rax, rax }
  NotOpen := Jump($0F, $84);             { je: файл не відкрито }
  Emit3($48, $FF, $C8);                  { dec rax: fd }
  Emit4($4C, $8B, $47, FileRecSizeOffset);   { mov r8, [rdi+8]: розмір запису }
  Emit3($48, $89, $C7);                  { mov rdi, rax: fd }
  Emit3($48, $89, $CA);                  { mov rdx, rcx: кількість }
  Emit4($49, $0F, $AF, $D0);             { imul rdx, r8: байтів }
  Emit2($31, $C0);                       { xor eax, eax - read }
  Emit2($0F, $05);                       { syscall }
  Emit3($48, $85, $C0);                  { test rax, rax }
  Failed := Jump($0F, $88);              { js: помилка читання }
  Emit2($31, $C9);                       { xor ecx, ecx: IOResult = 0 }
  Store := Jump($E9, 0);
  Land(Failed);
  Emit3($48, $89, $C1);                  { mov rcx, rax }
  Emit3($48, $F7, $D9);                  { neg rcx: код помилки додатний }
  Emit2($31, $C0);                       { xor eax, eax: прочитано 0 }
  Land(Store);
  Emit3($49, $89, $8F);                  { mov [r15+slot], rcx }
  EmitNumber(LongWord(IoResultSlot), 4);
  Emit3($4D, $85, $C9);                  { test r9, r9 }
  NoGot := Jump($0F, $84);               { je: Got немає }
  Emit2($31, $D2);                       { xor edx, edx }
  Emit3($49, $F7, $F0);                  { div r8: повні записи }
  Emit3($49, $89, $01);                  { mov [r9], rax }
  Land(NoGot);
  Done := Jump($E9, 0);
  Land(NotOpen);
  Emit3($49, $C7, $87);                  { mov qword [r15+slot], 103 }
  EmitNumber(LongWord(IoResultSlot), 4);
  EmitNumber(FileNotOpenError, 4);
  Emit3($4D, $85, $C9);                  { test r9, r9 }
  GotSkip := Jump($0F, $84);
  Emit3($49, $C7, $01);                  { mov qword [r9], 0 }
  EmitNumber(0, 4);
  Land(GotSkip);
  Land(Done);
end;

{ Close(F) / CloseFile(F): close(2), якщо файл відкритий; IOResult = 0. }
procedure FileClose(Node, Callee, Argument: TAstNodeId);
var
  FArg: TAstNodeId;
  D, Skip, Ok, Done: LongInt;
begin
  if Target <> ctLinux then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  FArg := Argument;
  if (FArg < 0) or (Tree^.Nodes[FArg].NextSibling >= 0) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  FileVarAddress(FArg, D);
  if Failure <> ceNone then
    Exit;
  Emit($50);                             { push &F }
  Emit3($48, $8B, $00);                  { mov rax, [rax]: fd+1 }
  Emit3($48, $85, $C0);                  { test rax, rax }
  Skip := Jump($0F, $84);                { je: уже закритий }
  Emit3($48, $FF, $C8);                  { dec rax: fd }
  Emit3($48, $89, $C7);                  { mov rdi, rax }
  Emit($B8);                             { mov eax, 3 - close }
  EmitNumber(3, 4);
  Emit2($0F, $05);                       { syscall }
  Emit($5F);                             { pop rdi: &F }
  Emit3($48, $C7, $07);                  { mov qword [rdi], 0 }
  EmitNumber(0, 4);
  Emit3($48, $89, $C1);                  { mov rcx, rax }
  Emit3($48, $85, $C0);                  { test rax, rax }
  Ok := Jump($0F, $89);                  { jns: без помилки }
  Emit3($48, $F7, $D9);                  { neg rcx: код помилки додатний }
  Land(Ok);
  Emit3($49, $89, $8F);                  { mov [r15+slot], rcx }
  EmitNumber(LongWord(IoResultSlot), 4);
  Done := Jump($E9, 0);
  Land(Skip);
  Emit($5F);                             { pop rdi: &F }
  Emit3($49, $C7, $87);                  { mov qword [r15+slot], 0 }
  EmitNumber(LongWord(IoResultSlot), 4);
  EmitNumber(0, 4);
  Land(Done);
end;

{ GetMemoryManager(var M: TMemoryManager) і SetMemoryManager(const M:
  TMemoryManager): переносить 104-байтовий запис між змінною й слотом
  MemoryManagerSlot. r15 указує на глобальні слоти в обох цілях: у Linux
  це .bss, в UEFI - виділена на вході стекова рамка. Власної купи-менеджера
  в образі Кісточки немає, тож слот нульовий; обидві цілі мають однаковий
  контракт копіювання запису. }
procedure MemoryManagerCall(Node, Argument: TAstNodeId; Store: Boolean);
var
  ArgInner, ArgDesc: LongInt;
  Writable: Boolean;
begin
  if (Argument < 0) or (Tree^.Nodes[Argument].NextSibling >= 0) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  ArgInner := Argument;
  while (ArgInner >= 0) and (Tree^.Nodes[ArgInner].Kind = akExpression) do
    ArgInner := Tree^.Nodes[ArgInner].LastChild;
  Designator(ArgInner, ArgDesc, Writable);
  if Failure <> ceNone then
    Exit;
  if (ArgDesc < 0) or (ArgDesc <> MemoryManagerDescCache) then
  begin
    Fail(ceTypeMismatch, Argument);
    Exit;
  end;
  if Store then
  begin
    if not Writable then
    begin
      Fail(ceUnsupported, Argument);
      Exit;
    end;
    Emit3($48, $89, $C7);                { mov rdi, rax: призначення }
    Emit3($49, $8D, $B7);                { lea rsi, [r15+slot] }
    EmitNumber(LongWord(MemoryManagerSlot), 4);
  end
  else
  begin
    Emit3($48, $89, $C6);                { mov rsi, rax: джерело }
    Emit3($49, $8D, $BF);                { lea rdi, [r15+slot] }
    EmitNumber(LongWord(MemoryManagerSlot), 4);
  end;
  Emit3($48, $C7, $C1);                  { mov rcx, 104 }
  EmitNumber(104, 4);
  Emit2($F3, $A4);                       { rep movsb }
end;

{ SetCodePage(S, CP, Convert): у FPC лише мітить кодову сторінку в заголовку
  рядка. У Кісточки її заголовка немає (лише довжина), тож Convert = False
  нічого не робить, а Convert = True (перекодування байтів) - відмова.
  Перший аргумент мусить бути AnsiString-значенням, інакше ceTypeMismatch,
  як у FPC. Стіна: ui/src/vy_fat.pas:350. }
procedure SetCodePageStatement(Node, Argument: TAstNodeId);
var
  A1, A2, A3: TAstNodeId;
  E: TExpr;
  D: LongInt;
begin
  A1 := Argument;
  if A1 >= 0 then
    A2 := Tree^.Nodes[A1].NextSibling
  else
    A2 := -1;
  if A2 >= 0 then
    A3 := Tree^.Nodes[A2].NextSibling
  else
    A3 := -1;
  if (A3 < 0) or (Tree^.Nodes[A3].NextSibling >= 0) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  D := AnsiOperandDesc(A1);
  if (D < 0) or not IsAnsiDesc(D) then
  begin
    Fail(ceTypeMismatch, A1);
    Exit;
  end;
  if (not TryConst(A3, E)) or (E.Cls <> ecB) or (E.Value <> 0) then
    Fail(ceUnsupported, Node);
end;

procedure Call(Node: TAstNodeId);
var
  Callee, Argument, Arg1, Arg2, Arg3, ArgInner, ValueNode: TAstNodeId;
  Routine, ArgDesc, Scratch: LongInt;
  ArgWritable: Boolean;
  After: TTokenKind;
  BackwardJump, DoneJump: LongInt;
  LastPart: TAstNodeId;
  ChainSym: TSymbol;
  TryLevel, SavedTryDepth: LongInt;
begin
  Callee := Tree^.Nodes[Node].FirstChild;
  if Callee < 0 then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  { P.Fence(...) і D.Platform.Fence(...): у позиції оператора парсер дає
    імена підряд (P, Fence), а не akFieldExpression. Останнє ім'я ланцюжка -
    те, після якого стоїть `(`; аргументи починаються за ним. Ланцюжок
    приймаємо лише тоді, коли основа - змінна-запис: інакше `P.A` (поле
    після виклику) лишилося б відмовою, як і було. }
  LastPart := Callee;
  if (Tree^.Nodes[Callee].Kind = akIdentifier) and
     (Tree^.Nodes[Callee].NextSibling >= 0) and
     (Tree^.Nodes[Tree^.Nodes[Callee].NextSibling].Kind = akIdentifier) and
     FindSymbol(Callee, ChainSym) and not ChainSym.IsConst and
     (ChainSym.Desc >= 0) and
     ((Descs[ChainSym.Desc].Kind = dkRecord) or
      ((Descs[ChainSym.Desc].Kind = dkPointer) and
       (TokenAfter(Callee) = tkCaret))) then
    while (Tree^.Nodes[LastPart].NextSibling >= 0) and
          (Tree^.Nodes[Tree^.Nodes[LastPart].NextSibling].Kind = akIdentifier) do
      LastPart := Tree^.Nodes[LastPart].NextSibling;
  { Селектори на кшталт P.X дерево не зберігає - не приймаємо їх мовчки. }
  After := TokenAfter(LastPart);
  if (After <> tkLParen) and (After <> tkSemicolon) and (After <> tkEnd) and
     (After <> tkElse) and (After <> tkUntil) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Argument := Tree^.Nodes[LastPart].NextSibling;

  if NameIs(Callee, 'halt') or NameIs(Callee, 'runerror') then
  begin
    if Argument < 0 then
      Emit2($31, $C0)            { xor eax, eax }
    else
    begin
      if Tree^.Nodes[Argument].NextSibling >= 0 then
        Fail(ceUnsupported, Node);
      ExpressionFor(Argument, ttLongInt);
    end;
    EmitExit;
  end
  else if BuiltinNameIs(Callee, 'setlength') then
    SetLengthStatement(Node, Argument)
  else if BuiltinNameIs(Callee, 'setcodepage') then
    SetCodePageStatement(Node, Argument)
  else if BuiltinNameIs(Callee, 'fillchar') then
  begin
    { FillChar(X, Count, Value): X - за посиланням, решта - значення.
      rep stosb: rdi - адреса, rcx - лічильник, al - значення. }
    { Аргументи - сусіди-обгортки akExpression: [B] [8] [7].
      Для виразу беремо обгортку, для адреси - те, що в ній. }
    Arg1 := Argument;
    Arg2 := Arg1;
    Arg3 := Arg1;
    if Arg1 >= 0 then
      Arg2 := Tree^.Nodes[Arg1].NextSibling;
    if Arg2 >= 0 then
      Arg3 := Tree^.Nodes[Arg2].NextSibling;
    if (Arg1 < 0) or (Arg2 < 0) or (Arg3 < 0) or
       (Tree^.Nodes[Arg3].NextSibling >= 0) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    { Обгортка akExpression для `Q^` має ДВІ дитини: саме ім'я і
      akDereferenceExpression. Справжній вираз - остання дитина: перша
      лише повторює текст імені, і Designator по ній дав би адресу
      змінної-вказівника, а не те, на що вона вказує. }
    if (Tree^.Nodes[Arg1].Kind = akExpression) and
       (Tree^.Nodes[Arg1].FirstChild >= 0) then
    begin
      ArgInner := Tree^.Nodes[Arg1].FirstChild;
      while Tree^.Nodes[ArgInner].NextSibling >= 0 do
        ArgInner := Tree^.Nodes[ArgInner].NextSibling;
      Arg1 := ArgInner;
    end;
    ExpressionFor(Arg3, ttByte);         { значення }
    Emit($50);                           { push rax }
    ExpressionFor(Arg2, ttLongInt);      { кількість }
    Emit($50);                           { push rax }
    { Designator сам розуміє akDereferenceExpression: адреса змінної, а
      тоді mov rax, [rax] - тобто адреса цілі, а не вказівника. Для
      нетипізованого Pointer розіменування типу не має, тож адреса - це
      значення самого вказівника: FillChar(Block^, SizeOf(Block^), 0). }
    if UntypedPointerDeref(Arg1) then
      Expression(Tree^.Nodes[Arg1].FirstChild)
    else
      Designator(Arg1, ArgDesc, ArgWritable);
    if Failure <> ceNone then
      Exit;
    Emit3($48, $89, $C7);                { mov rdi, rax }
    Emit($59);                           { pop rcx }
    Emit($58);                           { pop rax }
    Emit2($F3, $AA);                     { rep stosb }
  end
  else if NameIs(Callee, 'move') and (CalledRoutine(Callee) < 0) then
  begin
    { Своя підпрограма з іменем Move має пріоритет: intrinsic лише тоді,
      коли такого імені ніхто не оголосив (фікстура records так робить). }
    { Move(Src, Dest, Count): rep movsb - rdi призначення, rsi джерело,
      rcx лічильник. Перекриття не підтримується: копіюємо вперед.
      Порядок аргументів - як у FPC: `procedure Move(const source;
      var dest; count: SizeInt)`. Перший аргумент - ДЖЕРЕЛО, другий -
      призначення. Раніше тут стояло навпаки: обидва аргументи - просто
      адреси, тож код збирався, мовчки копіював не в той бік, і приймач
      лишався незмінним (#2485). }
    Arg1 := Argument;
    Arg2 := Arg1;
    Arg3 := Arg1;
    if Arg1 >= 0 then
      Arg2 := Tree^.Nodes[Arg1].NextSibling;
    if Arg2 >= 0 then
      Arg3 := Tree^.Nodes[Arg2].NextSibling;
    if (Arg1 < 0) or (Arg2 < 0) or (Arg3 < 0) or
       (Tree^.Nodes[Arg3].NextSibling >= 0) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    { Обгортка akExpression тримає десигнатор останнім нащадком: у `Q^` це
      саме akDereferenceExpression, а не ім'я Q. Брати FirstChild означало б
      узяти адресу змінної-вказівника замість самої адреси. }
    if Tree^.Nodes[Arg1].Kind = akExpression then
      Arg1 := Tree^.Nodes[Arg1].LastChild;
    if Tree^.Nodes[Arg2].Kind = akExpression then
      Arg2 := Tree^.Nodes[Arg2].LastChild;
    ExpressionFor(Arg3, ttLongInt);      { кількість }
    Emit($50);                           { push rax }
    if UntypedPointerDeref(Arg1) then
      Expression(Tree^.Nodes[Arg1].FirstChild)
    else
      Designator(Arg1, ArgDesc, ArgWritable);   { джерело: адреса }
    if Failure <> ceNone then
      Exit;
    Emit($50);                           { push rax }
    if UntypedPointerDeref(Arg2) then
      Expression(Tree^.Nodes[Arg2].FirstChild)
    else
    begin
      DesignatorWrite := True;
      Designator(Arg2, ArgDesc, ArgWritable);   { призначення: адреса }
      DesignatorWrite := False;
      if Failure <> ceNone then
        Exit;
      { FPC оголошує `var dest`, тож const-параметр чи інший read-only
        десигнатор приймачем бути не може. }
      if not ArgWritable then
      begin
        Fail(ceUnsupported, Arg2);
        Exit;
      end;
    end;
    if Failure <> ceNone then
      Exit;
    Emit3($48, $89, $C7);                { mov rdi, rax }
    Emit($5E);                           { pop rsi }
    Emit($59);                           { pop rcx }
    { memmove-семантика: якщо приймач лежить вище джерела (rdi > rsi),
      ділянки можуть перекриватися, і копіювати треба від кінця до початку.
      Інакше безпечне звичайне копіювання вперед. }
    Emit3($48, $39, $F7);                { cmp rdi, rsi }
    BackwardJump := Jump($0F, $87);      { ja: rdi > rsi -> назад }
    Emit2($F3, $A4);                     { rep movsb - вперед }
    DoneJump := Jump($E9, 0);            { jmp done }
    Land(BackwardJump);
    Emit($48); Emit($8D); Emit($74); Emit($0E); Emit($FF);  { lea rsi, [rsi+rcx-1] }
    Emit($48); Emit($8D); Emit($7C); Emit($0F); Emit($FF);  { lea rdi, [rdi+rcx-1] }
    Emit($FD);                           { std }
    Emit2($F3, $A4);                     { rep movsb - назад }
    Emit($FC);                           { cld: DF мусить лишитися 0 }
    Land(DoneJump);
  end
  else if NameIs(Callee, 'exit') then
  begin
    if Argument >= 0 then
    begin
      if (not InFunction) or (Tree^.Nodes[Argument].NextSibling >= 0) then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      { Результат-запис повертається прихованим вказівником, а не регістром:
        Exit(G), де G теж повертає запис, не можна ані прочитати в rax, ані
        скопіювати EmitStore. Передаємо G адресу нашого результату - так
        само, як це робить AssignGeneral. }
      ValueNode := Argument;
      while Tree^.Nodes[ValueNode].Kind = akExpression do
        ValueNode := Tree^.Nodes[ValueNode].LastChild;
      if Descs[Routines[Current].ResultDesc].Kind = dkRecord then
      begin
        { Виклик без дужок приходить як akIdentifier, з дужками - як
          akCallExpression; у першому разі аргументів немає. }
        Arg2 := -1;
        if (ValueNode >= 0) and
           (Tree^.Nodes[ValueNode].Kind = akCallExpression) then
        begin
          Arg1 := Tree^.Nodes[ValueNode].FirstChild;
          if Arg1 >= 0 then
            Arg2 := Tree^.Nodes[Arg1].NextSibling;
        end
        else if (ValueNode >= 0) and
                (Tree^.Nodes[ValueNode].Kind = akIdentifier) then
          Arg1 := ValueNode
        else
          Arg1 := -1;
        Routine := -1;
        if Arg1 >= 0 then
          Routine := CalledRoutine(Arg1);
        if (Routine >= 0) and Routines[Routine].ResultByRef then
        begin
          { Для результату-запису окремого слота немає: прихований вказівник
            на призначення приходить додатковим аргументом, одразу за
            звичайними (так його читає і FindSymbol, і EmitReturn). }
          EmitAddress(plReference, 16 + 8 * Routines[Current].ParameterCount, 0);
          Emit($50);                   { push адреси призначення }
          ResultDestPending := True;
          Invoke(Routine, Arg2, ValueNode);
          if Failure <> ceNone then
            Exit;
        end
        else if IsDesignatorNode(ValueNode) then
        begin
          { Exit(T) для змінної-запису - те саме ціле копіювання, що й
            R := T: джерело через Designator, призначення - прихований
            вказівник результату. }
          EmitAddress(plReference, 16 + 8 * Routines[Current].ParameterCount, 0);
          Emit($50);                   { push адреси призначення }
          Designator(ValueNode, ArgDesc, ArgWritable);
          if Failure <> ceNone then
            Exit;
          if ArgDesc <> Routines[Current].ResultDesc then
          begin
            Fail(ceTypeMismatch, ValueNode);
            Exit;
          end;
          Emit3($48, $89, $C6);        { mov rsi, rax: джерело }
          Emit($5F);                   { pop rdi: призначення }
          Emit($B9);                   { mov ecx, розмір }
          EmitNumber(Descs[ArgDesc].Size, 4);
          Emit2($F3, $A4);             { rep movsb }
        end
        else
        begin
          Fail(ceTypeMismatch, Argument);
          Exit;
        end;
      end
      else if Descs[Routines[Current].ResultDesc].ShortStr and
              IsCopyCall(ValueNode) then
      begin
        { Exit(Copy(...)): результат-ShortString повертається прихованим
          вказівником, тож Copy пише просто в нього. }
        EmitAddress(plReference, 16 + 8 * Routines[Current].ParameterCount, 0);
        EmitCopyToDest(ValueNode, Routines[Current].ResultDesc);
        if Failure <> ceNone then
          Exit;
      end
      else if Descs[Routines[Current].ResultDesc].ShortStr then
      begin
        { Exit(S) і Exit('літерал') для результату-ShortString: блок
          копіюється в буфер викликача (прихований вказівник у
          [rbp+16+8*ParameterCount]), як це робить присвоєння ShortString -
          з обрізанням до місткості типу результату. Доти цей шлях ішов у
          ExpressionForDesc, який на ShortString-значенні відмовляв
          ceTypeMismatch (стіна ui/src/vy_disk_view.pas:89 `Exit('0')`). }
        EmitAddress(plReference, 16 + 8 * Routines[Current].ParameterCount, 0);
        Emit($50);                     { push rax: буфер результату }
        EmitStringOperandAddress(ValueNode);
        if Failure = ceNone then
        begin
          Emit($59);                   { pop rcx: адреса призначення }
          EmitShortStringCopyToDest(Descs[Routines[Current].ResultDesc].Hi);
        end;
      end
      else
      begin
        ExpressionForDesc(Argument, Routines[Current].ResultDesc);
        EmitStore(StoreType(Routines[Current].ResultDesc), plFrame, ResultSlot, 0);
      end;
    end;
    { Exit зсередини try..finally виконує блоки "нарешті" зсередини
      назовні, як FPC, і лише тоді повертається. Значення результату вже
      записане вище: зміна Result у "нарешті" теж потрапить у результат. }
    for TryLevel := TryDepth - 1 downto 0 do
    begin
      SavedTryDepth := TryDepth;
      TryDepth := TryLevel;
      Statement(TryFinallyBody[TryLevel]);
      TryDepth := SavedTryDepth;
    end;
    if Current >= 0 then
      EmitReturn
    else
    begin
      { `Exit` у головній програмі завершує процес із кодом ExitCode. }
      if Target = ctLinux then
        EmitLoad(ttLongInt, plGlobal, ExitCodeSlot, 0)
      else
        Emit2($31, $C0);
      EmitExit;
    end;
  end
  else if (NameIs(Callee, 'assign') or NameIs(Callee, 'assignfile')) and
          (CalledRoutine(Callee) < 0) then
    FileAssign(Node, Callee, Argument)
  else if NameIs(Callee, 'reset') and (CalledRoutine(Callee) < 0) then
    FileReset(Node, Callee, Argument)
  else if NameIs(Callee, 'blockread') and (CalledRoutine(Callee) < 0) then
    FileBlockRead(Node, Callee, Argument)
  else if (NameIs(Callee, 'close') or NameIs(Callee, 'closefile')) and
          (CalledRoutine(Callee) < 0) then
    FileClose(Node, Callee, Argument)
  else if NameIs(Callee, 'inc') then
    IncDec(Node, Callee, Argument, False)
  else if NameIs(Callee, 'dec') then
    IncDec(Node, Callee, Argument, True)
  else if (NameIs(Callee, 'write') or NameIs(Callee, 'writeln')) and
          (CalledRoutine(Callee) < 0) then
    WriteStatement(Node, Callee, Argument)
  else if NameIs(Callee, 'str') and (CalledRoutine(Callee) < 0) then
    StrStatement(Node, Argument)
  else if NameIs(Callee, 'val') and (CalledRoutine(Callee) < 0) then
    ValStatement(Node, Argument)
  else if BuiltinNameIs(Callee, 'delete') then
    DeleteStatement(Node, Argument)
  else if BuiltinNameIs(Callee, 'insert') then
    InsertStatement(Node, Argument)
  else if NameIs(Callee, 'getmemorymanager') and
          (CalledRoutine(Callee) < 0) then
    MemoryManagerCall(Node, Argument, True)
  else if NameIs(Callee, 'setmemorymanager') and
          (CalledRoutine(Callee) < 0) then
    MemoryManagerCall(Node, Argument, False)
  else
  begin
    Routine := IndirectRoutine(Callee);
    if Routine < 0 then
      Routine := CalledRoutine(Callee);
    if Routine < 0 then
      Fail(ceUnknownName, Node)
    else if Routines[Routine].ResultByRef then
    begin
      { Результат-запис (і ShortString) повертається прихованим вказівником
        на призначення. Коли виклик стоїть оператором, призначення немає -
        і підпрограма писала б за вказівником, якого ніхто не передав
        (звідси псування пам'яті й падіння). Місце під відкинутий
        результат беремо на стеку на час самого виклику. }
      Scratch := Descs[Routines[Routine].ResultDesc].Size;
      if Scratch < 1 then
        Scratch := 1;
      Emit3($48, $81, $EC);              { sub rsp, Scratch }
      EmitNumber(Scratch, 4);
      Emit3($48, $89, $E0);              { mov rax, rsp }
      Emit($50);                         { push адреси результату }
      ResultDestPending := True;
      Invoke(Routine, Argument, Node);
      if Failure = ceNone then
      begin
        Emit3($48, $81, $C4);            { add rsp, Scratch }
        EmitNumber(Scratch, 4);
      end;
    end
    else
      Invoke(Routine, Argument, Node);
  end;
end;

function BlankSymbol: TSymbol; forward;

{ FPC Default(TRecord) занулює весь запис. Підтримуємо лише присвоєння
  запису точно того самого вже описаного record-типу. }
function EmitDefaultRecordToAddress(Node, DestinationDesc: LongInt): Boolean;
var
  Callee, TypeNode, TypeIndex, TypeOffset, TypeLength, SourceDesc: LongInt;
begin
  EmitDefaultRecordToAddress := False;
  if (Node < 0) or (Tree^.Nodes[Node].Kind <> akCallExpression) then
    Exit;
  Callee := Tree^.Nodes[Node].FirstChild;
  if (Callee < 0) or not BuiltinIs(Callee, 'default') then
    Exit;
  EmitDefaultRecordToAddress := True;
  TypeNode := Tree^.Nodes[Callee].NextSibling;
  if (TypeNode < 0) or (Tree^.Nodes[TypeNode].NextSibling >= 0) or
     (Tree^.Nodes[TypeNode].Kind <> akIdentifier) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  if DestinationDesc < 0 then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  if Descs[DestinationDesc].Kind <> dkRecord then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  TypeOffset := Tree^.Nodes[TypeNode].StartOffset;
  TypeLength := NodeLength(TypeNode);
  TypeIndex := FindUserType(TypeOffset, TypeLength);
  if TypeIndex < 0 then
  begin
    Fail(ceTypeMismatch, TypeNode);
    Exit;
  end;
  SourceDesc := UserTypes[TypeIndex].Desc;
  if SourceDesc <> DestinationDesc then
  begin
    Fail(ceTypeMismatch, TypeNode);
    Exit;
  end;
  if (SourceDesc < 0) or (Descs[SourceDesc].Kind <> dkRecord) then
  begin
    Fail(ceTypeMismatch, TypeNode);
    Exit;
  end;
  EmitZeroAddressBytes(Descs[DestinationDesc].Size);
end;

{ Присвоєння місцю, що задане індексами, полями чи вказівником. Дерево не
  зберігає порядок селекторів ліворуч, тому йдемо за текстом. }
procedure AssignGeneral(Node: TAstNodeId; UseRoot: Boolean;
  const Root: TSymbol);
var
  First, Last, Cursor, ValueNode, Callee: TAstNodeId;
  Symbol: TSymbol;
  Lex: TLexer;
  Tok, Inner: TToken;
  E: TExpr;
  D, D2, Depth, Count, I, Routine, CastDesc, TempSlot: LongInt;
  Writable, Writable2, Done, AddressReady, Paren: Boolean;
  PoolOff, StrLen: LongInt;
begin
  First := Tree^.Nodes[Node].FirstChild;
  Last := Tree^.Nodes[Node].LastChild;
  Cursor := NextOf(First);
  AddressReady := False;
  CastDesc := -1;
  Paren := (not UseRoot) and (Tree^.Nodes[First].Kind = akExpression);
  if Paren then
  begin
    { (вираз)^ := v: адресу й тип цілі дає той самий код, що й для читання. }
    ValueNode := First;
    while (ValueNode >= 0) and (Tree^.Nodes[ValueNode].Kind = akExpression) do
      ValueNode := Tree^.Nodes[ValueNode].LastChild;
    if (ValueNode < 0) or
       (Tree^.Nodes[ValueNode].Kind <> akDereferenceExpression) or
       (Cursor <> Last) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    Symbol := BlankSymbol;
    Designator(ValueNode, D, Writable);
    if Failure <> ceNone then
      Exit;
  end
  else
  { Приведення типу в цілі присвоєння: PByte(X)^ := v. PByte - ім'я типу,
    а не змінної, тож FindSymbol тут не годиться: адресу дає вираз у
    дужках, а тип цілі - те, на що вказує тип приведення. }
  if (not UseRoot) and (TokenAfter(First) = tkLParen) then
  begin
    CastDesc := CastPointerDesc(First);
    if CastDesc < 0 then
    begin
      Fail(ceUnknownName, First);
      Exit;
    end;
    if (Cursor < 0) or (Cursor = Last) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    { Аргумент приведення лежить під обгорткою akExpression; повний вираз -
      останній нащадок обгортки, перед ним парсер лишає проміжні вузли. }
    ValueNode := Cursor;
    if Tree^.Nodes[ValueNode].Kind = akExpression then
      ValueNode := Tree^.Nodes[ValueNode].LastChild;
    if ValueNode < 0 then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    { Масив у приведенні: PByte(Buf)[I] := v. Скалярного значення в нього
      немає, тож Expression відмовляє; адресу дає Designator - у rax лягає
      адреса змінної, як і від @Buf[0]. Запис не входить: у FPC PByte(Rec)
      перечитує байти запису як значення вказівника. }
    if (Tree^.Nodes[ValueNode].Kind = akIdentifier) and
       FindSymbol(ValueNode, Symbol) and (not Symbol.IsConst) and
       (Symbol.TypeId = ttNone) and (Symbol.Desc >= 0) and
       (Descs[Symbol.Desc].Kind = dkArray) then
    begin
      Designator(ValueNode, D2, Writable2);
      if Failure <> ceNone then
        Exit;
      AddressReady := True;
    end
    else
    begin
      E := Expression(ValueNode);
      if Failure <> ceNone then
        Exit;
      if not (E.Cls in [ecS, ecU, ecP]) then
      begin
        Fail(ceTypeMismatch, ValueNode);
        Exit;
      end;
      AddressReady := True;
    end;
  end;
  if AddressReady then
  begin
    Symbol := BlankSymbol;
    D := CastDesc;
    Writable := True;
  end
  else if not Paren then
  begin
    if UseRoot then
      Symbol := Root
    else if not FindSymbol(First, Symbol) then
    begin
      Fail(ceUnknownName, First);
      Exit;
    end;
    if Symbol.IsConst then
    begin
      Fail(ceTypeMismatch, First);
      Exit;
    end;
    EmitAddress(Symbol.Place, Symbol.Displacement, Symbol.Level);
    D := Symbol.Desc;
    Writable := not (Symbol.ReadOnly or
      IsLoopVariable(Symbol.Place, Symbol.Displacement));
  end;
  LexerInit(Lex, Text + Tree^.Nodes[First].EndOffset,
    TextLength - Tree^.Nodes[First].EndOffset);
  Done := Paren;                         { ціль у дужках уже порахована }
  while (not Done) and (Failure = ceNone) do
  begin
    Tok := LexerNext(Lex);
    case Tok.Kind of
      tkAssign:
        Done := True;
      tkLBracket:
        begin
          if AddressReady then
          begin
            { `PChar(S)[I] := v`: приведення дало значення вказівника в rax,
              а StepIndex читає вказівник із слоту. Кладемо його в тимчасове
              місце арени й передаємо адресу слота. }
            TempSlot := AllocTemp(8);
            if TempSlot < 0 then
            begin
              Fail(ceTooLarge, Node);
              Exit;
            end;
            Emit($50);                   { push rax: значення вказівника }
            EmitTempAddress(TempSlot);   { rax: адреса слота }
            Emit($59);                   { pop rcx }
            Emit3($48, $89, $08);        { mov [rax], rcx }
            AddressReady := False;
          end;
          Depth := 1;
          Count := 1;
          repeat
            Inner := LexerNext(Lex);
            case Inner.Kind of
              tkLBracket, tkLParen: Inc(Depth);
              tkRBracket, tkRParen: Dec(Depth);
              tkComma: if Depth = 1 then Inc(Count);
              tkEof, tkInvalid: Fail(ceUnsupported, Node);
            end;
          until (Depth = 0) or (Failure <> ceNone);
          for I := 1 to Count do
            if Failure = ceNone then
            begin
              if (Cursor < 0) or (Cursor = Last) or
                 (Tree^.Nodes[Cursor].Kind <> akExpression) then
                Fail(ceUnsupported, Node)
              else
              begin
                { Запис у елемент AnsiString: copy-on-write, якщо блок
                  спільний (стала пулу); rax - адреса слота рядка. }
                if IsAnsiDesc(D) then
                begin
                  EmitUniqueAnsiSlot(Node);
                  Writable := True;
                end;
                StepIndex(D, Cursor);
                Cursor := NextOf(Cursor);
              end;
            end;
        end;
      tkDot:
        begin
          Inner := LexerNext(Lex);
          if (Inner.Kind <> tkIdentifier) or (Cursor < 0) or (Cursor = Last) or
             (Tree^.Nodes[Cursor].Kind <> akIdentifier) then
            Fail(ceUnsupported, Node)
          else
          begin
            StepField(D, Cursor, Writable);
            Cursor := NextOf(Cursor);
          end;
        end;
      tkLParen:
        if AddressReady then
        begin
          { Дужки приведення вже пораховані як адреса цілі - лишається
            пропустити їх у тексті, не генеруючи нічого вдруге. }
          Depth := 1;
          repeat
            Inner := LexerNext(Lex);
            case Inner.Kind of
              tkLParen, tkLBracket: Inc(Depth);
              tkRParen, tkRBracket: Dec(Depth);
              tkEof, tkInvalid: Fail(ceUnsupported, Node);
            end;
          until (Depth = 0) or (Failure <> ceNone);
          Cursor := NextOf(Cursor);
        end
        else
          Fail(ceUnsupported, Node);
      tkCaret:
        begin
          if AddressReady then
          begin
            { Адреса вже в rax: ^ лише знімає один рівень вказівника, без
              завантаження з пам'яті (його зробив би StepDeref). }
            if not IsPointerDesc(D) or (Descs[D].Target < 0) then
            begin
              Fail(ceTypeMismatch, Node);
              Exit;
            end;
            D := Descs[D].Target;
            AddressReady := False;
          end
          else
            StepDeref(D, Node);
          Writable := True;
        end;
    else
      Fail(ceUnsupported, Node);
    end;
  end;
  if Failure <> ceNone then
    Exit;
  { Приведення в цілі без `^` (наприклад `PByte(X) := v`) лишило б у rax
    адресу, і код пішов би у збереження за адресою замість відмови.
    Сьогодні це недосяжно - парсер інакше будує вузол - але запобіжник
    коштує один рядок і прибирає залежність від чужої поведінки. }
  if AddressReady then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  if (Cursor <> Last) or (D < 0) or not Writable then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  if (Descs[D].Kind in [dkScalar, dkEnum, dkPointer, dkSet]) or
     IsAnsiDesc(D) then
  begin
    Emit($50);                           { push rax: адреса }
    ExpressionForDesc(Last, D);
    Emit($59);                           { pop rcx }
    EmitStoreAtRcx(StoreType(D));
  end
  else
  begin
    { Ціле копіювання запису чи масиву того ж типу. }
    ValueNode := Last;
    while Tree^.Nodes[ValueNode].Kind = akExpression do
      ValueNode := Tree^.Nodes[ValueNode].LastChild;
    if EmitDefaultRecordToAddress(ValueNode, D) then
      Exit;
    { Короткий рядок приймає літерал: довжина й копія не перевищують
      місткість його типу, як у FPC. }
    if (ValueNode >= 0) and Descs[D].ShortStr and
       (Tree^.Nodes[ValueNode].Kind = akStringLiteral) then
    begin
      PoolOff := PoolAddLiteral(ValueNode);
      if Failure <> ceNone then
        Exit;
      StrLen := PoolLength - PoolOff - 1;
      if StrLen < 0 then
      begin
        Fail(ceTooLarge, ValueNode);
        Exit;
      end;
      if StrLen > Descs[D].Hi then
        StrLen := Descs[D].Hi;
      Emit3($48, $89, $C7);              { mov rdi, rax: адреса призначення }
      Emit($C6); Emit($07); EmitNumber(StrLen, 1);  { mov byte [rdi], довжина }
      LoadPoolAddress(PoolOff, ValueNode);           { rax: байти літерала }
      Emit3($48, $89, $C6);              { mov rsi, rax }
      Emit3($48, $FF, $C7);              { inc rdi }
      Emit($B9); EmitNumber(StrLen, 4);  { mov ecx, довжина }
      Emit2($F3, $A4);                   { rep movsb }
      Exit;
    end;
    { ShortString приймає і Copy(...): адреса призначення вже в rax, тож
      Copy пише прямо в неї. }
    { Символьний літерал ('a' або #97) у ShortString - це рядок з одного
      символа, як у FPC: довжина 1 і сам байт. Без цього стала лишалась
      типу Char, і присвоєння відмовляло з "типи не збігаються". }
    if (ValueNode >= 0) and Descs[D].ShortStr and
       (Tree^.Nodes[ValueNode].Kind = akCharacterLiteral) then
    begin
      Emit3($48, $89, $C7);              { mov rdi, rax: адреса призначення }
      Emit($C6); Emit($07); EmitNumber(1, 1);            { mov byte [rdi], 1 }
      Emit($C6); Emit($47); Emit($01);
      EmitNumber(Tree^.Nodes[ValueNode].Value, 1);   { mov byte [rdi+1], байт }
      Exit;
    end;
    if (ValueNode >= 0) and Descs[D].ShortStr and IsCopyCall(ValueNode) then
    begin
      EmitCopyToDest(ValueNode, D);
      Exit;
    end;
    { AnsiString у ShortString: FPC перетворює неявно й обрізає до місткості
      призначення. Без цієї гілки `WsmHwInfo.Brand := WsmHwBrandText(Regs)`
      (string[48] := string) у kernel/src/wsm.hwreport.pas відмовляв
      ceTypeMismatch. }
    if Descs[D].ShortStr and IsAnsiOperand(ValueNode) then
    begin
      Emit($50);                         { push адреси призначення }
      if not EmitAnsiOperand(ValueNode) then
      begin
        if Failure = ceNone then
          Fail(ceTypeMismatch, ValueNode);
        Exit;
      end;
      Emit($59);                         { pop rcx: адреса призначення }
      EmitAnsiToShortStringDest(Descs[D].Hi);
      Exit;
    end;
    { Символ у ShortString-призначення (`S := C`): FPC робить рядок із
      одного знака. Шлях дизаріїв нижче порівнює дескриптори й відмовляв
      би ceTypeMismatch, бо в Char інший дескриптор. }
    if Descs[D].ShortStr and IsCharOperandNode(ValueNode) and
       not IsStringOperandNode(ValueNode) then
    begin
      Emit($50);                         { push адреси призначення }
      EmitStringOperandAddress(ValueNode);
      if Failure <> ceNone then
        Exit;
      Emit($59);                         { pop rcx: адреса призначення }
      EmitShortStringCopyToDest(Descs[D].Hi);
      Exit;
    end;
    if not IsDesignatorNode(ValueNode) then
    begin
      { Рядкова конкатенація або символ у ShortString-призначення. Адреса
        призначення вже в rax, тож зберігаємо її, обчислюємо блок-джерело і
        копіюємо байти з обрізанням до місткості призначення - так робить FPC.
        Символ-значення (C, C + C, C + 'b') FPC теж приймає в H- режимі. }
      if Descs[D].ShortStr and IsStringOrCharValue(ValueNode) then
      begin
        Emit($50);                       { push адреси призначення }
        EmitStringOperandAddress(ValueNode);
        if Failure <> ceNone then
          Exit;
        Emit($59);                       { pop rcx: адреса призначення }
        EmitShortStringCopyToDest(Descs[D].Hi);
        Exit;
      end;
      { Результат-запис із виклику: адреса призначення вже в rax.
        Кладемо її прихованим аргументом і не копіюємо нічого -
        підпрограма пише просто в призначення. Виклик без дужок
        приходить як akIdentifier: аргументів тоді немає. }
      Callee := -1;
      if Tree^.Nodes[ValueNode].Kind = akCallExpression then
        Callee := Tree^.Nodes[ValueNode].FirstChild
      else if Tree^.Nodes[ValueNode].Kind = akIdentifier then
        Callee := ValueNode;
      if Callee >= 0 then
      begin
        Routine := CalledRoutine(Callee);
        if (Routine >= 0) and Routines[Routine].ResultByRef then
        begin
          Emit($50);                     { push адреси призначення }
          ResultDestPending := True;
          if Tree^.Nodes[ValueNode].Kind = akCallExpression then
            Invoke(Routine, Tree^.Nodes[Callee].NextSibling, ValueNode)
          else
            Invoke(Routine, -1, ValueNode);
          Exit;
        end;
      end;
      Fail(ceTypeMismatch, ValueNode);
      Exit;
    end;
    Emit($50);
    Designator(ValueNode, D2, Writable2);
    if (Failure = ceNone) and (D2 <> D) then
      Fail(ceTypeMismatch, ValueNode);
    if Failure <> ceNone then
      Exit;
    Emit3($48, $89, $C6);                { mov rsi, rax }
    Emit($5F);                           { pop rdi }
    Emit($B9);                           { mov ecx, розмір }
    EmitNumber(Descs[D].Size, 4);
    Emit2($F3, $A4);                     { rep movsb }
  end;
end;

procedure Assignment(Node: TAstNodeId);
var
  First: TAstNodeId;
  Symbol: TSymbol;
  Offset, Length: LongInt;
begin
  First := Tree^.Nodes[Node].FirstChild;
  Symbol := BlankSymbol;
  if QualifiedTarget(Node, Symbol) then
  begin
    { `Модуль.Ім'я := значення` - та сама скалярна змінна, лише названа
      явно разом із модулем. }
    if Symbol.IsConst or Symbol.ReadOnly then
      Fail(ceTypeMismatch, First)
    else if IsEnumerationDesc(Symbol.Desc) or IsSetDesc(Symbol.Desc) then
      ExpressionForDesc(Tree^.Nodes[Node].LastChild, Symbol.Desc)
    else
      ExpressionFor(Tree^.Nodes[Node].LastChild, Symbol.TypeId);
    if Failure = ceNone then
      StoreTo(Symbol);
    Exit;
  end;
  { Не ім'я ліворуч - це (P + O)^ := V, вираз цілком. }
  if (Tree^.Nodes[First].Kind = akExpression) or
     (TokenAfter(First) <> tkAssign) then
  begin
    AssignGeneral(Node, False, Symbol);
    Exit;
  end;
  if not FindSymbol(First, Symbol) then
  begin
    { Ім'я самої функції ліворуч - це її результат. }
    NameSpan(First, Offset, Length);
    if InFunction and SameName(Routines[Current].Offset,
      Routines[Current].Length, Offset, Length) and
      (Routines[Current].ResultDesc > 0) then
    begin
      Symbol := BlankSymbol;
      Symbol.Place := plFrame;
      Symbol.Displacement := ResultSlot;
      Symbol.TypeId := ScalarOf(Routines[Current].ResultDesc);
      Symbol.Desc := Routines[Current].ResultDesc;
    end
    else
    begin
      Fail(ceUnknownName, First);
      Exit;
    end;
  end;
  if Symbol.TypeId = ttNone then
    AssignGeneral(Node, True, Symbol)
  else if Symbol.IsConst or Symbol.ReadOnly or
     IsLoopVariable(Symbol.Place, Symbol.Displacement) then
    Fail(ceTypeMismatch, First)
  else
  begin
    { Перелік і множина мають власний дескриптор: перевіряти присвоєння
      треба за ним, а не за скалярним TypeId, інакше `S := T` для множин
      виглядає як "множина в LongWord" і відмовляє. }
    if IsEnumerationDesc(Symbol.Desc) or IsSetDesc(Symbol.Desc) then
      ExpressionForDesc(Tree^.Nodes[Node].LastChild, Symbol.Desc)
    else
      ExpressionFor(Tree^.Nodes[Node].LastChild, Symbol.TypeId);
    StoreTo(Symbol);
  end;
end;

{ Облік вкладених циклів для break/continue. На кожен цикл тримаємо адресу
  початку наступної ітерації та межу в спільному списку стрибків виходу:
  break не знає, де закінчується його цикл, тож усі його стрибки патчаться
  одним махом у LeaveLoop, коли цикл уже догенерований. }
procedure EnterLoop(ContinueAt: LongInt);
begin
  ContinueTarget[LoopNest] := ContinueAt;
  BreakStart[LoopNest] := BreakCount;
  ContinueStart[LoopNest] := ContinueCount;
  Inc(LoopNest);
end;

{ Patch continue-стрибків на поточну адресу: викликається там, де починається
  наступна ітерація, коли ця адреса вже відома. }
procedure LandContinues;
var
  I: LongInt;
begin
  for I := ContinueStart[LoopNest - 1] to ContinueCount - 1 do
    Land(ContinueJumps[I]);
  ContinueCount := ContinueStart[LoopNest - 1];
end;

procedure LeaveLoop;
var
  I: LongInt;
begin
  Dec(LoopNest);
  for I := BreakStart[LoopNest] to BreakCount - 1 do
    Land(BreakJumps[I]);
  BreakCount := BreakStart[LoopNest];
  ContinueCount := ContinueStart[LoopNest];
end;

procedure ForStatement(Node: TAstNodeId);
var
  Variable, StartNode, EndNode, Body: TAstNodeId;
  Symbol: TSymbol;
  Descending: Boolean;
  E, B: TExpr;
  Head, Skip, Done: LongInt;
  Unsigned: Boolean;
begin
  Variable := Tree^.Nodes[Node].FirstChild;
  StartNode := Tree^.Nodes[Variable].NextSibling;
  EndNode := Tree^.Nodes[StartNode].NextSibling;
  Body := Tree^.Nodes[EndNode].NextSibling;
  if (Body < 0) or (Tree^.Nodes[Body].NextSibling >= 0) or
     (Tree^.Nodes[Variable].Kind <> akIdentifier) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  if not FindSymbol(Variable, Symbol) then
  begin
    Fail(ceUnknownName, Variable);
    Exit;
  end;
  { Лічильник - ціла змінна. Місце не має значення: глобальна змінна в
    підпрограмі адресується так само, як у програмі (база в r15, її зберігає
    кожен виклик), тож `for I := ...` над глобальною `I` у процедурі - те саме,
    що локальна. Раніше тут стояла заборона "в підпрограмі лише локальна":
    вона лишилася від першого кроку кодогенерації, коли глобальні змінні
    з підпрограм ще не читалися, і тримала самозбір драйвера (WriteAst). }
  if Symbol.IsConst or Symbol.ReadOnly or (Symbol.Place = plReference) or
     (Symbol.Place = plStatic) or
     not IsInteger(Symbol.TypeId) or IsLoopVariable(Symbol.Place,
       Symbol.Displacement) or (LoopCount >= MaxLoops) then
  begin
    Fail(ceUnsupported, Variable);
    Exit;
  end;
  Descending := TokenAfter(StartNode) = tkDownto;
  if (not Descending) and (TokenAfter(StartNode) <> tkTo) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Unsigned := Symbol.TypeId = ttQWord;

  ExpressionForDesc(StartNode, Symbol.Desc);
  StoreTo(Symbol);
  E := Expression(EndNode);
  if Failure <> ceNone then
    Exit;
  B := ExprOfDesc(Symbol.Desc);
  { Межу перетворює у тип лічильника лише перевірений випадок. }
  if not AssignableDesc(Symbol.Desc, E) or
     (not IsEnumerationDesc(Symbol.Desc) and
       (not E.IsConst and ((E.Cls = ecU) <> Unsigned) and
        not (E.Cls = ecS))) or
     (not IsEnumerationDesc(Symbol.Desc) and not E.IsConst and
       (E.Bits > B.Bits)) or
     (not IsEnumerationDesc(Symbol.Desc) and not E.IsConst and
       (E.Bits = B.Bits) and (E.Narrow <> B.Narrow)) then
  begin
    Fail(ceTypeMismatch, EndNode);
    Exit;
  end;
  Emit($50);                             { push rax: межа }

  Loops[LoopCount].Place := Symbol.Place;
  Loops[LoopCount].Displacement := Symbol.Displacement;
  Inc(LoopCount);
  EnterLoop(-1);

  Head := Size;
  EmitLoad(Symbol.TypeId, Symbol.Place, Symbol.Displacement, Symbol.Level);
  Emit4($48, $3B, $04, $24);             { cmp rax, [rsp] }
  if Unsigned then
  begin
    if Descending then Skip := Jump($0F, $82)   { jb }
    else Skip := Jump($0F, $87);            { ja }
  end
  else
  begin
    if Descending then Skip := Jump($0F, $8C)   { jl }
    else Skip := Jump($0F, $8F);            { jg }
  end;
  Statement(Body);
  { continue у for переходить до кроку лічильника, а не до перевірки умови. }
  LandContinues;
  { Після останньої ітерації лічильник не міняємо: інакше Byte переповнився б. }
  EmitLoad(Symbol.TypeId, Symbol.Place, Symbol.Displacement, Symbol.Level);
  Emit4($48, $3B, $04, $24);
  Done := Jump($0F, $84);                { je }
  if Descending then
    Emit4($48, $83, $E8, $01)            { sub rax, 1 }
  else
    Emit4($48, $83, $C0, $01);           { add rax, 1 }
  StoreTo(Symbol);
  JumpBack($E9, 0, Head);
  Land(Skip);
  Land(Done);
  { break виходить до зняття межі зі стека, тому патчимо його саме тут. }
  LeaveLoop;
  Emit4($48, $83, $C4, $08);             { add rsp, 8 }
  Dec(LoopCount);
end;

procedure CaseStatement(Node: TAstNodeId);
var
  Selector, Arm, Lab, Upper, Stmt, Child: TAstNodeId;
  E, A, B: TExpr;
  BodyJumps: array[0..MaxCaseLabels - 1] of LongInt;
  EndJumps: array[0..MaxCaseLabels - 1] of LongInt;
  Low, High: array[0..MaxCaseLabels - 1] of Int64;
  BodyCount, EndCount, LabelCount, I, NextArm, SkipRange: LongInt;
  Cls: TClass;
begin
  Selector := Tree^.Nodes[Node].FirstChild;
  E := Expression(Selector);
  if Failure <> ceNone then
    Exit;
  if (E.Cls = ecU) and not IsEnumerationDesc(E.Desc) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Cls := E.Cls;
  Emit($50);                             { push rax: селектор }
  EndCount := 0;
  LabelCount := 0;
  Arm := Tree^.Nodes[Selector].NextSibling;
  while (Arm >= 0) and (Tree^.Nodes[Arm].Kind = akCaseArm) and
        (Failure = ceNone) do
  begin
    BodyCount := 0;
    Stmt := Tree^.Nodes[Arm].LastChild;
    Lab := Tree^.Nodes[Arm].FirstChild;
    while (Lab >= 0) and (Lab <> Stmt) and (Failure = ceNone) do
    begin
      if (not TryConst(Lab, A)) or (A.Cls <> Cls) or
         (IsEnumerationDesc(E.Desc) and (A.Desc <> E.Desc)) or
         (not IsEnumerationDesc(E.Desc) and IsEnumerationDesc(A.Desc)) then
      begin
        Fail(ceTypeMismatch, Lab);
        Break;
      end;
      Upper := -1;
      B := A;
      if TokenAfter(Lab) = tkRange then
      begin
        Upper := Tree^.Nodes[Lab].NextSibling;
        if (Upper < 0) or (Upper = Stmt) or not TryConst(Upper, B) or
           (B.Cls <> Cls) or (B.Value < A.Value) or
           (IsEnumerationDesc(E.Desc) and (B.Desc <> E.Desc)) or
           (not IsEnumerationDesc(E.Desc) and IsEnumerationDesc(B.Desc)) then
        begin
          Fail(ceTypeMismatch, Lab);
          Break;
        end;
      end;
      if (E.TypeId <> ttNone) and ((A.Value < TypeMin(E.TypeId)) or
         (B.Value > TypeMax(E.TypeId))) then
      begin
        Fail(ceNumberRange, Lab);
        Break;
      end;
      for I := 0 to LabelCount - 1 do
        if (A.Value <= High[I]) and (B.Value >= Low[I]) then
          Fail(ceDuplicateName, Lab);
      if (LabelCount >= MaxCaseLabels) or (BodyCount >= MaxCaseLabels) then
        Fail(ceTooLarge, Lab);
      if Failure <> ceNone then
        Break;
      Low[LabelCount] := A.Value;
      High[LabelCount] := B.Value;
      Inc(LabelCount);

      Emit4($48, $8B, $04, $24);         { mov rax, [rsp] }
      LoadImmediate(1, A.Value);         { mov rcx, lo }
      Emit3($48, $39, $C8);              { cmp rax, rcx }
      if Upper < 0 then
      begin
        BodyJumps[BodyCount] := Jump($0F, $84);      { je }
        Inc(BodyCount);
      end
      else
      begin
        SkipRange := Jump($0F, $8C);                 { jl }
        LoadImmediate(1, B.Value);
        Emit3($48, $39, $C8);
        BodyJumps[BodyCount] := Jump($0F, $8E);      { jle }
        Inc(BodyCount);
        Land(SkipRange);
      end;
      if Upper >= 0 then
        Lab := Tree^.Nodes[Upper].NextSibling
      else
        Lab := Tree^.Nodes[Lab].NextSibling;
    end;
    if Failure <> ceNone then
      Exit;
    NextArm := Jump($E9, 0);
    for I := 0 to BodyCount - 1 do
      Land(BodyJumps[I]);
    Emit4($48, $83, $C4, $08);           { add rsp, 8 }
    Statement(Stmt);
    if EndCount >= MaxCaseLabels then
    begin
      Fail(ceTooLarge, Arm);
      Exit;
    end;
    EndJumps[EndCount] := Jump($E9, 0);
    Inc(EndCount);
    Land(NextArm);
    Arm := Tree^.Nodes[Arm].NextSibling;
  end;
  if Failure <> ceNone then
    Exit;
  { Решта дітей - оператори гілки else. }
  Emit4($48, $83, $C4, $08);
  Child := Arm;
  while (Child >= 0) and (Failure = ceNone) do
  begin
    Statement(Child);
    Child := Tree^.Nodes[Child].NextSibling;
  end;
  for I := 0 to EndCount - 1 do
    Land(EndJumps[I]);
end;

{$I kistochka_codegen_asm.inc}

procedure Statement(Node: TAstNodeId);
var
  First, Second, Third, Child: TAstNodeId;
  SkipThen, SkipElse, Start: LongInt;
begin
  if (Failure <> ceNone) or (Node < 0) then
    Exit;
  First := Tree^.Nodes[Node].FirstChild;

  case Tree^.Nodes[Node].Kind of
    akCompoundStatement:
      begin
        Child := First;
        while Child >= 0 do
        begin
          Statement(Child);
          Child := Tree^.Nodes[Child].NextSibling;
        end;
      end;

    akEmptyStatement: ;

    akAssignment:
      Assignment(Node);

    akCallExpression:
      Call(Node);

    akIfStatement:
      begin
        Second := Tree^.Nodes[First].NextSibling;
        if Second < 0 then
        begin
          Fail(ceUnsupported, Node);
          Exit;
        end;
        Third := Tree^.Nodes[Second].NextSibling;
        Condition(First);
        SkipThen := JumpIfFalse;
        Statement(Second);
        if Third < 0 then
          Land(SkipThen)
        else
        begin
          SkipElse := Jump($E9, 0);
          Land(SkipThen);
          Statement(Third);
          Land(SkipElse);
        end;
      end;

    akWhileStatement:
      begin
        Second := Tree^.Nodes[First].NextSibling;
        Start := Size;
        EnterLoop(Start);
        { Сюди повертає перехід назад, тож перша інструкція умови не може
          спиратися на те, що лишилось у rax від попереднього запису:
          при другій ітерації rax уже інший. }
        LastStoreEnd := -1;
        Condition(First);
        SkipThen := JumpIfFalse;
        Statement(Second);
        JumpBack($E9, 0, Start);
        Land(SkipThen);
        LeaveLoop;
      end;

    akRepeatStatement:
      begin
        { Оператори тіла, а останній нащадок - умова виходу. }
        Start := Size;
        { Наступна ітерація repeat починається з перевірки умови, а не з
          початку тіла, тож ціль continue ставимо вже після тіла. }
        EnterLoop(-1);
        { Тіло - ціль переходу назад, коли умова хибна: перший запис у тілі
          не можна склеювати з читанням, що лишилось від коду до циклу. }
        LastStoreEnd := -1;
        Child := First;
        while (Child >= 0) and (Tree^.Nodes[Child].NextSibling >= 0) do
        begin
          Statement(Child);
          Child := Tree^.Nodes[Child].NextSibling;
        end;
        { Тіло вже згенероване, тож continue у ньому чекає на цю адресу. }
        LandContinues;
        Condition(Child);
        SkipThen := JumpIfFalse;
        { Умова хибна - повернутися на початок. }
        Patch(SkipThen, Start - (SkipThen + 4));
        LeaveLoop;
      end;

    akForStatement:
      ForStatement(Node);

    akBreakStatement:
      begin
        if (LoopNest <= 0) or (BreakCount >= MaxBreakJumps) then
        begin
          Fail(ceUnsupported, Node);
          Exit;
        end;
        BreakJumps[BreakCount] := Jump($E9, 0);   { jmp - адреса в LeaveLoop }
        Inc(BreakCount);
      end;

    akContinueStatement:
      begin
        if LoopNest <= 0 then
        begin
          Fail(ceUnsupported, Node);
          Exit;
        end;
        if ContinueTarget[LoopNest - 1] >= 0 then
          JumpBack($E9, 0, ContinueTarget[LoopNest - 1])
        else
        begin
          { for: крок лічильника ще не згенерований - патчимо пізніше. }
          if ContinueCount >= MaxBreakJumps then
          begin
            Fail(ceUnsupported, Node);
            Exit;
          end;
          ContinueJumps[ContinueCount] := Jump($E9, 0);
          Inc(ContinueCount);
        end;
      end;

    akCaseStatement:
      CaseStatement(Node);

    akAssemblerStatement:
      AsmStatement(Node, AsmRoutine);

    akTryFinallyStatement:
      begin
        { Винятків у підмножині немає, тож "нарешті" - це звичайна
          послідовність одразу після тіла: іншого шляху вийти з try немає,
          крім `exit`, який тут відмовлено. }
        Second := Tree^.Nodes[First].NextSibling;
        if (First < 0) or (Second < 0) or
           (Tree^.Nodes[Second].NextSibling >= 0) then
        begin
          Fail(ceUnsupported, Node);
          Exit;
        end;
        if TryDepth >= KISTOCHKA_MAX_TRY_DEPTH then
        begin
          Fail(ceTooLarge, Node);
          Exit;
        end;
        TryFinallyBody[TryDepth] := Second;
        Inc(TryDepth);
        Statement(First);
        Dec(TryDepth);
        Statement(Second);
      end;
  else
    Fail(ceUnsupported, Node);
  end;
end;

{ ---------- оголошення ---------- }

{ Імена, які в підмножині не можна перевизначати. }
function Reserved(Node: TAstNodeId): Boolean;
var
  Offset, Length: LongInt;
begin
  NameSpan(Node, Offset, Length);
  Reserved := WordIs(Offset, Length, 'halt') or
    WordIs(Offset, Length, 'runerror') or
    WordIs(Offset, Length, 'exit') or WordIs(Offset, Length, 'inc') or
    WordIs(Offset, Length, 'dec') or WordIs(Offset, Length, 'ord') or
    WordIs(Offset, Length, 'chr') or WordIs(Offset, Length, 'sizeof') or
    (TypeByName(Offset, Length) <> ttNone);
end;

function TakenInModule(Node: TAstNodeId): Boolean;
var
  Offset, Length: LongInt;
begin
  NameSpan(Node, Offset, Length);
  TakenInModule := Reserved(Node) or (FindOwnGlobal(Offset, Length) >= 0) or
    (FindOwnUserType(Offset, Length) >= 0) or
    (FindOwnRoutine(Offset, Length) >= 0) or
    ((ProgramName >= 0) and SameName(PtrInt(Text) + Offset, Length,
      Tree^.Nodes[ProgramName].StartOffset, NodeLength(ProgramName)));
end;

procedure AddGlobal(Node: TAstNodeId; const Symbol: TSymbol);
begin
  if TakenInModule(Node) then
    Fail(ceDuplicateName, Node)
  else if GlobalCount >= KISTOCHKA_MAX_VARIABLES then
    Fail(ceTooLarge, Node)
  else
  begin
    Globals[GlobalCount] := Symbol;
    Globals[GlobalCount].Module := CompilingModule;
    NameAddress(Node, Globals[GlobalCount].Offset, Globals[GlobalCount].Length);
    Inc(GlobalCount);
  end;
end;

procedure AddLocal(Node: TAstNodeId; const Symbol: TSymbol);
var
  Offset, Length: LongInt;
begin
  NameSpan(Node, Offset, Length);
  if Reserved(Node) or (FindLocal(Offset, Length) >= 0) or
     SameName(Routines[Current].Offset, Routines[Current].Length,
       Offset, Length) or
     (InFunction and WordIs(Offset, Length, 'result') and
       ResultNameAvailable) then
    Fail(ceDuplicateName, Node)
  else if LocalCount >= KISTOCHKA_MAX_LOCALS then
    Fail(ceTooLarge, Node)
  else
  begin
    Locals[LocalCount] := Symbol;
    Locals[LocalCount].Offset := PtrInt(Text) + Offset;
    Locals[LocalCount].Length := Length;
    Inc(LocalCount);
  end;
end;

function BlankSymbol: TSymbol;
begin
  BlankSymbol.Offset := 0;
  BlankSymbol.Length := 0;
  BlankSymbol.Module := 0;
  BlankSymbol.IsConst := False;
  BlankSymbol.Place := plGlobal;
  BlankSymbol.Displacement := 0;
  BlankSymbol.Level := 0;
  BlankSymbol.TypeId := ttNone;
  BlankSymbol.Desc := 0;
  BlankSymbol.ReadOnly := False;
  BlankSymbol.ConstExpr := ConstExprOf(ecS, 0);
end;

{ Секція var: глобальна в програмі, локальна в підпрограмі. }
function IsTypeNodeKind(Kind: TAstNodeKind): Boolean;
begin
  IsTypeNodeKind := (Kind = akNamedType) or (Kind = akPointerType) or
    (Kind = akProceduralType) or (Kind = akArrayType) or
    (Kind = akRecordType) or (Kind = akEnumerationType) or
    (Kind = akSetType);
end;

procedure DeclareEnumValues(TypeNode: TAstNodeId; D: LongInt);
var
  Child: TAstNodeId;
  Symbol: TSymbol;
  Value: LongInt;
begin
  Child := Tree^.Nodes[TypeNode].FirstChild;
  Value := 0;
  while (Child >= 0) and (Failure = ceNone) do
  begin
    Symbol := BlankSymbol;
    Symbol.IsConst := True;
    Symbol.TypeId := ScalarOf(D);
    Symbol.Desc := D;
    Symbol.ReadOnly := True;
    Symbol.ConstExpr := ExprOfDesc(D);
    Symbol.ConstExpr.IsConst := True;
    Symbol.ConstExpr.Value := Value;
    AddGlobal(Child, Symbol);
    Inc(Value);
    Child := Tree^.Nodes[Child].NextSibling;
  end;
end;

procedure DeclareVariables(Section: TAstNodeId; var FrameSlots: LongInt);
var
  Declaration, Child, TypeNode, InitNode: TAstNodeId;
  Symbol: TSymbol;
  D, Slots, Skip, Start: LongInt;
begin
  Declaration := Tree^.Nodes[Section].FirstChild;
  while (Declaration >= 0) and (Failure = ceNone) do
  begin
    { `X: T = значення`: останній нащадок - вираз, а тип перед ним. }
    InitNode := -1;
    TypeNode := Tree^.Nodes[Declaration].LastChild;
    if not IsTypeNodeKind(Tree^.Nodes[TypeNode].Kind) then
    begin
      InitNode := TypeNode;
      TypeNode := Tree^.Nodes[Declaration].FirstChild;
      while (TypeNode >= 0) and (Tree^.Nodes[TypeNode].NextSibling <> InitNode) do
        TypeNode := Tree^.Nodes[TypeNode].NextSibling;
      if (TypeNode < 0) or (Current >= 0) then
      begin
        Fail(ceUnsupported, Declaration);
        Exit;
      end;
    end;
    D := ResolveType(TypeNode);
    if D < 0 then
    begin
      Fail(ceUnsupported, Declaration);
      Exit;
    end;
    { Записи, сталі масиви й динамічні масиви ініціалізатором не заповнюються.
      Обмежений рядок (`string[N]`, ShortString) - заповнюється: його блок
      рівно 256 байтів, а присвоєння ShortString уже вміє копіювати літерал,
      тож стартовий thunk робить те саме, що FPC робить із .data. Стіна:
      ui/src/vy_disk_view.pas:75 `Input: string[DiskViewInputMax] = ''`. }
    if (InitNode >= 0) and ((Descs[D].Kind = dkRecord) or
       ((Descs[D].Kind = dkArray) and not Descs[D].ShortStr)) then
    begin
      Fail(ceUnsupported, Declaration);
      Exit;
    end;
    Slots := (Descs[D].Size + 7) div 8;
    Child := Tree^.Nodes[Declaration].FirstChild;
    if (InitNode >= 0) and (Tree^.Nodes[Child].NextSibling <> TypeNode) then
    begin
      Fail(ceUnsupported, Declaration);   { ініціалізатор лише для одного імені }
      Exit;
    end;
    while (Child >= 0) and (Child <> TypeNode) and (Failure = ceNone) do
    begin
      Symbol := BlankSymbol;
      Symbol.TypeId := ScalarOf(D);
      Symbol.Desc := D;
      if Tree^.Nodes[Child].Kind <> akIdentifier then
        Fail(ceUnsupported, Child)
      else if Current >= 0 then
      begin
        Inc(FrameSlots, Slots);
        if FrameSlots * 8 > MaxFrame then
          Fail(ceTooLarge, Child);
        Symbol.Place := plFrame;
        Symbol.Displacement := -8 * FrameSlots;
        AddLocal(Child, Symbol);
      end
      else
      begin
        Inc(GlobalSlots, Slots);
        if GlobalSlots * 8 > GlobalLimit then
          Fail(ceTooLarge, Child);
        Symbol.Place := plGlobal;
        Symbol.Displacement := -8 * GlobalSlots;
        AddGlobal(Child, Symbol);
        if (InitNode >= 0) and (Failure = ceNone) then
        begin
          if InitCount >= MaxInitThunks then
          begin
            Fail(ceTooLarge, Child);
            Exit;
          end;
          Skip := Jump($E9, 0);
          Start := Size;
          if Descs[D].ShortStr then
          begin
            { Обмежений рядок (`Input: string[16] = ''`): адреса глобальної в
              rax, далі те саме, що робить присвоєння ShortString у
              AssignGeneral - блок-джерело з пулу й копія з обрізанням до
              місткості типу. ExpressionForDesc тут відмовляв ceTypeMismatch:
              він знає AnsiString-літерал, а не ShortString. }
            EmitAddress(Symbol.Place, Symbol.Displacement, Symbol.Level);
            Emit($50);                     { push rax: адреса призначення }
            EmitStringOperandAddress(InitNode);
            if Failure = ceNone then
            begin
              Emit($59);                   { pop rcx: адреса призначення }
              EmitShortStringCopyToDest(Descs[D].Hi);
            end;
          end
          else
          begin
            ExpressionForDesc(InitNode, D);
            if Failure = ceNone then
              StoreTo(Symbol);
          end;
          Emit($C3);                     { ret }
          Land(Skip);
          InitThunk[InitCount] := Start;
          Inc(InitCount);
        end;
      end;
      Child := Tree^.Nodes[Child].NextSibling;
    end;
    Declaration := Tree^.Nodes[Declaration].NextSibling;
  end;
end;

{ type-секція: імена складених типів (записи, масиви, вказівники, псевдоніми). }
procedure DeclareTypes(Section: TAstNodeId);
var
  Declaration, Name, TypeNode: TAstNodeId;
  D, FwdIndex: LongInt;
begin
  if Current >= 0 then
  begin
    Fail(ceUnsupported, Section);
    Exit;
  end;
  Declaration := Tree^.Nodes[Section].FirstChild;
  while (Declaration >= 0) and (Failure = ceNone) do
  begin
    Name := Tree^.Nodes[Declaration].FirstChild;
    TypeNode := Tree^.Nodes[Declaration].LastChild;
    if (Name < 0) or (Name = TypeNode) or
       (Tree^.Nodes[Name].Kind <> akIdentifier) then
    begin
      Fail(ceUnsupported, Declaration);
      Exit;
    end;
    D := ResolveType(TypeNode);
    if D < 0 then
    begin
      Fail(ceUnsupported, Declaration);
      Exit;
    end;
    { Вперед названий тип: дописуємо вміст у вже виділене місце,
      щоб вказівники, створені раніше, побачили справжній опис. }
    FwdIndex := FindOwnUserType(Tree^.Nodes[Name].StartOffset,
      NodeLength(Name));
    if (FwdIndex >= 0) and UserTypes[FwdIndex].IsForward then
    begin
      Descs[UserTypes[FwdIndex].Desc] := Descs[D];
      UserTypes[FwdIndex].IsForward := False;
      Declaration := Tree^.Nodes[Declaration].NextSibling;
      Continue;
    end;
    if TakenInModule(Name) or (UserTypeCount >= MaxUserTypes) then
    begin
      Fail(ceDuplicateName, Name);
      Exit;
    end;
    NameAddress(Name, UserTypes[UserTypeCount].NameOffset,
      UserTypes[UserTypeCount].NameLength);
    UserTypes[UserTypeCount].Module := CompilingModule;
    UserTypes[UserTypeCount].Desc := D;
    Inc(UserTypeCount);
    if Descs[D].Kind = dkEnum then
      DeclareEnumValues(TypeNode, D);
    Declaration := Tree^.Nodes[Declaration].NextSibling;
  end;
end;

{ Сталість перевіряється до виділення сховища й генерації стартового коду.
  PChar-літерал - єдиний виняток із TryConst: він живе в пулі рядків. }
function IsConstArrayElement(Node: TAstNodeId; ElemDesc: LongInt): Boolean;
var
  E: TExpr;
begin
  IsConstArrayElement := TryConst(Node, E);
  if IsConstArrayElement then
  begin
    IsConstArrayElement := AssignableDesc(ElemDesc, E) or
      (IsPointerDesc(ElemDesc) and
       (Descs[ElemDesc].Target = Ord(ttChar)) and (E.Cls = ecC));
    Exit;
  end;
  while (Node >= 0) and (Tree^.Nodes[Node].Kind = akExpression) do
    Node := Tree^.Nodes[Node].LastChild;
  IsConstArrayElement := IsPointerDesc(ElemDesc) and
    (Descs[ElemDesc].Target = Ord(ttChar)) and
    (Node >= 0) and (Tree^.Nodes[Node].Kind = akStringLiteral);
end;

{ Елемент сталої `array[..] of ShortString` чи `array[..] of string` у
  режимі H+: дозволений лише рядковий літерал. Розкладку рахує пул
  (PoolAddShortString / PoolAddAnsiString), тож перевірка тут така сама, як
  у параметра `const ShortString`.

  Односимвольний літерал лексер віддає як akCharacterLiteral (як і в
  `const L = 'A'`), а не akStringLiteral. У позиції рядкового елемента FPC
  бере його як рядок довжини 1 - так само, як у `const ShortString`-аргументі
  (`kernel_shortstring_char_literal_arg`). Без цієї гілки
  `const UkPunctPlain: array[0..10] of string = ('-', '=', ...)` у
  ui/src/vy_layout.pas:47 давав ceTypeMismatch, і через нього стояли п'ять
  модулів ядра (wsm.boot_desktop, wsm.desktop, wsm.entry, wsm.kernel_input,
  wsm.scene_bridge). }
function IsShortStringLiteralElement(Node: TAstNodeId): Boolean;
begin
  while (Node >= 0) and (Tree^.Nodes[Node].Kind = akExpression) do
    Node := Tree^.Nodes[Node].LastChild;
  IsShortStringLiteralElement := (Node >= 0) and
    (Tree^.Nodes[Node].Kind in [akStringLiteral, akCharacterLiteral]);
end;

{ Поле запису за вузлом-іменем: індекс у Fields або -1.
  Стіна: ui/src/vy_cells.pas:133 - `const BoxDefs: array[0..43] of TBoxDef =
  ((Code: $2500; L: 1; ...), ...)`: елемент - запис-стала, поле шукається
  за іменем, а не за порядком. }
function RecordFieldOf(RecordDesc: LongInt; NameNode: TAstNodeId): LongInt;
var
  I, Offset, Length: LongInt;
begin
  RecordFieldOf := -1;
  if (RecordDesc < 0) or (NameNode < 0) or
     (Descs[RecordDesc].Kind <> dkRecord) then
    Exit;
  NameSpan(NameNode, Offset, Length);
  for I := Descs[RecordDesc].FirstField to
    Descs[RecordDesc].FirstField + Descs[RecordDesc].FieldCount - 1 do
    if SameName(Fields[I].NameOffset, Fields[I].NameLength, Offset, Length) then
    begin
      RecordFieldOf := I;
      Exit;
    end;
end;

{ Елемент сталої `array[..] of TRec`: запис-стала з названими полями.
  Кожне ім'я мусить бути полем запису, кожне значення - сталою, яку можна
  покласти в поле. Пропущені поля в кінці лишаються нулями: сховище сталої
  лежить у нульованій глобальній області, і FPC хвіст тоже залишає нулями.
  Поля мусять іти суміжним префіксом у порядку оголошення. }
function IsRecordConstElement(Node: TAstNodeId; ElemDesc: LongInt): Boolean;
var
  Field: TAstNodeId;
  FieldIndex, LastField: LongInt;
  E: TExpr;
begin
  IsRecordConstElement := False;
  if (Node < 0) or (Tree^.Nodes[Node].Kind <> akExpression) then
    Exit;
  Field := Tree^.Nodes[Node].FirstChild;
  if Field < 0 then
    Exit;
  { Перше поле запису може мати будь-який індекс у спільній таблиці
    Fields: перед ним уже лежать поля інших записів. Раніше LastField
    стартував з -1, і для запису з FirstField > 0 перевірка «рівно
    наступний» відкидала навіть правильний суміжний префікс. Через це
    `const BoxDefs: array[0..43] of TBoxDef = ((Code: $2500; ...), ...)` у
    vy_cells.pas давав ceTypeMismatch, і Кісточка не збирала жодного
    модуля, що тягне vy_cells. Тепер відлік від FirstField цього запису:
    індекс першого поля - рівно FirstField, далі +1. }
  LastField := Descs[ElemDesc].FirstField - 1;
  while Field >= 0 do
  begin
    if Tree^.Nodes[Field].Kind <> akConstDeclaration then
      Exit;
    FieldIndex := RecordFieldOf(ElemDesc, Tree^.Nodes[Field].FirstChild);
    if FieldIndex < 0 then
      Exit;
    { FPC вимагає полів у порядку оголошення й без дірок усередині:
      `(L: 1; Code: 10)` дає «Some fields coming before "L" were not
      initialized», а `(Code: 1; W: 5)` для запису Code,L,R,W - «Some fields
      coming before "W" were not initialized». Тому потрібен рівно
      суміжний префікс: індекс мусить бути рівно наступним за попереднім
      (з LastField = -1 перше поле - рівно нульове). Перевірка `<=`
      пропускала дірку в середині й приймала те, що FPC відкидає
      (знайшло незалежне другочитання). }
    if FieldIndex <> LastField + 1 then
      Exit;
    LastField := FieldIndex;
    if ScalarOf(Fields[FieldIndex].Desc) = ttNone then
      Exit;
    if not TryConst(Tree^.Nodes[Field].LastChild, E) then
      Exit;
    if not AssignableDesc(Fields[FieldIndex].Desc, E) then
      Exit;
    Field := Tree^.Nodes[Field].NextSibling;
  end;
  IsRecordConstElement := True;
end;

{ Запис елемента сталої-масиву: кожне поле - своє збереження у свій зсув.
  Сталість і належність полів уже довів IsRecordConstElement. }
procedure EmitRecordConstElement(Node: TAstNodeId; ElemDesc, Base: LongInt);
var
  Field: TAstNodeId;
  FieldIndex, FieldDesc: LongInt;
begin
  Field := Tree^.Nodes[Node].FirstChild;
  while (Field >= 0) and (Failure = ceNone) do
  begin
    FieldIndex := RecordFieldOf(ElemDesc, Tree^.Nodes[Field].FirstChild);
    FieldDesc := Fields[FieldIndex].Desc;
    ExpressionForDesc(Tree^.Nodes[Field].LastChild, FieldDesc);
    if Failure = ceNone then
      EmitStore(ScalarOf(FieldDesc), plGlobal,
        Base + Fields[FieldIndex].Offset, 0);
    Field := Tree^.Nodes[Field].NextSibling;
  end;
end;

{ Сталий масив `C: array[a..b] of T = (e1, ...)`: статичне сховище в глобальній
  області (тільки для читання), заповнюється стартовим фрагментом. Локальний
  сталий масив теж статичний: значення не змінюються між викликами. }
procedure DeclareConstArray(Name, TypeNode: TAstNodeId; D: LongInt);
var
  Symbol: TSymbol;
  Item: TAstNodeId;
  ElemDesc, Count, I, Skip, Start, Slots, Offset, StrNode: LongInt;
  StoreType: TTypeId;
  StrElements, AnsiElements, RecordElements, CharString, Ok: Boolean;
begin
  ElemDesc := Descs[D].Elem;
  Count := Descs[D].Hi - Descs[D].Lo + 1;
  StoreType := ScalarOf(ElemDesc);
  if IsPointerDesc(ElemDesc) then
    StoreType := ttInt64;
  { Елемент ShortString: скалярного типу в нього немає, але стала має ту саму
    256-байтову розкладку, що змінна, тож елемент копіюється з пулу цілим
    блоком. }
  StrElements := Descs[ElemDesc].ShortStr;
  { Елемент AnsiString (режим H+): теж без скалярного типу, але розкладка -
    вісім байтів-вказівник, тож у сховище кладеться адреса блоку з пулу.
    Без цієї гілки `const Masks: array[0..1] of string = ('*.pas', '*.lpr')`
    (маски пошуку в kistochka_kernel_report) давала ceUnsupported на всьому
    файлі. }
  AnsiElements := (ElemDesc >= 0) and (Descs[ElemDesc].Kind = dkAnsiStr);
  if AnsiElements then
    StoreType := ttInt64;
  { Елемент - запис: свого скалярного типу в нього немає, але сховище
    має розмір запису, а кожне поле пишеться своїм збереженням у свій зсув. }
  RecordElements := (ElemDesc >= 0) and (Descs[ElemDesc].Kind = dkRecord);
  if ((StoreType = ttNone) and not StrElements and not AnsiElements and
      not RecordElements) or
     (Count < 1) or (InitCount >= MaxInitThunks) then
  begin
    Fail(ceUnsupported, Name);
    Exit;
  end;
  { Кількість елементів має збігатися з довжиною масиву. }
  Item := Tree^.Nodes[TypeNode].NextSibling;
  { `array[..] of Char = 'abc'`: увесь масив одним рядком потрібної довжини. }
  CharString := (StoreType = ttChar) and (Count > 1) and (Count <= 255) and
    (Item >= 0) and (Tree^.Nodes[Item].NextSibling < 0) and
    IsStringLiteralNode(Item);
  I := 0;
  if CharString then
  begin
    while Tree^.Nodes[Item].Kind = akExpression do
      Item := Tree^.Nodes[Item].LastChild;
    I := LiteralLength(Item);
    StrNode := Item;
    Item := -1;
  end;
  while Item >= 0 do
  begin
    Inc(I);
    if RecordElements then
      Ok := IsRecordConstElement(Item, ElemDesc)
    else if StrElements or AnsiElements then
      Ok := IsShortStringLiteralElement(Item)
    else
      Ok := IsConstArrayElement(Item, ElemDesc);
    if not Ok then
    begin
      { Інакше локальна стала могла б читати параметр з неіснуючого кадру
        під час запуску програми, ще до першого виклику підпрограми. }
      Fail(ceTypeMismatch, Item);
      Exit;
    end;
    Item := Tree^.Nodes[Item].NextSibling;
  end;
  if I <> Count then
  begin
    Fail(ceTypeMismatch, Name);
    Exit;
  end;
  if TakenInModule(Name) and (Current < 0) then
  begin
    Fail(ceDuplicateName, Name);
    Exit;
  end;
  Slots := (Descs[D].Size + 7) div 8;
  Inc(GlobalSlots, Slots);
  if GlobalSlots * 8 > GlobalLimit then
  begin
    Fail(ceTooLarge, Name);
    Exit;
  end;
  Symbol := BlankSymbol;
  Symbol.TypeId := ttNone;
  Symbol.Desc := D;
  Symbol.Place := plGlobal;
  Symbol.Displacement := -8 * GlobalSlots;
  Symbol.ReadOnly := True;
  if Current >= 0 then
    AddLocal(Name, Symbol)
  else
    AddGlobal(Name, Symbol);
  Skip := Jump($E9, 0);
  Start := Size;
  Item := Tree^.Nodes[TypeNode].NextSibling;
  I := 0;
  if CharString then
  begin
    { блок ShortString у пулі, байти після довжини копіюються підряд }
    EmitAddress(plGlobal, Symbol.Displacement, 0);
    Emit3($48, $89, $C7);                { mov rdi, rax }
    Offset := PoolAddShortString(StrNode, 255);
    if Failure = ceNone then
      LoadPoolAddress(Offset, StrNode);
    Emit3($48, $89, $C6);                { mov rsi, rax }
    Emit3($48, $FF, $C6);                { inc rsi }
    Emit($B9);
    EmitNumber(Count, 4);
    Emit2($F3, $A4);                     { rep movsb }
    Item := -1;
  end;
  while (Item >= 0) and (Failure = ceNone) do
  begin
    { Попередній прохід уже довів сталість кожного елемента. }
    if AnsiElements then
    begin
      { Елемент - вказівник на блок у пулі: заголовок і байти лежать там,
        у сховищі самої сталої лише адреса, як у змінної AnsiString. }
      StrNode := Item;
      while (StrNode >= 0) and (Tree^.Nodes[StrNode].Kind = akExpression) do
        StrNode := Tree^.Nodes[StrNode].LastChild;
      Offset := PoolAddAnsiString(StrNode);
      if Failure = ceNone then
      begin
        LoadPoolAddress(Offset, StrNode);
        EmitStore(ttInt64, plGlobal,
          Symbol.Displacement + I * Descs[ElemDesc].Size, 0);
      end;
    end
    else if StrElements then
    begin
      { Копія цілого 256-байтового блока з пулу: довжина в [0], байти далі,
        решта - нулі. Той самий образ, що дає FPC для сталої-масиву рядків. }
      StrNode := Item;
      while (StrNode >= 0) and (Tree^.Nodes[StrNode].Kind = akExpression) do
        StrNode := Tree^.Nodes[StrNode].LastChild;
      EmitAddress(plGlobal, Symbol.Displacement + I * Descs[ElemDesc].Size, 0);
      Emit3($48, $89, $C7);              { mov rdi, rax: адреса елемента }
      Offset := PoolAddShortString(StrNode, LongInt(Descs[ElemDesc].Hi));
      if Failure = ceNone then
        LoadPoolAddress(Offset, StrNode);{ rax: блок сталої з пулу }
      Emit3($48, $89, $C6);              { mov rsi, rax }
      Emit($B9);                         { mov ecx, розмір елемента }
      EmitNumber(Descs[ElemDesc].Size, 4);
      Emit2($F3, $A4);                   { rep movsb }
    end
    else if RecordElements then
      EmitRecordConstElement(Item, ElemDesc,
        Symbol.Displacement + I * Descs[ElemDesc].Size)
    else
    begin
      ExpressionForDesc(Item, ElemDesc);
      if Failure = ceNone then
        EmitStore(StoreType, plGlobal,
          Symbol.Displacement + I * Descs[ElemDesc].Size, 0);
    end;
    Inc(I);
    Item := Tree^.Nodes[Item].NextSibling;
  end;
  Emit($C3);                             { ret }
  Land(Skip);
  InitThunk[InitCount] := Start;
  Inc(InitCount);
end;

{ Типізована стала-вказівник: `const D: PChar = 'abc'`.

  Механізм той самий, що у сталого масиву: слот у статичній області
  плюс init-запис, який кладе туди адресу рядка з пулу. Рядок живе
  в пулі, стала лише тримає на нього вказівник.

  Сюди ж іде типізована стала AnsiString `const C: string = '...'` у режимі
  H+: розкладка змінної - ті самі вісім байтів-вказівник, а заголовок із
  довжиною лежить у пулі перед даними. Окремої підпрограми не заводимо:
  `kistochka_codegen.pas` мав рівно 256 підпрограм при старій межі
  `KISTOCHKA_MAX_ROUTINES` (тепер 512), і нова підпрограма в ньому - це
  ceTooLarge на самозборі драйвера. }
procedure DeclareConstPointer(Name: TAstNodeId; D: LongInt;
  Value: TAstNodeId);
var
  Symbol: TSymbol;
  Skip, Start, Slots, Offset, StrNode: LongInt;
begin
  if InitCount >= MaxInitThunks then
  begin
    Fail(ceTooLarge, Name);
    Exit;
  end;
  if TakenInModule(Name) and (Current < 0) then
  begin
    Fail(ceDuplicateName, Name);
    Exit;
  end;
  Slots := (Descs[D].Size + 7) div 8;
  Inc(GlobalSlots, Slots);
  if GlobalSlots * 8 > GlobalLimit then
  begin
    Fail(ceTooLarge, Name);
    Exit;
  end;
  Symbol := BlankSymbol;
  Symbol.TypeId := ttNone;
  Symbol.Desc := D;
  Symbol.Place := plGlobal;
  Symbol.Displacement := -8 * GlobalSlots;
  Symbol.ReadOnly := True;
  if Current >= 0 then
    AddLocal(Name, Symbol)
  else
    AddGlobal(Name, Symbol);
  Skip := Jump($E9, 0);
  Start := Size;
  if IsAnsiDesc(D) then
  begin
    { Стала AnsiString: у пул лягає блок із заголовком, у слот - адреса
      даних. Літерал мусить бути літералом: байти стали вже при збиранні. }
    StrNode := Value;
    while (StrNode >= 0) and (Tree^.Nodes[StrNode].Kind = akExpression) do
      StrNode := Tree^.Nodes[StrNode].LastChild;
    if (StrNode < 0) or
       not (Tree^.Nodes[StrNode].Kind in [akStringLiteral, akCharacterLiteral]) then
      Fail(ceTypeMismatch, Value)
    else
    begin
      Offset := PoolAddAnsiString(StrNode);
      if (Offset >= 0) and (Failure = ceNone) then
      begin
        LoadPoolAddress(Offset, StrNode);  { rax: адреса даних у пулі }
        if Failure = ceNone then
          EmitStore(ttInt64, plGlobal, Symbol.Displacement, 0);
      end;
    end;
  end
  else
  begin
    ExpressionForDesc(Value, D);
    if Failure = ceNone then
      EmitStore(ttInt64, plGlobal, Symbol.Displacement, 0);
  end;
  Emit($C3);                             { ret }
  Land(Skip);
  InitThunk[InitCount] := Start;
  Inc(InitCount);
end;

{ Чи вузол - рядковий літерал (крізь обгортки akExpression). }
function IsStringLiteralNode(Node: TAstNodeId): Boolean;
begin
  while (Node >= 0) and (Tree^.Nodes[Node].Kind = akExpression) do
    Node := Tree^.Nodes[Node].LastChild;
  IsStringLiteralNode := (Node >= 0) and
    (Tree^.Nodes[Node].Kind = akStringLiteral);
end;

{ Скільки байтів дає рядковий літерал після розбору ('ab'#10, подвоєні
  лапки). Пул повертаємо на місце: міряємо тим самим PoolAddLiteral, але
  не лишаємо в образі копію, яку однаково перепише DeclareConstShortString. }
function LiteralLength(Node: TAstNodeId): LongInt;
var
  Start: LongInt;
begin
  Start := PoolLength;
  PoolAddLiteral(Node);
  LiteralLength := PoolLength - Start - 1;
  if Failure = ceNone then
    PoolLength := Start;
end;

{ Типізована й нетипізована стала-рядок: `const M: ShortString = 'abc'`,
  `const B: string[4] = 'ab'` і `const M = 'abc'` (режим без керованих рядків).

  ShortString - це dkArray 0..255 of Char, тож без окремої гілки стала
  потрапляла до сталої-масиву й чекала 256 елементів замість одного
  256-байтового блока: ceTypeMismatch на всьому файлі.

  Механізм той самий, що у сталої-вказівника: слот у статичній області
  плюс init-запис, який копіює блок із пулу (rep movsb). Стала - звичайна
  глобальна змінна ShortString із ReadOnly := True, тож Length, M[i],
  WriteLn і передача в `const ShortString` працюють без окремих гілок. }
procedure DeclareConstShortString(Name: TAstNodeId; D: LongInt;
  Value: TAstNodeId);
var
  Symbol: TSymbol;
  Skip, Start, Slots, LitStart, LitLen, Offset: LongInt;
begin
  if (D < 0) or not Descs[D].ShortStr then
  begin
    Fail(ceUnsupported, Name);
    Exit;
  end;
  if InitCount >= MaxInitThunks then
  begin
    Fail(ceTooLarge, Name);
    Exit;
  end;
  LitStart := PoolAddLiteral(Value);
  if Failure <> ceNone then
    Exit;
  LitLen := PoolLength - LitStart - 1;
  { Літерал довший за місткість FPC обрізає мовчки (`const B: string[4] =
    'abcdef'` дає 'abcd'), тож обрізаємо й ми - тією самою гілкою, що й
    PoolAddShortString для параметра `const ShortString`. }
  if LitLen > Descs[D].Hi then
    LitLen := Descs[D].Hi;
  if TakenInModule(Name) and (Current < 0) then
  begin
    Fail(ceDuplicateName, Name);
    Exit;
  end;
  Slots := (Descs[D].Size + 7) div 8;
  Inc(GlobalSlots, Slots);
  if GlobalSlots * 8 > GlobalLimit then
  begin
    Fail(ceTooLarge, Name);
    Exit;
  end;
  Symbol := BlankSymbol;
  Symbol.TypeId := ttNone;
  Symbol.Desc := D;
  Symbol.Place := plGlobal;
  Symbol.Displacement := -8 * GlobalSlots;
  Symbol.ReadOnly := True;
  if Current >= 0 then
    AddLocal(Name, Symbol)
  else
    AddGlobal(Name, Symbol);
  Offset := PoolShortStringAt(LitStart, LitLen, LongInt(Descs[D].Hi), Value);
  if (Offset < 0) or (Failure <> ceNone) then
    Exit;
  Skip := Jump($E9, 0);
  Start := Size;
  EmitAddress(plGlobal, Symbol.Displacement, 0);
  Emit3($48, $89, $C7);                  { mov rdi, rax: адреса сталої }
  LoadPoolAddress(Offset, Value);        { rax: блок сталої з пулу }
  if Failure <> ceNone then
    Exit;
  Emit3($48, $89, $C6);                  { mov rsi, rax }
  Emit($B9);                             { mov ecx, розмір сталої }
  EmitNumber(Descs[D].Size, 4);
  Emit2($F3, $A4);                       { rep movsb }
  Emit($C3);                             { ret }
  Land(Skip);
  InitThunk[InitCount] := Start;
  Inc(InitCount);
end;

{ const-секція: лише сталі без типу, значення яких обчислюється при збиранні. }
procedure DeclareConstants(Section: TAstNodeId);
var
  Declaration, Name, Value: TAstNodeId;
  Symbol: TSymbol;
  E, Typed: TExpr;
  ConstType: TTypeId;
  D: LongInt;
begin
  Declaration := Tree^.Nodes[Section].FirstChild;
  while (Declaration >= 0) and (Failure = ceNone) do
  begin
    Name := Tree^.Nodes[Declaration].FirstChild;
    Value := Tree^.Nodes[Declaration].LastChild;
    ConstType := ttNone;
    { Сталий масив: тип-масив після імені й більше одного виразу. }
    if (Name >= 0) and (Tree^.Nodes[Name].NextSibling >= 0) and
       IsTypeNodeKind(Tree^.Nodes[Tree^.Nodes[Name].NextSibling].Kind) then
    begin
      D := ResolveType(Tree^.Nodes[Name].NextSibling);
      { Типізована стала-рядок `const M: ShortString = '...'`: ShortString -
        це теж dkArray (0..255 of Char), але стала в нього одна, а не 256. }
      if (D >= 0) and Descs[D].ShortStr and
         (Tree^.Nodes[Tree^.Nodes[Name].NextSibling].NextSibling = Value) then
      begin
        DeclareConstShortString(Name, D, Value);
        Declaration := Tree^.Nodes[Declaration].NextSibling;
        Continue;
      end;
      if (D >= 0) and (Descs[D].Kind = dkArray) then
      begin
        DeclareConstArray(Name, Tree^.Nodes[Name].NextSibling, D);
        Declaration := Tree^.Nodes[Declaration].NextSibling;
        Continue;
      end;
    end;
    { Типізована константа `C: T = v` зі скалярним T (⟨$J-⟩: лише читання). }
    if (Name >= 0) and (Value <> Name) and
       (Tree^.Nodes[Name].NextSibling >= 0) and
       (Tree^.Nodes[Name].NextSibling <> Value) and
       (Tree^.Nodes[Tree^.Nodes[Name].NextSibling].NextSibling = Value) then
    begin
      { Типізована стала-вказівник на рядок: `const D: PChar = 'abc'`,
        а також типізована стала AnsiString `const C: string = '...'` у
        режимі H+: у неї та сама розкладка - вісім байтів-вказівник. }
      D := ResolveType(Tree^.Nodes[Name].NextSibling);
      if (D >= 0) and
         ((IsPointerDesc(D) and (Descs[D].Target = Ord(ttChar))) or
          IsAnsiDesc(D)) and
         (Tree^.Nodes[Tree^.Nodes[Name].NextSibling].NextSibling = Value) then
      begin
        DeclareConstPointer(Name, D, Value);
        Declaration := Tree^.Nodes[Declaration].NextSibling;
        Continue;
      end;
      ConstType := TypeOfNode(Tree^.Nodes[Name].NextSibling);
      if ConstType = ttNone then
      begin
        { Перелік не має власного TTypeId - він живе в дескрипторі.
          Беремо скалярний тип, під яким перелік зберігається, інакше
          `const X: TEnum = stOk` падало як ceUnsupported. На цьому
          стояли шість модулів ядра (wsm.bootinfo, wsm.desktop,
          wsm.hwreport, wsm.kernel_hw, wsm.kernel_input,
          wsm.boot_desktop).

          Те саме з іменованим скаляром `TStatus = type Byte`: у нього
          теж немає власного TTypeId, лише дескриптор dkScalar. Без цієї
          гілки `const Ok: TStatus = 0` падало тим самим ceUnsupported
          на першому ж рядку тих самих шести модулів. }
        D := ResolveType(Tree^.Nodes[Name].NextSibling);
        if (D >= 0) and (Descs[D].Kind in [dkEnum, dkScalar]) then
          ConstType := ScalarOf(D);
      end;
      if ConstType = ttNone then
      begin
        Fail(ceUnsupported, Declaration);
        Exit;
      end;
      Tree^.Nodes[Name].NextSibling := Value;     { далі як звичайна стала }
    end;
    if (Name < 0) or (Value = Name) or
       (Tree^.Nodes[Name].NextSibling <> Value) or
       (Tree^.Nodes[Name].Kind <> akIdentifier) or
       (Tree^.Nodes[Value].Kind <> akExpression) then
    begin
      Fail(ceUnsupported, Declaration);
      Exit;
    end;
    { Нетипізована стала-рядок `const M = '...'`: у режимі без керованих
      рядків FPC дає їй тип ShortString, а в режимі H+ - AnsiString. Тому
      в H+ вона йде шляхом сталої-вказівника на блок із пулу: інакше
      `S := M` у AnsiString відмовляв ceTypeMismatch, хоч FPC приймає.
      Літерал з одного знака сюди не потрапляє - його FPC приймає там, де
      чекають Char (`const L = 'A'`, `Ord(L)`), і Кісточка вже робить так
      само через TryConst. }
    if IsStringLiteralNode(Value) and (LiteralLength(Value) <> 1) then
    begin
      if Failure = ceNone then
      begin
        if ModuleLongStrings then
          DeclareConstPointer(Name, AnsiStringDesc(Value), Value)
        else
          DeclareConstShortString(Name, ShortStringDesc(Value, 255), Value);
      end;
      Declaration := Tree^.Nodes[Declaration].NextSibling;
      Continue;
    end;
    if not TryConst(Value, E) then
    begin
      if Failure = ceNone then
        Fail(ceTypeMismatch, Value);
      Exit;
    end;
    if ConstType <> ttNone then
    begin
      Typed := ExprOfType(ConstType);
      Typed.IsConst := True;
      Typed.Value := E.Value;
      E := Typed;
    end;
    Symbol := BlankSymbol;
    Symbol.IsConst := True;
    Symbol.ConstExpr := E;
    if Current >= 0 then
      AddLocal(Name, Symbol)
    else
      AddGlobal(Name, Symbol);
    Declaration := Tree^.Nodes[Declaration].NextSibling;
  end;
end;

{ HasBody оголошено нижче; заголовок мусить знати про тіло вже тут. }
function HasBody(Routine: TAstNodeId): Boolean; forward;

{ Чи є в підпрограмі асемблерне тіло. Заготівка мусить знати конвенцію
  виклику до появи тіла: Invoke читає IsAsm. }
function HasAsmBody(Routine: TAstNodeId): Boolean;
var
  Child: TAstNodeId;
begin
  HasAsmBody := False;
  Child := Tree^.Nodes[Routine].FirstChild;
  while Child >= 0 do
  begin
    if Tree^.Nodes[Child].Kind = akAssemblerStatement then
      Exit(True);
    Child := Tree^.Nodes[Child].NextSibling;
  end;
end;

{ Оголошує підпрограму в таблиці Routines, не генеруючи тіла: Position = -1,
  адресу поставить прохід тіл. Викликається двічі - проходом заголовків
  (щоб виклик підпрограми, оголошеної нижче, мав куди виправитись) і
  проходом тіл. }
function SamePublicName(const Existing: TRoutine; Source: PChar;
  Offset, Length: LongInt): Boolean;
var
  I: LongInt;
begin
  SamePublicName := False;
  if (Existing.PublicNameSource = nil) or
     (Existing.PublicNameLength <> Length) then
    Exit;
  for I := 0 to Length - 1 do
    if Existing.PublicNameSource[Existing.PublicNameOffset + I] <>
       Source[Offset + I] then
      Exit;
  SamePublicName := True;
end;

{ Чи дорівнює рядковий літерал вузла (разом із лапками) заданому символу.
  Потрібне для external name: власний образ не лінкує зовнішніх символів. }
function ExportNameIs(Node: TAstNodeId; Spelling: PChar): Boolean;
var
  Offset, Length, I: LongInt;
begin
  ExportNameIs := False;
  Offset := Tree^.Nodes[Node].ExportNameOffset;
  Length := Tree^.Nodes[Node].ExportNameLength;
  if (Offset < 0) or (Length < 2) or (Offset > TextLength - Length) then
    Exit;
  if (Text[Offset] <> #39) or (Text[Offset + Length - 1] <> #39) then
    Exit;
  I := 0;
  while Spelling[I] <> #0 do
  begin
    if (I + 2 >= Length) or (Text[Offset + 1 + I] <> Spelling[I]) then
      Exit;
    Inc(I);
  end;
  ExportNameIs := Length = I + 2;
end;

function DeclareRoutineHeader(Node: TAstNodeId; var FrameSlots: LongInt): LongInt;
var
  Name, Child, Part, TypeNode: TAstNodeId;
  Count, Operation, Open, I: LongInt;
  D: LongInt;
  IsForwardDecl: Boolean;
  IsCdecl: Boolean;
  ParamIsUntyped: Boolean;
  ForwardOffset, ForwardLength: LongInt;
begin
  DeclareRoutineHeader := -1;
  Name := Tree^.Nodes[Node].FirstChild;
  if (Name < 0) or (Tree^.Nodes[Name].Kind <> akIdentifier) or
     (TokenAfter(Name) = tkDot) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  IsForwardDecl := (Tree^.Nodes[Node].Value and KISTOCHKA_ROUTINE_FORWARD) <> 0;
  { Тіло підпрограми, раніше оголошеної forward, і тіло, чий заголовок уже
    зареєстрував прохід заголовків, займають наявний слот. Справжній дубль
    імені має інший вузол-власник, тож сюди не потрапляє. }
  NameSpan(Name, ForwardOffset, ForwardLength);
  Current := FindOwnRoutine(ForwardOffset, ForwardLength);
  if (Current >= 0) and not IsForwardDecl and
     (Routines[Current].IsForward or (Routines[Current].StubNode = Node)) then
  begin
    { Слот заготівки вже є - лише заповнюємо його. }
  end
  else
  begin
    if TakenInModule(Name) then
    begin
      Fail(ceDuplicateName, Name);
      Exit;
    end;
    { Межа перевіряється лише тут, де справді виділяють новий слот:
      повторний захід у наявну заготівку (прохід тіл після проходу
      заголовків) нового запису не робить, і відхиляти його означало б
      втратити юніт із рівно KISTOCHKA_MAX_ROUTINES підпрограмами. }
    if RoutineCount - ModuleRoutineStart >= KISTOCHKA_MAX_ROUTINES then
    begin
      Fail(ceTooLarge, Node);
      Exit;
    end;
    if RoutineCount >= KISTOCHKA_MAX_TOTAL_ROUTINES then
    begin
      Fail(ceTooLarge, Node);
      Exit;
    end;
    Current := RoutineCount;
    Inc(RoutineCount);
    { Слот щойно виділений, а таблиця Routines між модулями не чиститься:
      у ній лежить запис модуля, скомпільованого раніше. Level і
      ParentRoutine досі ставив лише прохід тіл, тож оголошення, до якого
      виклик дійшов РАНІШЕ за його тіло (forward або interface без тіла),
      читало чужі level/parent. Якщо там був вкладений підпрограмний запис,
      виклик ішов у гілку статичної ланки й відмовляв ceUnsupported там, де
      FPC приймає: виклик підпрограми верхнього рівня. Ставимо рівень тут,
      де слот народжується; прохід тіл потім лише підтверджує ті самі числа. }
    Routines[Current].Level := NestingLevel;
    if NestingLevel > 0 then
      Routines[Current].ParentRoutine := StaticFrames[NestingLevel - 1].Routine
    else
      Routines[Current].ParentRoutine := -1;
    Routines[Current].StaticLinkSlot := 0;
    Routines[Current].HasPublicName := False;
    Routines[Current].PublicNameOffset := -1;
    Routines[Current].PublicNameLength := 0;
    Routines[Current].PublicNameSource := nil;
    Routines[Current].PublicNameSourceLength := 0;
    Routines[Current].PublicNameStringOffset := 0;
  end;
  NameAddress(Name, Routines[Current].Offset, Routines[Current].Length);
  Routines[Current].Module := CompilingModule;
  { Тіла ще нема: адресу поставить прохід тіл. }
  Routines[Current].Position := -1;
  { Заголовок в interface без тіла - така сама обіцянка, як forward. }
  Routines[Current].IsForward := IsForwardDecl or not HasBody(Node);
  Routines[Current].StubNode := Node;
  Routines[Current].IsFunction :=
    Tree^.Nodes[Node].OperatorCode = Ord(tkFunction);
  Routines[Current].ResultType := ttNone;
  Routines[Current].ResultDesc := 0;
  Routines[Current].ParameterCount := 0;
  { Таблиця Routines між модулями й між викликами GenerateElfModules не
    чиститься, а ResultByRef ставила лише гілка функції. Процедура в слоті,
    де раніше лежала функція з результатом-записом (або ShortString) з
    іншого модуля, успадковувала True і відмовляла ceUnsupported на
    перевірці cdecl - хоч у неї немає результату взагалі. Саме так звіт
    корпусу показував `wsm.kernel_irq.pas:27` ceUnsupported для
    `wsm.kernel_input.pas` після `wsm.kernel_hw.pas`. }
  Routines[Current].ResultByRef := False;
  { stdcall і export лишаються відмовою: це інший ABI або манґлінг імен.
    cdecl розбираємо нижче, коли вже відомий підпис. }
  IsCdecl := (Tree^.Nodes[Node].Value and KISTOCHKA_ROUTINE_CDECL) <> 0;
  Routines[Current].IsCdecl := IsCdecl;
  { cdecl і підтриманий asm-body використовують регістри System V. }
  Routines[Current].IsAsm := HasAsmBody(Node) or IsCdecl;
  if (Tree^.Nodes[Node].Value and KISTOCHKA_ROUTINE_STDCALL) <> 0 then
    Fail(ceUnsupported, Node);
  Routines[Current].IsMsAbi :=
    (Tree^.Nodes[Node].Value and KISTOCHKA_ROUTINE_MS_ABI) <> 0;
  if Routines[Current].IsMsAbi then
  begin
    { Microsoft x64: чотири аргументи в rcx, rdx, r8, r9, п'ятий на стеку
      за тіньовим блоком 32 байти. Більше - відмова. }
    if (Routines[Current].ParameterCount > 5) or
       (Routines[Current].ResultByRef) then
      Fail(ceUnsupported, Node);
    Routines[Current].IsAsm := True;
  end;
  if ((Tree^.Nodes[Node].Value and KISTOCHKA_ROUTINE_EXPORT) <> 0) and
     ((Tree^.Nodes[Node].Value and KISTOCHKA_ROUTINE_PUBLIC_NAME) = 0) then
    Fail(ceUnsupported, Node);
  if (Tree^.Nodes[Node].Value and KISTOCHKA_ROUTINE_PUBLIC_NAME) <> 0 then
  begin
    if (Target <> ctLinux) or
       (not (IsCdecl or HasAsmBody(Node)) and
        ((Tree^.Nodes[Node].Value and KISTOCHKA_ROUTINE_ALIAS) = 0)) or
       (Tree^.Nodes[Node].ExportNameOffset < 0) or
       (Tree^.Nodes[Node].ExportNameLength < 2) then
      Fail(ceUnsupported, Node)
    else if Routines[Current].HasPublicName then
    begin
      if not SamePublicName(Routines[Current], Text,
        Tree^.Nodes[Node].ExportNameOffset,
        Tree^.Nodes[Node].ExportNameLength) then
        Fail(ceDuplicateName, Node);
    end
    else
    begin
      for I := 0 to RoutineCount - 1 do
        if (I <> Current) and Routines[I].HasPublicName and
           SamePublicName(Routines[I], Text,
             Tree^.Nodes[Node].ExportNameOffset,
             Tree^.Nodes[Node].ExportNameLength) then
        begin
          Fail(ceDuplicateName, Node);
          Break;
        end;
      if Failure = ceNone then
      begin
        Routines[Current].HasPublicName := True;
        Routines[Current].PublicNameOffset :=
          Tree^.Nodes[Node].ExportNameOffset;
        Routines[Current].PublicNameLength :=
          Tree^.Nodes[Node].ExportNameLength;
        Routines[Current].PublicNameSource := Text;
        Routines[Current].PublicNameSourceLength := TextLength;
      end;
    end;
  end;

  { Спершу порахувати параметри: від їх кількості залежать зміщення. }
  Child := Tree^.Nodes[Name].NextSibling;
  while (Child >= 0) and (Tree^.Nodes[Child].Kind = akParameter) do
  begin
    ParamIsUntyped := Tree^.Nodes[Child].Value = KISTOCHKA_PARAM_UNTYPED;
    Operation := Tree^.Nodes[Child].OperatorCode;
    { out діє як var: передача за посиланням, без перевірки початкового значення. }
    if Operation = Ord(tkOut) then
    begin
      if SourceUsesFpcMode then
      begin
        Fail(ceUnsupported, Child);
        Exit;
      end;
      Operation := Ord(tkVar);
    end;
    TypeNode := Tree^.Nodes[Child].LastChild;
    if ParamIsUntyped then
    begin
      { Нетипізований var-параметр приймаємо лише в асемблерній підпрограмі:
        там ім'я параметра - регістр, а тип не потрібен, бо викликач передає
        саму адресу в регістрі System V (FPC 3.2.2: `mov rax, rdi` повертає
        @X). У звичайній підпрограмі нетипізований параметр - і далі
        відмова: його тіло мусило б знати розкладку. }
      if (not HasAsmBody(Node)) or (Operation <> Ord(tkVar)) then
      begin
        Fail(ceUnsupported, Child);
        Exit;
      end;
      D := PointerTo(-1, Child);
      if D < 0 then
        Exit;
      { У нетипізованого параметра остання дитина - саме ім'я, а не тип, тож
        цикл імен нижче мусить дійти до кінця списку, а не до LastChild. }
      TypeNode := -1;
    end
    else if (Tree^.Nodes[TypeNode].Kind = akArrayType) and
       (Tree^.Nodes[TypeNode].Value = KISTOCHKA_ARRAY_OPEN) then
    begin
      D := OpenArrayDesc(TypeNode);
      if D < 0 then
        Exit;
      { var/const/out для відкритого масиву означають те саме, що й у FPC:
        передається вказівник на дані викликача, тож окремої семантики
        немає - приймаємо будь-який режим. }
    end
    else
    begin
      D := ResolveType(TypeNode);
      if (D < 0) or
         ((Operation <> Ord(tkIdentifier)) and (Operation <> Ord(tkConst)) and
          (Operation <> Ord(tkVar))) or
         ((Descs[D].Kind = dkArray) and
          (Operation <> Ord(tkVar)) and (Operation <> Ord(tkConst))) then
      begin
        Fail(ceUnsupported, Child);
        Exit;
      end;
    end;
    Part := Tree^.Nodes[Child].FirstChild;
    while (Part >= 0) and (Part <> TypeNode) do
    begin
      Count := Routines[Current].ParameterCount;
      if Count >= KISTOCHKA_MAX_PARAMETERS then
      begin
        Fail(ceTooLarge, Part);
        Exit;
      end;
      Routines[Current].ParamByValueRecord[Count] :=
        (not ParamIsUntyped) and (Operation = Ord(tkIdentifier)) and
        (Descs[D].Kind = dkRecord);
      Routines[Current].ByReference[Count] := ParamIsUntyped or
        (Operation = Ord(tkVar)) or
        ((Operation = Ord(tkConst)) and
         (Descs[D].Kind in [dkArray, dkRecord])) or
        Routines[Current].ParamByValueRecord[Count];
      Routines[Current].ParamUntyped[Count] := ParamIsUntyped;
      Routines[Current].ParamReadOnly[Count] :=
        (not ParamIsUntyped) and (Operation = Ord(tkConst));
      Routines[Current].ParameterDesc[Count] := D;
      Inc(Routines[Current].ParameterCount);
      Part := Tree^.Nodes[Part].NextSibling;
    end;
    Child := Tree^.Nodes[Child].NextSibling;
  end;

  { Приховані довжини відкритих масивів дописуємо в кінець списку: так
    зміщення іменованих параметрів не зсуваються, а порядок слотів
    збігається з порядком поштовхів у виклику. }
  Count := Routines[Current].ParameterCount;
  Routines[Current].NamedCount := Count;
  Open := 0;
  for I := 0 to Count - 1 do
  begin
    Routines[Current].HiddenOf[I] := -1;
    if IsOpenArrayDesc[Routines[Current].ParameterDesc[I]] then
    begin
      if Count + Open >= KISTOCHKA_MAX_PARAMETERS then
      begin
        Fail(ceTooLarge, Node);
        Exit;
      end;
      Routines[Current].HiddenOf[I] := Count + Open;
      Inc(Open);
    end;
  end;
  for I := Count to Count + Open - 1 do
  begin
    Routines[Current].ByReference[I] := False;
    Routines[Current].ParamUntyped[I] := False;
    Routines[Current].ParamReadOnly[I] := True;
    Routines[Current].ParameterDesc[I] := Ord(ttLongInt);
  end;
  Routines[Current].ParameterCount := Count + Open;

  if (Tree^.Nodes[Node].Value and KISTOCHKA_ROUTINE_EXTERNAL) <> 0 then
  begin
    { У власному образі немає лінкера й секцій initialization, тож
      зовнішньою може бути лише порожня процедура FPC_INITIALIZEUNITS:
      вона стає порожнім тілом (ret). Інші external name - відмова. }
    if Routines[Current].IsFunction or
       (Routines[Current].ParameterCount <> 0) or
       not ExportNameIs(Node, 'FPC_INITIALIZEUNITS') then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
  end;

  if Routines[Current].IsFunction then
  begin
    D := ResolveType(Child);
    if (D < 0) or
       ((Descs[D].Kind = dkArray) and not Descs[D].ShortStr) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    Routines[Current].ResultType := StoreType(D);
    Routines[Current].ResultDesc := D;
    { Запис і ShortString повертаються прихованим вказівником: він лежить
      у рамці як ще один аргумент, тож окремого слота результату не потрібно. }
    Routines[Current].ResultByRef := (Descs[D].Kind = dkRecord) or
      ((Descs[D].Kind = dkArray) and Descs[D].ShortStr);
    Child := Tree^.Nodes[Child].NextSibling;
    if Routines[Current].ResultByRef then
    begin
      FrameSlots := 0;
      ResultSlot := 0;
    end
    else
    begin
      FrameSlots := 1;
      ResultSlot := -8;
    end;
  end;
  { cdecl - це System V, а Кісточка вже передає аргумент i у rdi, rsi, rdx,
    rcx, r8, r9 і повертає rax, тобто для скалярних і вказівникових підписів
    конвенція збігається. Записи за значенням, результат-запис і понад шість
    параметрів ідуть іншим шляхом, тому там лишаємо відмову. }
  if IsCdecl then
  begin
    if (Routines[Current].ParameterCount > KISTOCHKA_CDECL_MAX_REGISTERS) or
       (Open > 0) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    for Count := 0 to Routines[Current].ParameterCount - 1 do
      if (Descs[Routines[Current].ParameterDesc[Count]].Kind = dkRecord) and
         (not Routines[Current].ByReference[Count] or
          Routines[Current].ParamByValueRecord[Count]) then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
    if Routines[Current].ResultByRef then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
  end;
  DeclareRoutineHeader := Current;
end;

{ Повернути локальні батька після компіляції вкладеної підпрограми:
  вкладена писала в той самий глобальний Locals з нуля. }
procedure RestoreStaticFrame(Routine: LongInt);
var
  I, K: LongInt;
begin
  I := Routines[Routine].Level;
  for K := 0 to StaticFrames[I].Count - 1 do
    Locals[K] := StaticFrames[I].Locals[K];
end;

{ Запам'ятати локальні батька на час компіляції вкладеної підпрограми. }
procedure SaveStaticFrame(Routine, Node: LongInt);
var
  I, K: LongInt;
begin
  I := Routines[Routine].Level;
  if I >= KISTOCHKA_MAX_STATIC_DEPTH then
  begin
    Fail(ceTooLarge, Node);
    Exit;
  end;
  StaticFrames[I].Count := LocalCount;
  StaticFrames[I].Routine := Routine;
  for K := 0 to LocalCount - 1 do
    StaticFrames[I].Locals[K] := Locals[K];
end;

procedure CompileRoutine(Node: TAstNodeId);
var
  Name, Child, Part, TypeNode, Body: TAstNodeId;
  I, Count, FrameSlots, Operation, SavedCurrent, SavedLocalCount: LongInt;
  ArenaBytes, FrameBytes: LongInt;
  SavedNesting, SavedResultSlot: LongInt;
  Symbol: TSymbol;
  D: LongInt;
  IsForwardDecl: Boolean;
begin
  LocalCount := 0;
  LoopCount := 0;
  LoopNest := 0;
  BreakCount := 0;
  ContinueCount := 0;
  FrameSlots := 0;
  AsmRoutine := False;
  Body := -1;
  Current := DeclareRoutineHeader(Node, FrameSlots);
  if (Failure <> ceNone) or (Current < 0) then
  begin
    Current := -1;
    Exit;
  end;
  { Рівень вкладеності відомий лише тут: заголовки модуля оголошує
    окремий прохід, а вкладені - цей. }
  Routines[Current].Level := NestingLevel;
  if NestingLevel > 0 then
    Routines[Current].ParentRoutine := StaticFrames[NestingLevel - 1].Routine
  else
    Routines[Current].ParentRoutine := -1;
  Routines[Current].StaticLinkSlot := 0;
  if Routines[Current].IsCdecl and (NestingLevel > 0) then
    Fail(ceUnsupported, Node);
  Name := Tree^.Nodes[Node].FirstChild;
  IsForwardDecl := (Tree^.Nodes[Node].Value and KISTOCHKA_ROUTINE_FORWARD) <> 0;
  if IsForwardDecl then
  begin
    { Лише заголовок: код і локальні з'являться разом із тілом. }
    LocalCount := 0;
    Current := -1;
    Exit;
  end;
  if (Tree^.Nodes[Node].Value and KISTOCHKA_ROUTINE_EXTERNAL) <> 0 then
  begin
    { external name 'FPC_INITIALIZEUNITS': порожнє тіло. Викликати нема чого -
      Кісточка не генерує секцій initialization, тож ret дає ту саму
      поведінку, що й у FPC на програмі без них. }
    Routines[Current].IsForward := False;
    Routines[Current].Position := Size;
    for I := 0 to CallFixCount - 1 do
      if CallFixRoutine[I] = Current then
        Patch(CallFixPosition[I], Size - (CallFixPosition[I] + 4));
    Emit($C3);                           { ret }
    Current := -1;
    LocalCount := 0;
    Exit;
  end;
  { Вкладена підпрограма тримає в рамці ланку на рамку батька: один
    восьмибайтовий слот перед змінними. }
  if NestingLevel > 0 then
  begin
    Inc(FrameSlots);
    if FrameSlots * 8 > MaxFrame then
    begin
      Fail(ceTooLarge, Node);
      Exit;
    end;
    Routines[Current].StaticLinkSlot := -8 * FrameSlots;
  end;
  { Останній аргумент лежить найближче: [rbp+16]. }
  Count := 0;
  Part := Tree^.Nodes[Name].NextSibling;
  while (Part >= 0) and (Tree^.Nodes[Part].Kind = akParameter) do
  begin
    Operation := Tree^.Nodes[Part].OperatorCode;
    TypeNode := Tree^.Nodes[Part].LastChild;
    if Tree^.Nodes[Part].Value = KISTOCHKA_PARAM_UNTYPED then
    begin
      { Нетипізований var-параметр асемблерної підпрограми: у тілі лише
        регістри, тож локального символу немає, а лічильник параметрів
        мусить збігатися з заголовком. }
      Body := Tree^.Nodes[Part].FirstChild;
      while Body >= 0 do
      begin
        Inc(Count);
        Body := Tree^.Nodes[Body].NextSibling;
      end;
      Part := Tree^.Nodes[Part].NextSibling;
      Continue;
    end;
    if (Tree^.Nodes[TypeNode].Kind = akArrayType) and
       (Tree^.Nodes[TypeNode].Value = KISTOCHKA_ARRAY_OPEN) then
      D := OpenArrayDesc(TypeNode)
    else
      D := ResolveType(TypeNode);
    Body := Tree^.Nodes[Part].FirstChild;
    while (Body >= 0) and (Body <> TypeNode) and (Failure = ceNone) do
    begin
      { `cdecl; assembler`: аргументи приходять у регістрах System V, а прологу,
        який копіює їх у рамку, немає - тож слот у рамці нікому не потрібен.
        Рахувати його не можна: межа `FrameSlots > Ord(IsFunction)` у
        асемблерній гілці відмовляла б на першому ж параметрі, і
        `function CmosRead(Reg: Byte): Byte; cdecl; assembler; nostackframe`
        (адресу такої routine бере `kernel/src/wsm.rtc.pas`) була б
        недосяжна. Імені параметра в такому тілі немає - там регістри, тож
        локальної змінної теж не заводимо: невідоме ім'я краще за мовчазне
        читання [rbp+0]. }
      if Routines[Current].IsCdecl and HasAsmBody(Node) then
      begin
        Inc(Count);
        Body := Tree^.Nodes[Body].NextSibling;
        Continue;
      end;
      if Routines[Current].IsCdecl or
         (Routines[Current].IsMsAbi and (Count < 4)) then
      begin
        Inc(FrameSlots);
        if FrameSlots * 8 > MaxFrame then
          Fail(ceTooLarge, Part);
        I := -8 * FrameSlots;
      end
      else if Routines[Current].IsMsAbi then
        { П'ятий аргумент ms_abi лежить за тіньовим блоком 32 байти:
          [rsp+32] на вході, тобто [rbp+48] після push rbp. }
        I := 48 + 8 * (Count - 4)
      else
        I := 16 + 8 * (Routines[Current].ParameterCount - 1 - Count);
      Symbol := BlankSymbol;
      Symbol.TypeId := ScalarOf(D);
      Symbol.Desc := D;
      Symbol.Displacement := I;
      Symbol.Place := plFrame;
      { const-агрегат читаємо через вказівник, як var: інакше тіло
        бере локальну копію, якої ніхто не заповнював. }
      if not IsOpenArrayDesc[D] then
        if (Operation = Ord(tkVar)) or (Operation = Ord(tkOut)) or
           ((Operation = Ord(tkConst)) and
            (Descs[D].Kind in [dkArray, dkRecord])) or
           { Запис за значенням: викликач передає адресу своєї копії
             (ValueRecordArgument), тож тіло читає запис через вказівник. }
           ((Operation = Ord(tkIdentifier)) and
            (Descs[D].Kind = dkRecord)) then
          Symbol.Place := plReference;
      Symbol.ReadOnly := Operation = Ord(tkConst);
      AddLocal(Body, Symbol);
      Inc(Count);
      Body := Tree^.Nodes[Body].NextSibling;
    end;
    Part := Tree^.Nodes[Part].NextSibling;
  end;
  Body := -1;
  Child := Tree^.Nodes[Name].NextSibling;
  while (Child >= 0) and (Tree^.Nodes[Child].Kind = akParameter) do
    Child := Tree^.Nodes[Child].NextSibling;
  if Routines[Current].IsFunction then
    Child := Tree^.Nodes[Child].NextSibling;

  while (Child >= 0) and (Failure = ceNone) do
  begin
    case Tree^.Nodes[Child].Kind of
      akVarSection: DeclareVariables(Child, FrameSlots);
      akConstSection: DeclareConstants(Child);
      akRoutineDeclaration:
        begin
          { Вкладена підпрограма. Компілюємо її тут, зберігаючи стан
            батька: Current і LocalCount глобальні, і без відновлення
            батько втратив би власну рамку.
            Захоплення змінних за значенням проходить через статичну
            ланку; непідтримані посилальні параметри відхиляє
            FindOuterSymbol, не перестрибуючи через лексичне затінення. }
          SavedCurrent := Current;
          SavedLocalCount := LocalCount;
          SavedResultSlot := ResultSlot;
          SaveStaticFrame(SavedCurrent, Child);
          if Failure = ceNone then
          begin
            SavedNesting := NestingLevel;
            NestingLevel := Routines[SavedCurrent].Level + 1;
            CompileRoutine(Child);
            NestingLevel := SavedNesting;
          end;
          { DeclareRoutineHeader вкладеної функції змінює глобальний
            ResultSlot. Після повернення батько має знову бачити власний
            слот результату, зокрема коли дитина повертає запис. }
          ResultSlot := SavedResultSlot;
          Current := SavedCurrent;
          if Failure = ceNone then
            RestoreStaticFrame(SavedCurrent);
          LocalCount := SavedLocalCount;
        end;
      akCompoundStatement: Body := Child;
      akAssemblerStatement:
        begin
          Body := Child;
          AsmRoutine := True;
        end;
    else
      Fail(ceUnsupported, Child);
    end;
    Child := Tree^.Nodes[Child].NextSibling;
  end;
  if Body < 0 then
    Fail(ceUnsupported, Node);
  if AsmRoutine then
  begin
    { Параметри асемблерної підпрограми - лише скаляри, вказівники й
      AnsiString-значення за значенням, до шести (регістри System V);
      локальних змінних без рамки нема. }
    if Routines[Current].ParameterCount > 6 then
      Fail(ceUnsupported, Node);
    for I := 0 to Routines[Current].ParameterCount - 1 do
      { var/out (і нетипізований var) - це вказівник у тому самому регістрі
        System V: викликач кладе адресу, як FPC (`InvEptSingle(var
        Descriptor)` у wsm.vmx.pas). Решта - скаляри, переліки, вказівники
        й AnsiString за значенням: `const Name: AnsiString` - це теж
        вказівник на дані рядка в тому самому регістрі System V, як у FPC
        3.2.2. Дзеркало `kernel/src/wsm.rtlboot.pas:53` `NoBasicEvent(...;
        const Name: AnsiString): PEventState; assembler; nostackframe`,
        фікстура kernel_asm_const_ansistring. }
      if Routines[Current].ParamByValueRecord[I] or
         (not Routines[Current].ByReference[I] and
          not (Descs[Routines[Current].ParameterDesc[I]].Kind in
               [dkScalar, dkEnum, dkPointer, dkAnsiStr])) then
        Fail(ceUnsupported, Node);
    if FrameSlots > Ord(Routines[Current].IsFunction) then
      Fail(ceUnsupported, Node);
    Routines[Current].IsAsm := True;
    { Імена параметрів в асемблері - регістри, а не змінні рамки. }
    LocalCount := 0;
  end;
  if Failure <> ceNone then
    Exit;

  { Адреса тіла - там, де починається код, а не там, де почався розбір:
    вкладені підпрограми емітуються раніше за пролог батька. Інакше виклик
    батька стрибав би в першу вкладену. }
  Routines[Current].Position := Size;
  for I := 0 to CallFixCount - 1 do
    if CallFixRoutine[I] = Current then
      Patch(CallFixPosition[I], Size - (CallFixPosition[I] + 4));

  if AsmRoutine then
  begin
    { assembler; nostackframe: без пролога й епілога. `ret` дописує генератор,
      як FPC: у ядрі є routines без явного `ret` (wsm.rtc.pas: CmosRead
      закінчується на `in al, 71h`), і без цього рядка керування провалювалось
      у наступну routine - образ збирався, а програма падала. Явний `ret` у
      тілі лишається дозволеним: тоді дописаний стоїть недосяжним. }
    Statement(Body);
    Emit($C3);                           { ret }
    AsmRoutine := False;
    Current := -1;
    LocalCount := 0;
    Exit;
  end;

  Emit($55);                             { push rbp }
  Emit3($48, $89, $E5);                  { mov rbp, rsp }
  Emit3($48, $81, $EC);                  { sub rsp, imm32 }
  FrameFixPosition := Size;
  EmitNumber(16 * ((8 * FrameSlots + 15) div 16), 4);
  { Арена тимчасових результатів лежить у самій рамці, над локальними
    змінними: тоді адреса не залежить від rsp, який зсувають аргументи.
    Її розмір відомий лише після тіла, тож поле розміру й адреси буферів
    дописуються там же. }
  TempArenaInFrame := True;
  TempUsed := 0;
  TempFixCount := 0;
  if Routines[Current].IsMsAbi then
  begin
    { Перші чотири - в rcx, rdx, r8, r9: кладемо їх у слоти рамки (як
      cdecl), решту слотів занулюємо. П'ятий уже на стеку за тіньовим
      блоком - його слот має додатний зсув, його не чіпаємо. }
    for I := 0 to Routines[Current].ParameterCount - 1 do
      EmitStoreMsAbiArgument(I, Locals[I].Displacement);
    if Routines[Current].IsFunction then
      EmitZeroFrameSlotsAt(ResultSlot, 1);
    EmitZeroFrameSlotsAt(-8 * FrameSlots,
      FrameSlots - Routines[Current].ParameterCount -
        Ord(Routines[Current].IsFunction));
  end
  else if Routines[Current].IsCdecl then
  begin
    for I := 0 to Routines[Current].ParameterCount - 1 do
      EmitStoreCdeclArgument(I, Locals[I].Displacement);
    if Routines[Current].IsFunction then
      EmitZeroFrameSlotsAt(ResultSlot, 1);
    EmitZeroFrameSlotsAt(-8 * FrameSlots,
      FrameSlots - Routines[Current].ParameterCount -
        Ord(Routines[Current].IsFunction));
  end
  else
    EmitZeroSlots(plFrame, FrameSlots);
  if Routines[Current].Level > 0 then
  begin
    { r10 прийшов від викликача: тримаємо рамку батька в своєму слоті. }
    Emit3($4C, $89, $95);                { mov [rbp+d32], r10 }
    EmitNumber(LongWord(Routines[Current].StaticLinkSlot), 4);
  end;
  Statement(Body);
  EmitReturn;
  if (Failure = ceNone) and TempArenaInFrame then
  begin
    ArenaBytes := (TempUsed + 15) and not 15;
    FrameBytes := 16 * ((8 * FrameSlots + 15) div 16);
    if FrameBytes + ArenaBytes > MaxFrame then
      Fail(ceTooLarge, Node);
    Patch(FrameFixPosition, FrameBytes + ArenaBytes);
    for I := 0 to TempFixCount - 1 do
      Patch(TempFixPosition[I],
        -(FrameBytes + ArenaBytes) + TempFixOffset[I]);
  end;
  TempArenaInFrame := False;
  Current := -1;
  LocalCount := 0;
end;

{ PE32+ EFI-застосунок: один розділ .text, без перенесень (код не залежить
  від адреси), вхід - початок коду. }
procedure WritePeHeader;
var
  CodeLength, Total, ImageSize: LongInt;
  I: LongInt;
begin
  while Size mod $200 <> 0 do
    Emit(0);
  Total := Size;
  CodeLength := Total - UefiHeaderSize;
  ImageSize := $1000 + ((CodeLength + $FFF) div $1000) * $1000;
  Size := 0;
  Emit(Ord('M')); Emit(Ord('Z'));
  while Size < $3C do
    Emit(0);
  EmitNumber($40, 4);                    { e_lfanew }
  EmitNumber($00004550, 4);              { PE\0\0 }
  EmitNumber($8664, 2);                  { x86-64 }
  EmitNumber(1, 2);                      { розділів }
  EmitNumber(0, 8);
  EmitNumber(0, 4);
  EmitNumber(240, 2);                    { розмір опційного заголовка }
  EmitNumber($0022, 2);                  { виконуваний, адреси понад 2 ГіБ }
  EmitNumber($20B, 2);                   { PE32+ }
  EmitNumber(0, 2);
  EmitNumber(CodeLength, 4);
  EmitNumber(0, 8);
  EmitNumber($1000, 4);                  { точка входу }
  EmitNumber($1000, 4);                  { початок коду }
  EmitNumber($140000000, 8);             { бажана адреса }
  EmitNumber($1000, 4);                  { вирівнювання розділів }
  EmitNumber($200, 4);                   { вирівнювання у файлі }
  EmitNumber(0, 8);
  EmitNumber(0, 4);                      { версії ОС, образу, підсистеми }
  EmitNumber(0, 4);
  EmitNumber(ImageSize, 4);
  EmitNumber(UefiHeaderSize, 4);
  EmitNumber(0, 4);                      { контрольна сума }
  EmitNumber(10, 2);                     { EFI-застосунок }
  EmitNumber(0, 2);
  EmitNumber($100000, 8);                { стек }
  EmitNumber($1000, 8);
  EmitNumber(0, 8);                      { купа }
  EmitNumber(0, 8);
  EmitNumber(0, 4);
  EmitNumber(16, 4);                     { каталогів даних }
  for I := 1 to 16 do
    EmitNumber(0, 8);
  Emit(Ord('.')); Emit(Ord('t')); Emit(Ord('e')); Emit(Ord('x')); Emit(Ord('t'));
  EmitNumber(0, 2);
  Emit(0);
  EmitNumber(CodeLength, 4);             { віртуальний розмір }
  EmitNumber($1000, 4);                  { адреса розділу }
  EmitNumber(CodeLength, 4);             { розмір у файлі }
  EmitNumber(UefiHeaderSize, 4);         { зсув у файлі }
  EmitNumber(0, 8);
  EmitNumber(0, 4);
  EmitNumber($60000020, 4);              { код, виконуваний, читаний }
  while Size < UefiHeaderSize do
    Emit(0);
  Size := Total;
end;

procedure WriteElfSectionHeader(NameOffset, SectionType: LongWord;
  Flags, Address, Offset, SectionSize: QWord; Link, Info: LongWord;
  Alignment, EntrySize: QWord);
begin
  EmitNumber(NameOffset, 4);
  EmitNumber(SectionType, 4);
  EmitNumber(Flags, 8);
  EmitNumber(Address, 8);
  EmitNumber(Offset, 8);
  EmitNumber(SectionSize, 8);
  EmitNumber(Link, 4);
  EmitNumber(Info, 4);
  EmitNumber(Alignment, 8);
  EmitNumber(EntrySize, 8);
end;

procedure WriteElfSymbolSections(Total: LongInt);
var
  I, J, ExportCount, StrtabOffset, StrtabSize: LongInt;
  SymtabOffset, SymtabSize, ShstrtabOffset, ShstrtabSize: LongInt;
  SectionHeaderOffset, NameStart, NameEnd: LongInt;
  TextName, StrtabName, SymtabName, ShstrtabName: LongWord;
  NameSource: PChar;
begin
  ExportCount := 0;
  for I := 0 to RoutineCount - 1 do
    if Routines[I].HasPublicName then
      Inc(ExportCount);
  if ExportCount = 0 then
    Exit;

  StrtabOffset := Size;
  Emit(0);
  for I := 0 to RoutineCount - 1 do
    if Routines[I].HasPublicName then
    begin
      Routines[I].PublicNameStringOffset := LongWord(Size - StrtabOffset);
      NameStart := Size;
      NameSource := Routines[I].PublicNameSource;
      NameEnd := Routines[I].PublicNameOffset +
        Routines[I].PublicNameLength;
      J := Routines[I].PublicNameOffset;
      if (NameSource = nil) or (J < 0) or
         (Routines[I].PublicNameLength < 2) or
         (NameEnd > Routines[I].PublicNameSourceLength) or
         (NameSource[J] <> #39) or
         (NameSource[NameEnd - 1] <> #39) then
      begin
        Fail(ceUnsupported, -1);
        Exit;
      end;
      Inc(J);
      while (J < NameEnd - 1) and (Failure = ceNone) do
      begin
        if NameSource[J] = #39 then
        begin
          if (J + 1 >= NameEnd - 1) or (NameSource[J + 1] <> #39) then
          begin
            Fail(ceUnsupported, -1);
            Exit;
          end;
          Emit(39);
          Inc(J, 2);
        end
        else
        begin
          Emit(Byte(Ord(NameSource[J])));
          Inc(J);
        end;
      end;
      if Size = NameStart then
      begin
        Fail(ceUnsupported, -1);
        Exit;
      end;
      Emit(0);
    end;
  StrtabSize := Size - StrtabOffset;

  while (Size mod 8) <> 0 do
    Emit(0);
  SymtabOffset := Size;
  for I := 1 to 24 do
    Emit(0);
  for I := 0 to RoutineCount - 1 do
    if Routines[I].HasPublicName then
    begin
      if Routines[I].Position < 0 then
      begin
        Fail(ceUnknownName, -1);
        Exit;
      end;
      EmitNumber(Routines[I].PublicNameStringOffset, 4);
      Emit($12);
      Emit(0);
      EmitNumber(1, 2);
      EmitNumber(LoadAddress + QWord(Routines[I].Position), 8);
      EmitNumber(0, 8);
    end;
  SymtabSize := Size - SymtabOffset;

  ShstrtabOffset := Size;
  Emit(0);
  TextName := LongWord(Size - ShstrtabOffset);
  Emit(Ord('.')); Emit(Ord('t')); Emit(Ord('e')); Emit(Ord('x')); Emit(Ord('t')); Emit(0);
  StrtabName := LongWord(Size - ShstrtabOffset);
  Emit(Ord('.')); Emit(Ord('s')); Emit(Ord('t')); Emit(Ord('r')); Emit(Ord('t'));
  Emit(Ord('a')); Emit(Ord('b')); Emit(0);
  SymtabName := LongWord(Size - ShstrtabOffset);
  Emit(Ord('.')); Emit(Ord('s')); Emit(Ord('y')); Emit(Ord('m')); Emit(Ord('t'));
  Emit(Ord('a')); Emit(Ord('b')); Emit(0);
  ShstrtabName := LongWord(Size - ShstrtabOffset);
  Emit(Ord('.')); Emit(Ord('s')); Emit(Ord('h')); Emit(Ord('s')); Emit(Ord('t'));
  Emit(Ord('r')); Emit(Ord('t')); Emit(Ord('a')); Emit(Ord('b')); Emit(0);
  ShstrtabSize := Size - ShstrtabOffset;

  while (Size mod 8) <> 0 do
    Emit(0);
  SectionHeaderOffset := Size;
  WriteElfSectionHeader(0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
  WriteElfSectionHeader(TextName, 1, 6, LoadAddress + LinuxHeaderSize,
    LinuxHeaderSize, Total - LinuxHeaderSize, 0, 0, 16, 0);
  WriteElfSectionHeader(StrtabName, 3, 0, 0, StrtabOffset, StrtabSize,
    0, 0, 1, 0);
  WriteElfSectionHeader(SymtabName, 2, 0, 0, SymtabOffset, SymtabSize,
    2, 1, 8, 24);
  WriteElfSectionHeader(ShstrtabName, 3, 0, 0, ShstrtabOffset, ShstrtabSize,
    0, 0, 1, 0);

  Patch64(40, QWord(SectionHeaderOffset));
  Patch16(58, 64);
  Patch16(60, 5);
  Patch16(62, 4);
end;

procedure WriteHeader;
var
  Total, Bss, BssStart, I: LongInt;
begin
  if Target = ctUefi then
  begin
    WritePeHeader;
    Exit;
  end;
  Total := Size;
  { .bss: глобальні змінні за кінцем образу, з вирівнюванням на сторінку.
    У файлі їх немає - окремий сегмент має p_filesz = 0, а p_memsz = Bss;
    ядро віддає ці сторінки нулями. }
  Bss := 8 * GlobalSlots;
  BssStart := (Total + $FFF) and not $FFF;
  Size := 0;
  Emit($7F); Emit(Ord('E')); Emit(Ord('L')); Emit(Ord('F'));
  Emit3(2, 1, 1);                { 64 біти, little-endian, версія 1 }
  EmitNumber(0, 8);
  Emit(0);
  EmitNumber(2, 2);              { виконуваний }
  EmitNumber(62, 2);             { x86-64 }
  EmitNumber(1, 4);
  EmitNumber(LoadAddress + HeaderSize, 8);
  EmitNumber(64, 8);             { таблиця сегментів }
  EmitNumber(0, 8);
  EmitNumber(0, 4);
  EmitNumber(64, 2);
  EmitNumber(56, 2);
  EmitNumber(2, 2);              { два описи сегментів }
  EmitNumber(0, 6);
  { Сегмент 0: образ - заголовок і код. Лише читати й виконувати. }
  EmitNumber(1, 4);              { PT_LOAD }
  EmitNumber(5, 4);              { PF_R | PF_X }
  EmitNumber(0, 8);
  EmitNumber(LoadAddress, 8);
  EmitNumber(LoadAddress, 8);
  EmitNumber(QWord(Total), 8);
  EmitNumber(QWord(Total), 8);
  EmitNumber($1000, 8);
  { Сегмент 1: .bss - глобальні змінні. Лише читати й писати, у файлі
    нуль байтів, у пам'яті - Bss. Так код не стає записуваним (W^X). }
  EmitNumber(1, 4);              { PT_LOAD }
  EmitNumber(6, 4);              { PF_R | PF_W }
  EmitNumber(QWord(BssStart), 8);
  EmitNumber(QWord(LoadAddress + BssStart), 8);
  EmitNumber(QWord(LoadAddress + BssStart), 8);
  EmitNumber(0, 8);              { p_filesz: у файлі .bss немає }
  EmitNumber(QWord(Bss), 8);
  EmitNumber($1000, 8);
  Size := Total;
  { Адреса кінця .bss у mov r15, imm64 - тепер, коли розмір образу відомий. }
  if GlobalBaseFix >= 0 then
    Patch64(GlobalBaseFix, QWord(LoadAddress + BssStart + QWord(Bss)));
  { [rip + змінна] в асемблері: disp32 = адреса змінної - адреса наступної
    інструкції (RipFixEnd). Адреса змінної = LoadAddress + BssStart + Bss +
    зсув, наступної інструкції = LoadAddress + RipFixEnd; LoadAddress
    скорочується. }
  for I := 0 to RipFixCount - 1 do
    Patch(RipFixPosition[I], BssStart + Bss + RipFixDisp[I] - RipFixEnd[I]);
  if Failure = ceNone then
    WriteElfSymbolSections(Total);
end;

function NextUsedUnit(Source: PChar; SourceLength: LongInt;
  var Cursor: LongInt; var NameOffset, NameLength: LongInt;
  var Qualified: Boolean): Boolean;
var
  Lexer: TLexer;
  Token: TToken;
  InUses, Expect: Boolean;
begin
  NextUsedUnit := False;
  Qualified := False;
  NameOffset := 0;
  NameLength := 0;
  LexerInit(Lexer, Source, SourceLength);
  InUses := False;
  Expect := False;
  repeat
    Token := LexerNext(Lexer);
    if Token.Offset < Cursor then
    begin
      { Уже віддані імена: лише стежимо за станом речення. }
      if Token.Kind = tkUses then
      begin
        InUses := True;
        Expect := True;
      end
      else if InUses and (Token.Kind = tkSemicolon) then
        InUses := False
      else if InUses and (Token.Kind = tkComma) then
        Expect := True;
      Continue;
    end;
    if Token.Kind = tkUses then
    begin
      InUses := True;
      Expect := True;
    end
    else if InUses and (Token.Kind = tkSemicolon) then
      InUses := False
    else if InUses and (Token.Kind = tkComma) then
      Expect := True
    else if InUses and Expect and (Token.Kind = tkIdentifier) then
    begin
      NameOffset := Token.Offset;
      NameLength := Token.Length;
      Expect := False;
      { Складені імена модулів у uses не входять до поточного
        контракту Кісточки. Зчитуємо все ім'я, але позначаємо його
        як неприпустиме, щоб завантажувач відмовив до пошуку файла. }
      repeat
        Token := LexerNext(Lexer);
        if Token.Kind <> tkDot then
          Break;
        Qualified := True;
        Token := LexerNext(Lexer);
        if Token.Kind <> tkIdentifier then
          Break;
        NameLength := Token.Offset + Token.Length - NameOffset;
      until False;
      Cursor := NameOffset + NameLength;
      Exit(True);
    end
    else if InUses and Expect then
    begin
      { Щось інше замість імені. }
      Qualified := True;
      NameOffset := Token.Offset;
      NameLength := Token.Length;
      Cursor := Token.Offset + Token.Length;
      Exit(True);
    end;
  until (Token.Kind = tkEof) or (Token.Kind = tkInvalid);
end;

{ Чи вже оброблено модуль із таким ім'ям. }
function ModuleSeen(const Modules: TModuleList; Upto: LongInt; Offset,
  Length: LongInt): Boolean;
var
  I, NameOff, NameLen: LongInt;
  Lexer: TLexer;
  Token: TToken;
begin
  ModuleSeen := False;
  for I := 0 to Upto - 1 do
    if Modules[I].Arena^.Nodes[Modules[I].Root].Kind = akUnit then
    begin
      { Ім'я модуля - перший ідентифікатор після unit. }
      LexerInit(Lexer, Modules[I].Source, Modules[I].SourceLength);
      Token := LexerNext(Lexer);
      Token := LexerNext(Lexer);
      NameOff := Token.Offset;
      NameLen := Token.Length;
      { Крапкове ім'я unit: wsm.memmap. }
      repeat
        Token := LexerNext(Lexer);
        if Token.Kind <> tkDot then
          Break;
        Token := LexerNext(Lexer);
        if Token.Kind <> tkIdentifier then
          Break;
        NameLen := Token.Offset + Token.Length - NameOff;
      until False;
      if SameName(PtrInt(Modules[I].Source) + NameOff, NameLen, Offset,
        Length) then
        Exit(True);
    end;
end;

function HasBody(Routine: TAstNodeId): Boolean;
var
  Child: TAstNodeId;
begin
  HasBody := False;
  Child := Tree^.Nodes[Routine].FirstChild;
  while Child >= 0 do
  begin
    if (Tree^.Nodes[Child].Kind = akCompoundStatement) or
       (Tree^.Nodes[Child].Kind = akAssemblerStatement) then
      Exit(True);
    Child := Tree^.Nodes[Child].NextSibling;
  end;
end;

{ Скомпілювати секцію initialization або finalization модуля як окремий
  thunk: код із ret, який викликають на старті (init, у порядку модулів) або
  на виході (final, у зворотному порядку). Секція - послідовність операторів
  рівня модуля, тож Current = -1 і тимчасова арена в .bss, як у головної
  програми. }
procedure EmitModuleSection(Section, ModuleIndex: LongInt;
  IsInitialization: Boolean);
var
  Skip, Start: LongInt;
  SavedCurrent, SavedLocalCount, SavedNesting, SavedResultSlot: LongInt;
  SavedLoopCount, SavedLoopNest, SavedBreakCount, SavedContinueCount: LongInt;
  SavedTryDepth, SavedTempUsed, SavedTempFixCount: LongInt;
  SavedTempInFrame: Boolean;
begin
  Skip := Jump($E9, 0);
  Start := Size;
  SavedCurrent := Current;
  SavedLocalCount := LocalCount;
  SavedNesting := NestingLevel;
  SavedResultSlot := ResultSlot;
  SavedLoopCount := LoopCount;
  SavedLoopNest := LoopNest;
  SavedBreakCount := BreakCount;
  SavedContinueCount := ContinueCount;
  SavedTryDepth := TryDepth;
  SavedTempInFrame := TempArenaInFrame;
  SavedTempUsed := TempUsed;
  SavedTempFixCount := TempFixCount;
  Current := -1;
  LocalCount := 0;
  NestingLevel := 0;
  ResultSlot := 0;
  LoopCount := 0;
  LoopNest := 0;
  BreakCount := 0;
  ContinueCount := 0;
  TryDepth := 0;
  TempArenaInFrame := False;
  TempUsed := 0;
  TempFixCount := 0;
  Statement(Section);
  Emit($C3);                             { ret }
  Current := SavedCurrent;
  LocalCount := SavedLocalCount;
  NestingLevel := SavedNesting;
  ResultSlot := SavedResultSlot;
  LoopCount := SavedLoopCount;
  LoopNest := SavedLoopNest;
  BreakCount := SavedBreakCount;
  ContinueCount := SavedContinueCount;
  TryDepth := SavedTryDepth;
  TempArenaInFrame := SavedTempInFrame;
  TempUsed := SavedTempUsed;
  TempFixCount := SavedTempFixCount;
  Land(Skip);
  if IsInitialization then
    ModuleInitThunk[ModuleIndex] := Start
  else
    ModuleFinalThunk[ModuleIndex] := Start;
end;

procedure CompileModule(var Modules: TModuleList; Index, Count: LongInt;
  var Body: TAstNodeId);
var
  Root, Child: TAstNodeId;
  Cursor, NameOffset, NameLength, Unused: LongInt;
  Qualified, IsProgram: Boolean;
begin
  Body := -1;
  Unused := 0;
  CompilingModule := Index;
  ModuleRoutineStart := RoutineCount;
  NestingLevel := 0;
  { Видимі модулі: сам і всі, що вже скомпільовані (uses іде першим). }
  { @Modules - адреса слота параметра-посилання, а не масиву: беремо
    адресу першого елемента й приводимо до покажчика на весь масив. }
  ModulesNow := PModuleList(@Modules[0]);
  ModulesVisible := Index + 1;
  Text := Modules[Index].Source;
  TextLength := Modules[Index].SourceLength;
  { Кеш AttModeAt прив'язаний до покажчика тексту; скидаємо на кожен
    модуль, щоб повторно використаний буфер не дав відповідь із чужого
    тексту. }
  AttResetCache;
  ModuleLongStrings := SourceDeclaresLongStrings(Text, TextLength);
  Tree := Modules[Index].Arena;
  Root := Modules[Index].Root;
  ProgramName := -1;
  IsProgram := Index = Count - 1;
  if (Root < 0) or (Tree^.Nodes[Root].Kind <> akProgram) and
     (Tree^.Nodes[Root].Kind <> akUnit) or
     (IsProgram <> (Tree^.Nodes[Root].Kind = akProgram)) then
  begin
    Fail(ceNotProgram, Root);
    Exit;
  end;
  { Усі модулі з uses мають бути вже оброблені (залежності йдуть першими). }
  Cursor := 0;
  while NextUsedUnit(Text, TextLength, Cursor, NameOffset, NameLength,
    Qualified) do
    { Складені імена модулів (wsm.memmap) - звичайні модулі ядра, не відмова. }
    if not ModuleSeen(Modules, Index, NameOffset, NameLength) then
    begin
      FailureOffset := NameOffset;
      Failure := ceUnknownName;
      Exit;
    end;
  { Прохід 1: типи, константи й заголовки підпрограм. Без нього виклик
    підпрограми, оголошеної нижче, не мав би адреси в таблиці Routines. }
  Child := Tree^.Nodes[Root].FirstChild;
  while (Child >= 0) and (Failure = ceNone) do
  begin
    case Tree^.Nodes[Child].Kind of
      akIdentifier: if IsProgram and (ProgramName < 0) then ProgramName := Child;
      akConstSection: DeclareConstants(Child);
      akTypeSection: DeclareTypes(Child);
      akRoutineDeclaration:
        { Заголовок в interface без тіла - лише обіцянка. }
        if HasBody(Child) or
           ((Tree^.Nodes[Child].Value and KISTOCHKA_ROUTINE_FORWARD) <> 0) or
           ((Tree^.Nodes[Child].Value and KISTOCHKA_ROUTINE_EXTERNAL) <> 0) or
           not IsProgram then
        begin
          Unused := 0;
          Current := DeclareRoutineHeader(Child, Unused);
          Current := -1;
        end
        else if IsProgram then
          Fail(ceUnsupported, Child);
      akVarSection, akCompoundStatement: ;   { їх бере прохід 2 }
    else
      Fail(ceUnsupported, Child);
    end;
    Child := Tree^.Nodes[Child].NextSibling;
  end;

  { Прохід 2: змінні, тіла й головна програма. akVarSection навмисно тут:
    глобальна змінна, оголошена нижче, не має стати видимою тілу вище
    (refuse_later_global). }
  Unused := 0;
  Child := Tree^.Nodes[Root].FirstChild;
  while (Child >= 0) and (Failure = ceNone) do
  begin
    case Tree^.Nodes[Child].Kind of
      akVarSection: DeclareVariables(Child, Unused);
      akIdentifier, akConstSection, akTypeSection: ;   { уже в проході 1 }
      akRoutineDeclaration:
        if HasBody(Child) or
           ((Tree^.Nodes[Child].Value and KISTOCHKA_ROUTINE_EXTERNAL) <> 0) then
          CompileRoutine(Child)
        else if (Tree^.Nodes[Child].Value and KISTOCHKA_ROUTINE_FORWARD) = 0 then
        begin
          if IsProgram then
            Fail(ceUnsupported, Child);
        end;
      akCompoundStatement:
        if IsProgram then
          Body := Child
        else if Tree^.Nodes[Child].Value = KISTOCHKA_SECTION_INITIALIZATION then
          EmitModuleSection(Child, Index, True)
        else if Tree^.Nodes[Child].Value = KISTOCHKA_SECTION_FINALIZATION then
        begin
          { У UEFI-цілі фіналізація не реалізована: краще відмова, ніж
            тихо пропустити секцію. }
          if Target = ctUefi then
            Fail(ceUnsupported, Child)
          else
            EmitModuleSection(Child, Index, False);
        end
        else
          Fail(ceUnsupported, Child);
    else
      Fail(ceUnsupported, Child);
    end;
    Child := Tree^.Nodes[Child].NextSibling;
  end;
end;

{ Чи є хоч в одному модулі секція finalization. Потрібно до генерації коду:
  від цього залежить, чи вставляти виклик фіналізації в місця виходу (і чи
  взагалі виділяти слот-сторож). Коли секцій немає, образ не змінюється. }
function ModulesHaveFinalization(const Modules: TModuleList;
  Count: LongInt): Boolean;
var
  M: LongInt;
  Arena: PAstArena;
  Child: TAstNodeId;
begin
  ModulesHaveFinalization := False;
  for M := 0 to Count - 1 do
  begin
    Arena := Modules[M].Arena;
    if (Arena = nil) or (Modules[M].Root < 0) then
      Continue;
    Child := Arena^.Nodes[Modules[M].Root].FirstChild;
    while Child >= 0 do
    begin
      if (Arena^.Nodes[Child].Kind = akCompoundStatement) and
         (Arena^.Nodes[Child].Value = KISTOCHKA_SECTION_FINALIZATION) then
      begin
        ModulesHaveFinalization := True;
        Exit;
      end;
      Child := Arena^.Nodes[Child].NextSibling;
    end;
  end;
end;

function GenerateElfModules(var Modules: TModuleList; Count: LongInt;
  var Image: TImage; var ImageLength: LongInt; var Error: TCodeError;
  var ErrorOffset, ErrorModule: LongInt): Boolean;
var
  Body, Main: TAstNodeId;
  M, ToMain, DoneJump: LongInt;
begin
  Buffer := @Image;
  if Target = ctUefi then
    HeaderSize := UefiHeaderSize
  else
    HeaderSize := LinuxHeaderSize;
  Size := HeaderSize;
  Failure := ceNone;
  FailureOffset := 0;
  CompilingModule := 0;
  GlobalCount := 0;
  GlobalSlots := 0;
  ArgvSlot := 0;
  HeapUsedSlot := 0;
  HeapArenaDisp := 0;
  IoResultSlot := 0;
  ExitCodeSlot := 0;
  ErrorAddrSlot := 0;
  MemoryManagerSlot := 0;
  FinalizedSlot := 0;
  FinalCallFixCount := 0;
  FinalizerThunk := -1;
  for M := 0 to KISTOCHKA_MAX_MODULES - 1 do
  begin
    ModuleInitThunk[M] := -1;
    ModuleFinalThunk[M] := -1;
    ModuleNameReady[M] := False;
  end;
  if (Count >= 1) and (Count <= KISTOCHKA_MAX_MODULES) then
    HasFinalization := ModulesHaveFinalization(Modules, Count)
  else
    HasFinalization := False;
  if Target = ctLinux then
  begin
    Inc(GlobalSlots);
    ArgvSlot := -8 * GlobalSlots;
    Inc(GlobalSlots);
    IoResultSlot := -8 * GlobalSlots;
    Inc(GlobalSlots);
    ExitCodeSlot := -8 * GlobalSlots;
    Inc(GlobalSlots);
    ErrorAddrSlot := -8 * GlobalSlots;
  end;
  { TMemoryManager: 104 байти = 13 слотів по 8 на обох цілях.
    Linux розміщує їх у .bss; UEFI - у стековій рамці, яку задає r15. }
  Inc(GlobalSlots, 13);
  MemoryManagerSlot := -8 * GlobalSlots;
  if Target = ctLinux then
  begin
    if HasFinalization then
    begin
      { Сторож: блок фіналізації виконується один раз, навіть якщо Halt
        усередині фіналізації знову веде в EmitExit. }
      Inc(GlobalSlots);
      FinalizedSlot := -8 * GlobalSlots;
    end;
    { Арена тимчасових результатів головної програми: рамки в неї немає,
      тож вона живе в .bss поруч із глобальними змінними. }
    Inc(GlobalSlots, KISTOCHKA_MAIN_TEMP_ARENA div 8);
    TempArenaDisp := -8 * GlobalSlots;
  end;
  TempArenaInFrame := False;
  TempUsed := 0;
  GlobalBaseFix := -1;
  RoutineCount := 0;
  SigCount := 0;
  ViaActive := False;
  ViaValueActive := False;
  LocalCount := 0;
  NestingLevel := 0;
  LoopCount := 0;
  LoopNest := 0;
  BreakCount := 0;
  FieldCount := 0;
  UserTypeCount := 0;
  AsmRoutine := False;
  PoolLength := 0;
  EmptyAnsiOffset := -1;   { стала порожнього рядка належить пулу }
  LastStoreEnd := -1;
  PoolFixCount := 0;
  InitCount := 0;
  CallFixCount := 0;
  RipFixCount := 0;
  RipFixPending := -1;
  FillChar(IsOpenArrayDesc, SizeOf(IsOpenArrayDesc), 0);
  FillChar(IsDynArrayDesc, SizeOf(IsDynArrayDesc), 0);
  InitDescs;
  Current := -1;
  ResultSlot := 0;
  ProgramName := -1;
  Body := -1;
  Main := -1;
  ErrorModule := 0;
  Text := nil;
  TextLength := 0;
  Tree := nil;

  { Точка входу - перехід через підпрограми до головної програми. }
  ToMain := Jump($E9, 0);

  if (Count < 1) or (Count > KISTOCHKA_MAX_MODULES) then
    Failure := ceNotProgram;
  M := 0;
  while (M < Count) and (Failure = ceNone) do
  begin
    ErrorModule := M;
    CompileModule(Modules, M, Count, Body);
    if M = Count - 1 then
      Main := Body;
    Inc(M);
  end;

  if (Failure = ceNone) and HasFinalization then
  begin
    { Спільний блок фіналізації: один раз виконує секції finalization усіх
      модулів у зворотному порядку (головна програма секцій не має).
      Викликається з місць виходу через call, адреси яких дописуються нижче. }
    FinalizerThunk := Size;
    Emit3($49, $83, $BF);              { cmp qword [r15+FinalizedSlot], 0 }
    EmitNumber(LongWord(FinalizedSlot), 4);
    Emit(0);
    DoneJump := Jump($0F, $85);        { jne done }
    Emit3($49, $C7, $87);              { mov qword [r15+FinalizedSlot], 1 }
    EmitNumber(LongWord(FinalizedSlot), 4);
    EmitNumber(1, 4);
    for M := Count - 2 downto 0 do
      if ModuleFinalThunk[M] >= 0 then
        JumpBack($E8, 0, ModuleFinalThunk[M]);
    Emit($C3);                         { ret }
    Land(DoneJump);
  end;

  if (Failure = ceNone) and (Main < 0) then
    Fail(ceUnsupported, Modules[Count - 1].Root);

  if Failure = ceNone then
  begin
    Land(ToMain);
    if Target = ctUefi then
    begin
      { Збираємо регістри, які за ABI мусять пережити виклик: rdi, rsi, r15. }
      Emit2($57, $56);           { push rdi; push rsi }
      Emit2($41, $57);           { push r15 }
    end;
    if Target = ctUefi then
    begin
      Emit3($49, $89, $E7);      { mov r15, rsp }
      Emit3($48, $81, $EC);      { sub rsp, imm32 }
      EmitNumber(16 * ((8 * GlobalSlots + 15) div 16), 4);
      EmitZeroSlots(plGlobal, GlobalSlots);
    end
    else
    begin
      { Linux: глобальні змінні живуть у .bss за кінцем образу. r15
        указує на кінець .bss, тож зсуви лишаються від'ємними, як і в
        рамці. Саму адресу знаємо лише після того, як складено весь код,
        тому тут лишається поле під неї (GlobalBaseFix). Нулити .bss не
        треба: ядро віддає ці сторінки нулями. }
      Emit2($49, $BF);           { mov r15, imm64 }
      GlobalBaseFix := Size;
      EmitNumber(0, 8);
      Emit3($49, $89, $A7);      { mov [r15+ArgvSlot], rsp }
      EmitNumber(LongWord(ArgvSlot), 4);
    end;
    for M := 0 to InitCount - 1 do
      JumpBack($E8, 0, InitThunk[M]);    { call ініціалізатора }
    { Секції initialization модулів - у порядку залежностей (uses першим). }
    for M := 0 to Count - 2 do
      if ModuleInitThunk[M] >= 0 then
        JumpBack($E8, 0, ModuleInitThunk[M]);
    { Головна програма не має рамки, тож її арена - у .bss. }
    TempArenaInFrame := False;
    TempUsed := 0;
    TempFixCount := 0;
    Statement(Main);
    { Нормальне завершення повертає ExitCode, як FPC; у UEFI слота немає,
      тож там код виходу лишається 0. }
    if Target = ctLinux then
      EmitLoad(ttLongInt, plGlobal, ExitCodeSlot, 0)
    else
      Emit2($31, $C0);
    EmitExit;
    if HasFinalization then
      for M := 0 to FinalCallFixCount - 1 do
        Patch(FinalCallFix[M], FinalizerThunk - (FinalCallFix[M] + 4));
    FlushPool;
    { forward без тіла: виклики лишилися б без адреси. }
    { Виклик без адреси: forward або заголовок, чиє тіло не з'явилось. }
    for M := 0 to CallFixCount - 1 do
      if Routines[CallFixRoutine[M]].Position < 0 then
        Failure := ceUnknownName;
  end;

  if Failure = ceNone then
    WriteHeader;

  Error := Failure;
  ErrorOffset := FailureOffset;
  if Failure = ceNone then
    ImageLength := Size
  else
    ImageLength := 0;
  GenerateElfModules := Failure = ceNone;
end;

procedure SetCodeTarget(Target: TCodeTarget);
begin
  kistochka_codegen.Target := Target;
  { Умовні символи вихідного Pascal описують ціль, а не Linux-хост Кісточки. }
  LexerSetTargetUnix(Target = ctLinux);
end;

function GenerateElf(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; Root: TAstNodeId; var Image: TImage;
  var ImageLength: LongInt; var Error: TCodeError;
  var ErrorOffset: LongInt): Boolean;
var
  Modules: TModuleList;
  Module: LongInt;
begin
  Modules[0].Source := Source;
  Modules[0].SourceLength := SourceLength;
  Modules[0].Arena := @Arena;
  Modules[0].Root := Root;
  GenerateElf := GenerateElfModules(Modules, 1, Image, ImageLength, Error,
    ErrorOffset, Module);
end;

end.
