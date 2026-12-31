{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Кісточка: лексичний аналізатор строгого Pascal nucleus.
  Лише статична пам'ять і System; без SysUtils, Classes, рядків чи винятків. }

unit kistochka_lexer;

{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}

interface

type
  TTokenKind = (
    tkInvalid, tkEof, tkIdentifier, tkInteger, tkCharacter, tkString,
    tkProgram, tkUnit, tkInterface, tkImplementation, tkUses,
    tkConst, tkType, tkVar, tkOut, tkProcedure, tkFunction,
    tkBegin, tkEnd, tkIf, tkThen, tkElse, tkCase, tkOf, tkSet,
    tkWhile, tkDo, tkFor, tkTo, tkDownto, tkRepeat, tkUntil,
    tkArray, tkRecord, tkPacked, tkAsm,
    tkNot, tkAnd, tkOr, tkXor, tkShl, tkShr, tkDiv, tkMod, tkIn,
    tkByte, tkWord, tkLongWord, tkQWord, tkLongInt, tkInt64,
    tkBoolean, tkChar, tkPointer, tkPtrUInt, tkStringType,
    tkTrue, tkFalse, tkNil,
    tkForbidden,
    tkPlus, tkMinus, tkStar, tkSlash,
    tkEqual, tkNotEqual, tkLess, tkLessEqual, tkGreater, tkGreaterEqual,
    tkAssign, tkColon, tkSemicolon, tkComma, tkDot, tkRange,
    tkLParen, tkRParen, tkLBracket, tkRBracket, tkCaret, tkAt,
    { Спробуй-нарешті стоять у кінці переліку, щоб порядкові значення
      наявних лексем не зсувалися. }
    tkTry, tkFinally,
    { Дійсний літерал: 0.3, 1.5, 1.6e-3, 1E9. Значення не обчислюється
      (NumberValue - ціле QWord), парсер будує вузол akRealLiteral, а
      кодогенератор відмовляє ceUnsupported: Double він ще не вміє. }
    tkReal
  );

  TLexError = (
    leNone,
    leInvalidSource,
    leUnexpectedCharacter,
    leUnterminatedComment,
    leCompilerDirective,
    leBadCharacterLiteral,
    leUnterminatedCharacter,
    leIntegerOverflow
  );

  TToken = record
    Kind: TTokenKind;
    Offset: LongInt;
    Length: LongInt;
    Line: LongInt;
    Column: LongInt;
    NumberValue: QWord;
  end;

  TLexer = record
    Source: PChar;
    SourceLength: LongInt;
    Offset: LongInt;
    Line: LongInt;
    Column: LongInt;
    Error: TLexError;
    ErrorOffset: LongInt;
    ErrorLine: LongInt;
    ErrorColumn: LongInt;
    AsmModeIntel: Boolean;
    AsmModeAtt: Boolean;
    FpcMode: Boolean;           { -Mfpc за замовчуванням; ObjFPC лише явно }
    IfDepth: LongInt;          { відкриті умовні рівні }
    IfActive: array[0..15] of Boolean;  { чи взято гілку на цьому рівні }
    IfElseSeen: array[0..15] of Boolean; { чи вже був ELSE на цьому рівні }
    EnumSizeOne: Boolean;       { режим компактного зберігання переліків }
    PackRecords: LongInt;       { $PACKRECORDS: 0 = природне, 1/2/4 = стеля }
  end;

procedure LexerInit(var L: TLexer; Source: PChar; SourceLength: LongInt);
function LexerNext(var L: TLexer): TToken;
procedure LexerNextTo(var L: TLexer; var T: TToken);
{ Компіляційні символи з командного рядка (-dNAME), як у FPC. Діють на
  весь прогін, тому живуть тут, а не в TLexer: парсер виразів створює
  власний лексер на кожен вираз, а символи в FPC спільні для всіх. }
procedure LexerAddDefine(const Name: ShortString);
procedure LexerResetDefines;
{ UNIX - ознака цілі компіляції, не хоста, на якому працює сама Кісточка. }
procedure LexerSetTargetUnix(Defined: Boolean);

implementation

const
  KISTOCHKA_MAX_DEFINES = 16;

var
  DefineCount: LongInt;
  DefineNames: array[0..KISTOCHKA_MAX_DEFINES - 1] of ShortString;
  TargetUnix: Boolean = True;

procedure AppendDefineChar(var Target: ShortString; Value: Char);
var
  TargetLength: LongInt;
begin
  TargetLength := Length(Target);
  if TargetLength >= 63 then
    Exit;
  Target[TargetLength + 1] := Value;
  Target[0] := Chr(TargetLength + 1);
end;

procedure LexerResetDefines;
begin
  DefineCount := 0;
end;

procedure LexerSetTargetUnix(Defined: Boolean);
begin
  TargetUnix := Defined;
end;

procedure LexerAddDefine(const Name: ShortString);
var
  I, J, N: LongInt;
  C: Char;
  Same: Boolean;
begin
  N := Length(Name);
  if (N <= 0) or (N > 63) then
    Exit;
  for I := 0 to DefineCount - 1 do
  begin
    if Length(DefineNames[I]) <> N then
      Continue;
    Same := True;
    for J := 1 to N do
    begin
      C := Name[J];
      if (C >= 'a') and (C <= 'z') then
        C := Chr(Ord(C) - 32);
      if DefineNames[I][J] <> C then
      begin
        Same := False;
        Break;
      end;
    end;
    if Same then
      Exit;
  end;
  if DefineCount >= KISTOCHKA_MAX_DEFINES then
    Exit;
  DefineNames[DefineCount] := '';
  for J := 1 to N do
  begin
    C := Name[J];
    if (C >= 'a') and (C <= 'z') then
      C := Chr(Ord(C) - 32);
    AppendDefineChar(DefineNames[DefineCount], C);
  end;
  DefineCount := DefineCount + 1;
end;

procedure LexerInit(var L: TLexer; Source: PChar; SourceLength: LongInt);
begin
  L.Source := Source;
  L.SourceLength := SourceLength;
  L.Offset := 0;
  L.Line := 1;
  L.Column := 1;
  L.Error := leNone;
  L.ErrorOffset := 0;
  L.ErrorLine := 1;
  L.ErrorColumn := 1;
  L.AsmModeIntel := False;
  L.AsmModeAtt := False;
  L.FpcMode := True;
  L.EnumSizeOne := False;
  L.PackRecords := 0;
  L.IfDepth := 0;
  { IfActive та IfElseSeen тут не обнуляються: читаються вони лише за
    індексом IfDepth - 1, коли IfDepth > 0, а кожен рівень пишеться
    повністю в момент входу в нього (HandleConditional: IfActive[IfDepth]
    := Defined; IfElseSeen[IfDepth] := False; Inc(IfDepth)). Тобто читання
    завжди йде після запису того самого рівня, і початкові значення не
    спостерігаються. Обнулення 32 байтів коштувало сталу роботу на кожен
    LexerInit, а LexerInit кличеться не лише на файл: парсер виразів
    запускає власний лексер на кожен найзовнішній вираз (122 виклики на
    файл корпусу). }
  if (SourceLength < 0) or ((SourceLength > 0) and (Source = nil)) then
  begin
    L.Error := leInvalidSource;
    L.ErrorOffset := 0;
    L.ErrorLine := 1;
    L.ErrorColumn := 1;
  end;
end;

function At(const L: TLexer; Delta: LongInt): Char inline;
var
  I: LongInt;
begin
  I := L.Offset + Delta;
  if (L.Source = nil) or (I < 0) or (I >= L.SourceLength) then
    At := #0
  else
    At := L.Source[I];
end;

procedure Advance(var L: TLexer) inline;
var
  C: Char;
begin
  if (L.Source = nil) or (L.Offset >= L.SourceLength) then
    Exit;

  C := L.Source[L.Offset];
  L.Offset := L.Offset + 1;
  if C = #10 then
  begin
    L.Line := L.Line + 1;
    L.Column := 1;
  end
  else if C = #13 then
  begin
    if At(L, 0) <> #10 then
      L.Line := L.Line + 1;
    L.Column := 1;
  end
  else
    L.Column := L.Column + 1;
end;

procedure SetLexError(var L: TLexer; Error: TLexError);
begin
  if L.Error <> leNone then
    Exit;
  L.Error := Error;
  L.ErrorOffset := L.Offset;
  L.ErrorLine := L.Line;
  L.ErrorColumn := L.Column;
end;

function IsSpace(C: Char): Boolean inline;
begin
  IsSpace := (C = ' ') or (C = #9) or (C = #10) or (C = #13);
end;

function IsDigit(C: Char): Boolean inline;
begin
  IsDigit := (C >= '0') and (C <= '9');
end;

function IsHexDigit(C: Char): Boolean inline;
begin
  IsHexDigit := IsDigit(C) or ((C >= 'a') and (C <= 'f')) or
    ((C >= 'A') and (C <= 'F'));
end;

function HexValue(C: Char): LongInt;
begin
  if IsDigit(C) then
    HexValue := Ord(C) - Ord('0')
  else if (C >= 'a') and (C <= 'f') then
    HexValue := Ord(C) - Ord('a') + 10
  else
    HexValue := Ord(C) - Ord('A') + 10;
end;

{ Клас байта в імені: 0 - не частина імені, 1 - частина (цифра),
  2 - початок і частина. Імена - лише ASCII, як у FPC: текст системи Unicode
  живе в літералах і коментарях, а байти понад $7F імені не починають.
  Таблиця, а не множина: читання байта за індексом - одна інструкція, а цей
  рядок виконується на кожен байт ідентифікатора. }
const
  IdentifierByteClass: array[0..255] of Byte = (
      0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,
      0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,
      0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,
      1,   1,   1,   1,   1,   1,   1,   1,   1,   1,   0,   0,   0,   0,   0,   0,
      0,   2,   2,   2,   2,   2,   2,   2,   2,   2,   2,   2,   2,   2,   2,   2,
      2,   2,   2,   2,   2,   2,   2,   2,   2,   2,   2,   0,   0,   0,   0,   2,
      0,   2,   2,   2,   2,   2,   2,   2,   2,   2,   2,   2,   2,   2,   2,   2,
      2,   2,   2,   2,   2,   2,   2,   2,   2,   2,   2,   0,   0,   0,   0,   0,
      0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,
      0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,
      0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,
      0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,
      0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,
      0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,
      0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,
      0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0
  );

function IsIdentifierStart(C: Char): Boolean; inline;
begin
  IsIdentifierStart := IdentifierByteClass[Ord(C)] = 2;
end;

function IsIdentifierPart(C: Char): Boolean; inline;
begin
  IsIdentifierPart := IdentifierByteClass[Ord(C)] <> 0;
end;

{ Скінченний список директив, які не змінюють граматику підмножини.
  Директива $Z1 задає FPC компактний формат перелічень; backend Кісточки вже
  вибирає ширину за кількістю елементів. Codepage UTF8 потрібна для ядра.
  Q- і R- вимикають перевірки переповнення й діапазону: Кісточка не емітить
  ні тих, ні тих, тож вимкнений стан - це рівно те, що вона робить. Увімкнені
  Q+ і R+ лишаються забороненими: мовчки брати гілку без перевірок не можна.
  Складні розширення записів не входять до цільової підмножини й
  відхиляються парсером.
  Умовна компіляція обробляється окремо нижче; include й невідомі
  директиви лишаються відмовою. }
{ Директива кодування джерела: приймається лише UTF8. Кісточка байтів не
  перекодовує, а джерела системи - Unicode. }
function AsciiUpper(C: Char): Char inline;
begin
  if (C >= 'a') and (C <= 'z') then
    AsciiUpper := Chr(Ord(C) - 32)
  else
    AsciiUpper := C;
end;

function IsCodepageDirective(const L: TLexer): Boolean;
const
  { PChar, а не string: індексація з нуля, як у решті коду. }
  Prefix: PChar = '{$CODEPAGE';
  Names: array[0..0] of PChar = ('UTF8');
var
  Text: array[0..47] of Char;
  Count, I, J: LongInt;
  Upper: Char;
  Matches: Boolean;
begin
  IsCodepageDirective := False;
  Count := 0;
  while Count <= 47 do
  begin
    Upper := At(L, Count);
    if Upper = #0 then
      Exit;
    if Upper = '}' then
      Break;
    if (Upper >= 'a') and (Upper <= 'z') then
      Upper := Chr(Ord(Upper) - 32);
    Text[Count] := Upper;
    Inc(Count);
  end;
  if Count > 47 then
    Exit;
  J := 0;
  while Prefix[J] <> #0 do
  begin
    if (J >= Count) or (Text[J] <> Prefix[J]) then
      Exit;
    Inc(J);
  end;
  { Далі - рівно один пробіл і назва профілю до закривної дужки. }
  for I := Low(Names) to High(Names) do
  begin
    J := 0;
    Matches := True;
    while Names[I][J] <> #0 do
    begin
      if (J + 11 >= Count) or (Text[J + 11] <> Names[I][J]) then
      begin
        Matches := False;
        Break;
      end;
      Inc(J);
    end;
    if Matches and (J + 11 = Count) then
    begin
      IsCodepageDirective := True;
      Exit;
    end;
  end;
end;

function IsSupportedDirective(const L: TLexer): Boolean;
const
  UnitPathPrefix: PChar = '{$UNITPATH ';
  { PACKRECORDS 8 і DEFAULT збігаються з природним вирівнюванням, яким
    Кісточка й так розкладає записи; інші значення відхиляються. }
  Allowed: array[0..21] of PChar =
    ('{$mode fpc}', '{$mode objfpc}', '{$H+}', '{$H-}', '{$J+}', '{$J-}', '{$Z1}',
     '{$codepage UTF8}', '{$asmmode intel}', '{$asmmode att}',
     '{$I-}', '{$I+}', '{$Q-}', '{$R-}',
     '{$pointermath on}',
     '{$PACKRECORDS 8}', '{$PACKRECORDS DEFAULT}',
     '{$PACKRECORDS 1}', '{$PACKRECORDS 2}', '{$PACKRECORDS 4}',
     { Зберегти й відновити перемикачі компіляції: Кісточка перемикачів не
       тримає (перевірок часу виконання немає), тож обидві директиви - no-op.
       Без них ui/src/vy_settings.pas (директиви push, Q-, R-) не читався. }
     '{$push}', '{$pop}');
var
  I, J: LongInt;
begin
  if IsCodepageDirective(L) then
  begin
    IsSupportedDirective := True;
    Exit;
  end;
  { Директива UNITPATH: шлях пошуку юнітів. Кісточка бере теки лише з -Fu, тож
    директива нічого не змінює; приймаємо, щоб файл читався (vyshnia_selftests). }
  J := 0;
  while UnitPathPrefix[J] <> #0 do
  begin
    if AsciiUpper(At(L, J)) <> AsciiUpper(UnitPathPrefix[J]) then
      Break;
    Inc(J);
  end;
  if UnitPathPrefix[J] = #0 then
  begin
    IsSupportedDirective := True;
    Exit;
  end;
  for I := Low(Allowed) to High(Allowed) do
  begin
    J := 0;
    while (Allowed[I][J] <> #0) and
          (AsciiUpper(At(L, J)) = AsciiUpper(Allowed[I][J])) do
      Inc(J);
    if Allowed[I][J] = #0 then
    begin
      IsSupportedDirective := True;
      Exit;
    end;
  end;
  { Перемикач компіляції `⟨$X-⟩` - ВИМКНЕННЯ перевірки часу виконання
    FPC (діапазон, переповнення, коротке замикання, розмір). Кісточка
    генерує код прямо й таких перевірок не має, тож вимкнення на вихід
    не впливає: обіцянка "перевірок не буде" виконується сама собою.
    Без цього `⟨$Q-⟩⟨$R-⟩` у kernel/wsm_block.pas валило лексер, і
    чотири модулі ядра не компілювалися через залежність.

    `⟨$X+⟩` - навпаки, ВВІМКНЕННЯ перевірки. Його приймати не можна:
    програма тоді сподівається на перевірку, якої ми не зробимо, і
    різниця буде тихою. Такі директиви лишаються забороненими, і
    вартовий у наборі перевірок це стереже.

    Умовна компіляція (⟨$IFDEF⟩) і включення (⟨$I файл⟩) сюди не
    потрапляють: у них після літери йде не -. }
  { Приймаємо `⟨$X-⟩` ЛИШЕ для перемикачів, чия обіцянка в підмножині
    виконується сама собою:
      Q - перевірка переповнення,   R - перевірка діапазону,
      S - перевірка стека,          C - твердження (assert),
      B - коротке замикання (Кісточка й так обчислює and/or коротко:
          звірено з FPC, код виходу збігається).
    Решта - ВІДМОВА, а не тиха губка: ⟨$T-⟩ змінює тип `@` (Pointer
    замість ^T), ⟨$V-⟩/⟨$X-⟩ міняють семантику перевірок, і прийняти їх
    означало б обіцяти поведінку, якої кодогенератор не робить. }
  { `⟨$POINTERMATH ON⟩` приймаємо, `⟨$POINTERMATH OFF⟩` - ні.
    ON дозволяє `P[i]` і арифметику над вказівниками. Індексацію Кісточка
    вже вміє (P[i] читає й пише крізь вказівник), а форми, яких не вміє
    (P + 1, P - P), відмовляє на кодогенерації - тобто обіцянка директиви
    виконується рівно настільки, наскільки її виконує код.
    OFF навпаки ЗАБОРОНЯЄ індексацію: прийняти його означало б знову
    дозволити P[i] там, де FPC відмовить, - тиха розбіжність у той бік,
    який проєкт тримає забороненим (як `⟨$X+⟩` нижче).
    Саме ця директива тримала `kernel/src/wsm.kernel_komora.pas` поза
    розбором: рядок 10 не проходив лексер, і шість модулів ядра, що
    тягнуть «Комору», стояли в DEP_BLOCKED. }
  if (At(L, 0) = '{') and (At(L, 1) = '$') then
  begin
    J := 2;
    if (At(L, J) in ['B', 'C', 'Q', 'R', 'S']) and
       (At(L, J + 1) = '-') and (At(L, J + 2) = '}') then
       begin
      IsSupportedDirective := True;
      Exit;
       end;
  end;
  IsSupportedDirective := False;
end;

{ Умовні директиви та назви підтриманих директив порівнюються без
  урахування ASCII-регістру. Невзята гілка сканується лексично:
  рядки й коментарі непрозорі для розпізнавання умовних директив. }
function DirectiveIs(const L: TLexer; Directive: PChar): Boolean;
var
  I: LongInt;
begin
  I := 0;
  while Directive[I] <> #0 do
  begin
    if AsciiUpper(At(L, I)) <> AsciiUpper(Directive[I]) then
    begin
      DirectiveIs := False;
      Exit;
    end;
    Inc(I);
  end;
  DirectiveIs := True;
end;

function IsIntelAsmModeDirective(const L: TLexer): Boolean;
begin
  IsIntelAsmModeDirective := DirectiveIs(L, '{$asmmode intel}');
end;

{ Умовна компіляція: IFDEF, IFNDEF, ELSE, ENDIF.
  Визначеними вважаються лише ті символи, які правдиві для нашої цілі й
  середовища: CPUX86_64, CPU64, ENDIAN_LITTLE (ціль - x86-64 ELF) і UNIX
  (Кісточка працює на Unix, #2216). Будь-який інший символ не визначений -
  так само, як у FPC для символу, якого ніхто не оголошував.
  Гілку, якої не взято, лексер перестрибує: вона не потрапляє в AST, і
  саме цього не вмів робити попередній варіант, де обидві гілки лишались
  у потоці, а ELSE взагалі був забороненою директивою. }

const
  KISTOCHKA_MAX_IF_DEPTH = 16;

function IsConditionalDirective(const L: TLexer): Boolean;
begin
  IsConditionalDirective := DirectiveIs(L, '{$IFDEF ') or DirectiveIs(L, '{$IFNDEF ') or
            DirectiveIs(L, '{$ELSE}') or DirectiveIs(L, '{$ENDIF}');
end;

{ Довжина префікса умовної директиви або 0, якщо це не IFDEF/IFNDEF. }
function ConditionalPrefixLength(const L: TLexer): LongInt;
begin
  if DirectiveIs(L, '{$IFDEF ') then
  begin
    ConditionalPrefixLength := 8;
    Exit;
  end;
  if DirectiveIs(L, '{$IFNDEF ') then
  begin
    ConditionalPrefixLength := 9;
    Exit;
  end;
  ConditionalPrefixLength := 0;
end;

{ Символ визначений, якщо його ім'я стоїть у списку правдивих для цілі. }
function SymbolIsDefined(const L: TLexer; NameStart: LongInt): Boolean;
const
  Known: array[0..3] of PChar =
    ('CPUX86_64', 'CPU64', 'ENDIAN_LITTLE', 'UNIX');
var
  I, J, AfterName, NameLength: LongInt;
begin
  for I := Low(Known) to High(Known) do
  begin
    { Решта Known - властивості підтримуваної ISA/endianness.
      UNIX залежить від вибраної цілі, не від ОС-хоста компілятора. }
    if (I = High(Known)) and not TargetUnix then
      Continue;
    J := 0;
    while (Known[I][J] <> #0) and (NameStart + J < L.SourceLength) and
          (AsciiUpper(L.Source[NameStart + J]) = Known[I][J]) do
      Inc(J);
    if Known[I][J] = #0 then
    begin
      AfterName := NameStart + J;
      while (AfterName < L.SourceLength) and
            IsSpace(L.Source[AfterName]) do
        Inc(AfterName);
      if (AfterName < L.SourceLength) and
         (L.Source[AfterName] = '}') then
         begin
        SymbolIsDefined := True;
        Exit;
         end;
    end;
  end;
  { Символи з -dNAME: ім'я зберігається у верхньому регістрі, джерело
    порівнюється без урахування регістру, як і Known. Після імені -
    пробіли й закривна дужка, як у FPC для IFDEF. }
  for I := 0 to DefineCount - 1 do
  begin
    NameLength := Length(DefineNames[I]);
    J := 0;
    while (J < NameLength) and (NameStart + J < L.SourceLength) and
          (AsciiUpper(L.Source[NameStart + J]) = DefineNames[I][J + 1]) do
      Inc(J);
    if J = NameLength then
    begin
      AfterName := NameStart + J;
      while (AfterName < L.SourceLength) and
            IsSpace(L.Source[AfterName]) do
        Inc(AfterName);
      if (AfterName < L.SourceLength) and
         (L.Source[AfterName] = '}') then
      begin
        SymbolIsDefined := True;
        Exit;
      end;
    end;
  end;
  SymbolIsDefined := False;
end;

procedure ConsumeDirective(var L: TLexer);
begin
  while (L.Offset < L.SourceLength) and (At(L, 0) <> '}') do
    Advance(L);
  if L.Offset < L.SourceLength then
    Advance(L);
end;

{ Директива DEFINE у джерелі: додає символ так само, як -dNAME у CLI.
  Ім'я читаємо до пробілу або закривної дужки; решту директиви з'їдає
  ConsumeDirective. У неактивній гілці IFDEF ця директива не виконується:
  там її пропускає SkipInactiveBranch, як і будь-який коментар. }
procedure HandleDefine(var L: TLexer);
var
  Name: ShortString;
  I, N: LongInt;
  C: Char;
begin
  Name := '';
  I := L.Offset + 9;               { довжина префікса DEFINE з пробілом }
  while (I < L.SourceLength) and not IsSpace(L.Source[I]) and
        (L.Source[I] <> '}') do
  begin
    C := L.Source[I];
    N := Length(Name);
    if N < 63 then
    begin
      Name[N + 1] := C;
      Name[0] := Chr(N + 1);
    end;
    Inc(I);
  end;
  if Length(Name) > 0 then
    LexerAddDefine(Name);
  ConsumeDirective(L);
end;

procedure SkipInactiveString(var L: TLexer);
begin
  Advance(L);                         { opening quote }
  while (L.Error = leNone) and (L.Offset < L.SourceLength) do
  begin
    if At(L, 0) = '''' then
    begin
      if At(L, 1) = '''' then
      begin
        Advance(L);
        Advance(L);                   { doubled quote inside a string }
      end
      else
      begin
        Advance(L);                   { closing quote }
        Exit;
      end;
    end
    else
      Advance(L);
  end;
  SetLexError(L, leUnterminatedCharacter);
end;

procedure SkipInactiveBraceComment(var L: TLexer);
var
  Depth: LongInt;
begin
  Advance(L);
  Depth := 1;
  while (L.Error = leNone) and (L.Offset < L.SourceLength) and
        (Depth > 0) do
  begin
    if At(L, 0) = '{' then
      Inc(Depth)
    else if At(L, 0) = '}' then
      Dec(Depth);
    Advance(L);
  end;
  if Depth <> 0 then
    SetLexError(L, leUnterminatedComment);
end;

procedure SkipInactiveParenComment(var L: TLexer);
var
  Depth: LongInt;
begin
  Advance(L);
  Advance(L);
  Depth := 1;
  while (L.Error = leNone) and (L.Offset < L.SourceLength) and
        (Depth > 0) do
  begin
    if (At(L, 0) = '(') and (At(L, 1) = '*') then
    begin
      Inc(Depth);
      Advance(L);
      Advance(L);
    end
    else if (At(L, 0) = '*') and (At(L, 1) = ')') then
    begin
      Dec(Depth);
      Advance(L);
      Advance(L);
    end
    else
      Advance(L);
  end;
  if Depth <> 0 then
    SetLexError(L, leUnterminatedComment);
end;

procedure SkipInactiveLineComment(var L: TLexer);
begin
  Advance(L);
  Advance(L);
  while (L.Offset < L.SourceLength) and
        (At(L, 0) <> #10) and (At(L, 0) <> #13) do
    Advance(L);
end;

{ The skipped branch is still scanned lexically: strings and comments are
  opaque, so directive-shaped text inside them cannot change nesting. }
procedure SkipInactiveBranch(var L: TLexer; StopAtElse: Boolean);
var
  Depth, Index: LongInt;
  NestedElseSeen: array[0..KISTOCHKA_MAX_IF_DEPTH - 1] of Boolean;
begin
  Depth := 0;
  while (L.Error = leNone) and (L.Offset < L.SourceLength) do
  begin
    if At(L, 0) = '''' then
      SkipInactiveString(L)
    else if (At(L, 0) = '/') and (At(L, 1) = '/') then
      SkipInactiveLineComment(L)
    else if (At(L, 0) = '(') and (At(L, 1) = '*') then
      SkipInactiveParenComment(L)
    else if At(L, 0) = '{' then
    begin
      if (At(L, 1) = '$') and
         (DirectiveIs(L, '{$IFDEF ') or DirectiveIs(L, '{$IFNDEF ')) then
      begin
        if L.IfDepth + Depth >= KISTOCHKA_MAX_IF_DEPTH then
        begin
          SetLexError(L, leCompilerDirective);
          Exit;
        end;
        NestedElseSeen[Depth] := False;
        Inc(Depth);
        ConsumeDirective(L);
      end
      else if (At(L, 1) = '$') and DirectiveIs(L, '{$ENDIF}') then
      begin
        if Depth = 0 then
        begin
          ConsumeDirective(L);
          if L.IfDepth > 0 then
            Dec(L.IfDepth);
          Exit;
        end;
        Dec(Depth);
        ConsumeDirective(L);
      end
      else if (At(L, 1) = '$') and DirectiveIs(L, '{$ELSE}') then
      begin
        if Depth > 0 then
        begin
          Index := Depth - 1;
          if NestedElseSeen[Index] then
            SetLexError(L, leCompilerDirective)
          else
          begin
            NestedElseSeen[Index] := True;
            ConsumeDirective(L);
          end;
        end
        else if StopAtElse and (L.IfDepth > 0) and
                not L.IfElseSeen[L.IfDepth - 1] then
        begin
          ConsumeDirective(L);
          L.IfElseSeen[L.IfDepth - 1] := True;
          L.IfActive[L.IfDepth - 1] := True;
          Exit;
        end
        else
          SetLexError(L, leCompilerDirective);
      end
      else
        SkipInactiveBraceComment(L);
    end
    else
      Advance(L);
  end;
  if L.Error = leNone then
    SetLexError(L, leCompilerDirective);
end;

procedure HandleConditional(var L: TLexer);
var
  PrefixLength: LongInt;
  Defined: Boolean;
begin
  if DirectiveIs(L, '{$ENDIF}') then
  begin
    if L.IfDepth = 0 then
      SetLexError(L, leCompilerDirective)
    else
    begin
      Dec(L.IfDepth);
      ConsumeDirective(L);
    end;
    Exit;
  end;
  if DirectiveIs(L, '{$ELSE}') then
  begin
    if (L.IfDepth = 0) or L.IfElseSeen[L.IfDepth - 1] then
      SetLexError(L, leCompilerDirective)
    else
    begin
      L.IfElseSeen[L.IfDepth - 1] := True;
      if L.IfActive[L.IfDepth - 1] then
      begin
        { Гілку IFDEF уже взято: решта до ENDIF не потрапляє в AST. }
        ConsumeDirective(L);
        SkipInactiveBranch(L, False);
      end
      else
      begin
        ConsumeDirective(L);
        L.IfActive[L.IfDepth - 1] := True;
      end;
    end;
    Exit;
  end;
  PrefixLength := ConditionalPrefixLength(L);
  if PrefixLength = 0 then
  begin
    SetLexError(L, leCompilerDirective);
    Exit;
  end;
  Defined := SymbolIsDefined(L, L.Offset + PrefixLength);
  if DirectiveIs(L, '{$IFNDEF ') then
    Defined := not Defined;
  if L.IfDepth >= KISTOCHKA_MAX_IF_DEPTH then
  begin
    SetLexError(L, leCompilerDirective);
    Exit;
  end;
  L.IfActive[L.IfDepth] := Defined;
  L.IfElseSeen[L.IfDepth] := False;
  Inc(L.IfDepth);
  ConsumeDirective(L);
  if not Defined then
    SkipInactiveBranch(L, True);
end;

{ Клас байта на вході SkipTrivia: 1 - байт може починати пропуск (пробіл,
  табуляція, кінець рядка, слеш рядкового коментаря, фігурна дужка або
  дужка зі зірочкою), 0 - решта. Після майже кожного токена стоїть
  роздільник, який пропуску не починає, і раніше він проходив усю
  драбинку з п'яти порівнянь, щоб дійти до Exit. Тепер це одна перевірка
  за таблицею. Набір байтів той самий, що й у гілках нижче, тож
  поведінка не змінюється: байт із 0 і раніше доходив до Exit без
  жодної побічної дії. }
const
  TriviaStartByte: array[0..255] of Byte = (
      0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 0, 0, 1, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
      1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1,
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
  );

{ SkipTrivia кличеться рівно раз на токен, і FPC 3.2.2 не вбудовує його
  сам: у згенерованому asm на кожен токен припадав call, пролог і епілог.
  Гарячий шлях тіла короткий - один At і один IsSpace, - тож hint inline
  знімає цей виклик. Поведінка та сама: це той самий код, лише без call;
  жодна перевірка, гілка чи межа не змінилися. }
procedure SkipTrivia(var L: TLexer); inline;
var
  Depth: LongInt;
  C: Char;
  Fast: LongInt;
  Src: PChar;
  Len: LongInt;
  Col: LongInt;
  LineDelta: LongInt;
begin
  { Покажчик джерела й довжину читаємо з запису TLexer один раз, до циклу.
    Обидва поля в цьому циклі не змінюються: L.Source і L.SourceLength
    пишуться лише в LexerInit, а Advance, SetLexError, HandleConditional,
    ConsumeDirective і SkipInactiveBranch чіпають тільки Offset/Line/Column,
    Error і стан умовної компіляції. Доти ці два читання припадали на кожну
    ітерацію, тобто на кожен токен двічі: цикл робить щонайменше дві
    ітерації - перша знімає пробіл, друга виходить із циклу.
    Умова циклу читає ту саму довжину з локальної Len, а не з запису.
    Поведінка та сама: Src і Len - ті самі значення, лише взяті раніше.
    Прапорець KeepSkipping прибрано: гілка else нижче виставляла його в
    False, і та сама ітерація одразу перевіряла умову циклу, щоб вийти.
    Тепер там Exit: у цій гілці ні L.Error, ні L.Offset не змінюються, тож
    перші дві умови циклу там істинні, а третя була щойно хибною - вихід
    той самий, лише без трьох перевірок умови на кожному токені. }
  Src := L.Source;
  Len := L.SourceLength;
  while (L.Error = leNone) and (L.Offset < Len) do
  begin
    { Байт під курсором читаємо один раз на ітерацію. Раніше тут стояло
      три окремі At(L, 0): у IsSpace, у перевірці подвійного слеша і в
      перевірці фігурної дужки, тобто на кожен токен припадало до трьох
      зайвих перевірок меж і завантажень того самого байта. At не має
      побічних ефектів і до Advance не змінюється, тож локаль дає той
      самий результат.
      Саму межу тут уже перевірила умова циклу (Offset < SourceLength), а
      Source = nil при Error = leNone і SourceLength > 0 неможливий:
      LexerInit ставить тоді leInvalidSource, і LexerNext до SkipTrivia не
      доходить. Тож At(L, 0) у цій точці - це та сама перевірка, що вже
      пройдена, лише з трьома setcc і двома or на кожен токен; пряме
      читання байта за тим самим індексом дає те саме значення. }
    C := Src[L.Offset];
    if TriviaStartByte[Ord(C)] = 0 then
      Exit;
    { Відступ і пробіли між лексемами перестрибуємо одним проходом. На
      пробілі й табуляції Advance робить рівно "+1 до зсуву, +1 до
      стовпця" (ні #10, ні #13 у цій гілці немає), тож серія з n таких
      байтів - це одне додавання замість n викликів Advance з його
      перевірками Source, межі й трьох порівнянь на байт. Скільки саме
      пробілів іде підряд, видно лише з джерела: у корпусі kernel/src
      відступ на початку рядка - це 2-8 байтів на кожен рядок.
      Порожній цикл лишає поведінку без змін: якщо C не пробіл і не
      табуляція, ми сюди не заходимо, а #10 і #13 далі йдуть у Advance,
      як і раніше. C <> #0 тут означає L.Source <> nil, бо At повертає #0
      саме тоді, коли Source порожній. }
    if (C = ' ') or (C = #9) then
    begin
      Fast := L.Offset;
      { Покажчик і довжину беремо в локальні до циклу: у тілі немає
        викликів, які могли б змінити L, тож повторне читання
        L.Source/L.SourceLength з запису на кожен пробіл нічого не давало. }
      while (Fast < Len) and
        ((Src[Fast] = ' ') or (Src[Fast] = #9)) do
        Inc(Fast);
      L.Column := L.Column + (Fast - L.Offset);
      L.Offset := Fast;
    end
    { Сюди доходить лише C, що не пробіл і не табуляція: обидва вже взяв
      попередній прохід вище. Тому IsSpace(C) тут тотожне (C = #10) or
      (C = #13) - два порівняння замість чотирьох. }
    else if (C = #10) or (C = #13) then
    begin
      { Кінець рядка і відступ за ним - одним проходом. Раніше #10 і #13
        йшли через Advance (перевірка Source, перевірка межі, читання байта,
        порівняння з #10 і #13, оновлення Line/Column), а відступ після них
        - ще однією ітерацією цього самого циклу з тими самими чотирма
        порівняннями. У корпусі kernel/src це 14 505 кінців рядка. Тепер
        байти читаються прямо з Src, а Line і Column рахуються в Col і
        LineDelta та пишуться в запис один раз у кінці - рівно ті значення,
        які дав би Advance на кожному з цих байтів:
          ' ' і #9 - Column + 1;
          #10      - Line + 1 і Column := 1;
          #13      - Column := 1, а Line + 1 лише тоді, коли наступний байт
                     не #10 (At(L, 0) <> #10 у Advance).
        Цикл спиняється на першому байті, що не є кінцем рядка, пробілом чи
        табуляцією; далі йде та сама гілка, що й раніше. }
      Fast := L.Offset;
      Col := L.Column;
      LineDelta := 0;
      while Fast < Len do
      begin
        C := Src[Fast];
        if C = #10 then
        begin
          Inc(LineDelta);
          Col := 1;
          Inc(Fast);
        end
        else if C = #13 then
        begin
          if not ((Fast + 1 < Len) and (Src[Fast + 1] = #10)) then
            Inc(LineDelta);
          Col := 1;
          Inc(Fast);
        end
        else if (C = ' ') or (C = #9) then
        begin
          Inc(Col);
          Inc(Fast);
        end
        else
          Break;
      end;
      L.Line := L.Line + LineDelta;
      L.Column := Col;
      L.Offset := Fast;
    end
    else if (C = '/') and (At(L, 1) = '/') then
    begin
      Advance(L);
      Advance(L);
      while (L.Offset < L.SourceLength) and
        (At(L, 0) <> #10) and (At(L, 0) <> #13) do
        Advance(L);
    end
    else if C = '{' then
    begin
      if (At(L, 1) = '$') and DirectiveIs(L, '{$DEFINE ') then
        HandleDefine(L)
      else if (At(L, 1) = '$') and IsConditionalDirective(L) then
        HandleConditional(L)
      else if (At(L, 1) = '$') and not IsSupportedDirective(L) then
        SetLexError(L, leCompilerDirective)
      else
      begin
        { Усі директиви нижче починаються з фігурної дужки й знака $,
          тож для звичайного коментаря (другий байт не $) жодна з них
          збігтися не може. Раніше цей ланцюжок DirectiveIs виконувався
          на кожен фігурний коментар корпусу: кожен виклик збігався на
          відкривній дужці, а відсіювався аж на другому байті - ціною
          At з трьома перевірками й AsciiUpper на байт. Тепер перевірка
          другого байта стоїть один раз. Для директив гілка та сама, що
          й була: жодне слово, жоден порядок перевірок і жоден стан L не
          змінилися. }
        if At(L, 1) = '$' then
        begin
          if DirectiveIs(L, '{$mode fpc}') then
            L.FpcMode := True
          else if DirectiveIs(L, '{$mode objfpc}') then
            L.FpcMode := False;
          if DirectiveIs(L, '{$Z1}') then
            L.EnumSizeOne := True;
          { Стеля вирівнювання полів запису. 8 і DEFAULT - природне
            вирівнювання, яким Кісточка й так розкладає записи (PackRecords
            = 0); 1/2/4 обмежують вирівнювання поля цією стелею. }
          if DirectiveIs(L, '{$PACKRECORDS 1}') then
            L.PackRecords := 1
          else if DirectiveIs(L, '{$PACKRECORDS 2}') then
            L.PackRecords := 2
          else if DirectiveIs(L, '{$PACKRECORDS 4}') then
            L.PackRecords := 4
          else if DirectiveIs(L, '{$PACKRECORDS 8}') or
            DirectiveIs(L, '{$PACKRECORDS DEFAULT}') then
            L.PackRecords := 0;
          if IsIntelAsmModeDirective(L) then
          begin
            L.AsmModeIntel := True;
            L.AsmModeAtt := False;
          end
          else if DirectiveIs(L, '{$asmmode att}') then
          begin
            L.AsmModeIntel := False;
            L.AsmModeAtt := True;
          end;
        end;
        Advance(L);
        { Як у FPC, фігурні коментарі можуть містити вкладені рівні. }
        Depth := 1;
        while (L.Offset < L.SourceLength) and (Depth > 0) do
        begin
          { Байт тіла коментаря читаємо один раз, як і байт на вході
            SkipTrivia. Раніше тут стояло два At(L, 0) на кожен байт: перший
            у перевірці '⟨', другий у перевірці '⟩' — тобто на кожен байт
            коментаря припадала зайва перевірка меж і зайве завантаження
            того самого байта. At не має побічних ефектів і до Advance не
            змінюється, тож локаль дає той самий результат. }
          { Звичайні байти коментаря перестрибуємо одним проходом: для них
            Advance робить рівно "+1 до зсуву, +1 до стовпця", тож пачка з
            n таких байтів - це одне додавання. Дужки й кінці рядків
            лишаються на Advance, бо вони змінюють глибину або рядок. }
          { Тіло коментаря - найдовша серія байтів у корпусі: у kernel/src на
            фігурні коментарі припадає 103 КБ із 378 КБ (27 %). Кожен байт
            цієї серії раніше коштував чотири порівняння з гілками
            (відкривна фігурна дужка, закривна фігурна дужка, #10, #13) і
            двох завантажень з запису TLexer
            (L.Source, L.SourceLength). Тепер це одна перевірка належності
            множині (FPC кладе таку множину в 32-байтову бітову карту й
            робить bt) і ті самі Src/Len, уже винесені в локальні на вході
            в SkipTrivia. Набір зупиняльних байтів той самий, тож цикл
            зупиняється рівно на тому самому байті; Src і Len між входом у
            SkipTrivia і цим місцем не змінюються (Advance, SetLexError і
            DirectiveIs чіпають лише Offset/Line/Column/Error). }
          Fast := L.Offset;
          if Src <> nil then
            while (Fast < Len) and not (Src[Fast] in ['{', '}', #10, #13]) do
              Inc(Fast);
          if Fast <> L.Offset then
          begin
            L.Column := L.Column + (Fast - L.Offset);
            L.Offset := Fast;
          end;
          if L.Offset >= L.SourceLength then
            Break;
          C := At(L, 0);
          if C = '{' then
            Depth := Depth + 1
          else if C = '}' then
            Depth := Depth - 1;
          Advance(L);
        end;
        if Depth <> 0 then
          SetLexError(L, leUnterminatedComment);
      end;
    end
    else if (C = '(') and (At(L, 1) = '*') then
    begin
      { Pascal compiler directives also use the ⟨*$...*⟩ comment form. }
      if At(L, 2) = '$' then
        SetLexError(L, leCompilerDirective)
      else
      begin
        Advance(L);
        Advance(L);
        Depth := 1;
        while (L.Offset < L.SourceLength) and (Depth > 0) do
        begin
          if (At(L, 0) = '(') and (At(L, 1) = '*') then
          begin
            Depth := Depth + 1;
            Advance(L);
            Advance(L);
          end
          else if (At(L, 0) = '*') and (At(L, 1) = ')') then
          begin
            Depth := Depth - 1;
            Advance(L);
            Advance(L);
          end
          else
            Advance(L);
        end;
        if Depth <> 0 then
          SetLexError(L, leUnterminatedComment);
      end;
    end
    else
      Exit;
  end;
end;

{ WordIsAt кличеться з KeywordKind на кожен ідентифікатор до семи разів
  (55 847 викликів на прохід корпусу kernel/src, 29 файлів), а FPC 3.2.2 не
  вбудовує його сам: на кожен виклик припадали call, пролог, епілог і
  повернення Boolean. Тіло коротке - перевірка довжини, дві перші літери й
  цикл, - тож hint inline знімає саме виклик. Поведінка та сама: це той самий
  код у тому самому порядку; жодна перевірка, гілка чи межа не змінилися. }
function WordIsAt(const L: TLexer; StartAt, WordLength: LongInt;
  ExpectedLength: LongInt; Spelling: PChar): Boolean; inline;
var
  I: LongInt;
  A, B: Char;
begin
  WordIsAt := False;
  { Порівняння довжин стоїть першим навмисно: KeywordKind кличе WordIsAt до
    семи разів на один ідентифікатор, і майже всі ці виклики відсіюються саме
    довжиною. Доти кожен такий виклик спершу платив за чотири перевірки
    (Source = nil, WordLength <= 0, Spelling = nil, ExpectedLength <= 0).
    Усі перевірки чисті й не мають побічних ефектів, а в кожному разі функція
    повертає False, тож порядок на результат не впливає. }
  if WordLength <> ExpectedLength then
    Exit;
  if (L.Source = nil) or (WordLength <= 0) or (Spelling = nil) or
     (ExpectedLength <= 0) then
    Exit;
  { Швидка відмова за першою літерою. KeywordKind перебирає близько 80
    варіантів на кожен ідентифікатор; без цієї перевірки кожен із них
    спершу сканує Spelling до #0, щоб дізнатися довжину. Збіг першої літери
    лишає повний шлях лише для ~1/26 кандидатів. }
  { Довжина перевіряється першою: це одне порівняння цілих без жодного
    завантаження з пам'яті, тож більшість кандидатів відсіюється ще до
    того, як прочитано першу літеру. Порівняння першої літери лишилося:
    воно теж відсіює кандидата, але після дешевшої перевірки. }
  { Довжину літерала передає виклик: раніше вона рахувалася циклом до #0
    на кожен із 80 кандидатів KeywordKind, тобто на кожен ідентифікатор
    файла. Стала з місця виклику не може розійтися з літералом. }
  { Регістр ASCII-літери знімаємо одним `or 32` замість двох порівнянь і
    гілки на кожну літеру. Для очікуваного символу це те саме відображення:
    у Spelling стоять лише малі літери й цифри (усі 80 літералів
    KeywordKind), а джерельний байт - літера, цифра чи підкреслення. Для
    'A'..'Z' X or 32 дає рівно X + 32, для 'a'..'z' і '0'..'9' лишає X, а
    '_' (95) перетворює на 127 - жодне з цих значень не збігається з
    очікуваною малою літерою чи цифрою, як і 95 раніше. Байт зі старшим
    бітом (частина UTF-8 у ідентифікаторі) теж не потрапляє в діапазон
    очікуваних символів. Порівняння лишаються тими самими й у тому самому
    порядку. }
  A := Chr(Ord(L.Source[StartAt]) or 32);
  B := Chr(Ord(Spelling[0]) or 32);
  if A <> B then
    Exit;
  for I := 1 to WordLength - 1 do
  begin
    A := Chr(Ord(L.Source[StartAt + I]) or 32);
    B := Chr(Ord(Spelling[I]) or 32);
    if A <> B then
      Exit;
  end;
  WordIsAt := True;
end;

{ out - модифікатор параметра лише після ( чи ; і перед іменем, за яким іде
  , : ) або ; . В усіх інших місцях це звичайне ім'я, як у FPC. }
function OutIsModifier(const L: TLexer; StartAt: LongInt): Boolean;
var
  I: LongInt;

  function NameByte: Boolean;
  begin
    NameByte := (I < L.SourceLength) and
      ((L.Source[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) or
       (Ord(L.Source[I]) >= 128));
  end;

begin
  OutIsModifier := False;
  if L.FpcMode then
    Exit;
  I := StartAt - 1;
  while (I >= 0) and (L.Source[I] <= ' ') do
    Dec(I);
  if (I < 0) or not (L.Source[I] in ['(', ';']) then
    Exit;
  I := StartAt + 3;
  while (I < L.SourceLength) and (L.Source[I] <= ' ') do
    Inc(I);
  if not NameByte then
    Exit;
  while NameByte do
    Inc(I);
  while (I < L.SourceLength) and (L.Source[I] <= ' ') do
    Inc(I);
  OutIsModifier := (I < L.SourceLength) and (L.Source[I] in [',', ':', ')', ';']);
end;

const
  { Маска довжин ключових слів на першу літеру: біт (довжина - 1).
    KeywordKind кличеться на кожен ідентифікатор (37 023 на прохід
    kernel/src). Ланцюжок `case First of` -> `case WordLength of` - це два
    непрямі переходи таблиці, а ідентифікатор, у якого пари (перша літера,
    довжина) немає серед ключових слів, відсіюється лише після них.
    Маска перевіряє цю пару одним прямим тестом і повертає tkIdentifier без
    обох стрибків. Набір пар знято з гілок case нижче: для кожної пари, яку
    маска пропустила, виконується той самий case, а для решти він і раніше
    давав tkIdentifier. Довжини поза 1..16 (ключові слова - 2..14) і перша
    літера поза a..x і раніше не збігалися ні з однією гілкою.
    Індекс масиву 0..23, а не 'a'..'x': типову сталу з діапазоном-Char
    Кісточка сама не кодує (ceUnsupported), тож маска мусіла лишитися
    в її підмножині - інакше самозбірка Кісточки падає на цьому рядку. }
  KeywordLengthMask: array[0..23] of Word = (
    (1 shl 2) or (1 shl 4) or (1 shl 9),
    (1 shl 3) or (1 shl 4) or (1 shl 6),
    (1 shl 3) or (1 shl 4) or (1 shl 10),
    (1 shl 1) or (1 shl 2) or (1 shl 5) or (1 shl 6) or (1 shl 9),
    (1 shl 2) or (1 shl 3) or (1 shl 5),
    (1 shl 2) or (1 shl 4) or (1 shl 6) or (1 shl 7),
    (1 shl 6),
    (1 shl 5) or (1 shl 6),
    (1 shl 1) or (1 shl 4) or (1 shl 8) or (1 shl 13),
    0,
    0,
    (1 shl 6) or (1 shl 7),
    (1 shl 2),
    (1 shl 2),
    (1 shl 1) or (1 shl 2) or (1 shl 5) or (1 shl 7),
    (1 shl 5) or (1 shl 6) or (1 shl 7) or (1 shl 8),
    (1 shl 4),
    (1 shl 4) or (1 shl 5),
    (1 shl 2) or (1 shl 5) or (1 shl 6) or (1 shl 7) or (1 shl 9),
    (1 shl 1) or (1 shl 2) or (1 shl 3),
    (1 shl 3) or (1 shl 4) or (1 shl 9) or (1 shl 12),
    (1 shl 2) or (1 shl 6),
    (1 shl 3) or (1 shl 4) or (1 shl 9),
    (1 shl 2)
  );

function KeywordKind(const L: TLexer; StartAt, WordLength: LongInt): TTokenKind;
var
  First: Char;
  Mask: Word;
begin
  KeywordKind := tkIdentifier;
  First := L.Source[StartAt];
  if (First >= 'A') and (First <= 'Z') then
    First := Chr(Ord(First) + 32);
  if (First < 'a') or (First > 'x') then
    Exit;
  if (WordLength < 1) or (WordLength > 16) then
    Exit;
  Mask := KeywordLengthMask[Ord(First) - Ord('a')];
  if (Mask and (Word(1) shl (WordLength - 1))) = 0 then
    Exit;
  { Розгалуження за першою літерою: ланцюжок із 80 WordIsAt викликався на
    кожен ідентифікатор цілком, і сама лише відмова за першою літерою
    коштувала близько 210 мкс на файл корпусу. Друге розгалуження - за
    довжиною слова: раніше в межах однієї літери перебиралися ВСІ її слова,
    і кожен кандидат іншої довжини відсіювався вже всередині WordIsAt, тобто
    ціною виклику й чотирьох перевірок. Тепер довжина вибирає гілку одним
    переходом таблиці, і до порівняння літер доходять лише кандидати тієї
    самої довжини. Набір слів, їхні типи й порядок усередині однакової
    довжини ті самі: 80 кандидатів звірено побітово з попередньою версією. }
  case First of
    'a':
      case WordLength of
        3: if WordIsAt(L, StartAt, WordLength, 3, 'asm') then KeywordKind := tkAsm
          else if WordIsAt(L, StartAt, WordLength, 3, 'and') then KeywordKind := tkAnd;
        5: if WordIsAt(L, StartAt, WordLength, 5, 'array') then KeywordKind := tkArray;
        10: if WordIsAt(L, StartAt, WordLength, 10, 'ansistring') then KeywordKind := tkStringType;
      end;
    'b':
      case WordLength of
        4: if WordIsAt(L, StartAt, WordLength, 4, 'byte') then KeywordKind := tkByte;
        5: if WordIsAt(L, StartAt, WordLength, 5, 'begin') then KeywordKind := tkBegin;
        7: if WordIsAt(L, StartAt, WordLength, 7, 'boolean') then KeywordKind := tkBoolean;
      end;
    'c':
      case WordLength of
        4: if WordIsAt(L, StartAt, WordLength, 4, 'case') then KeywordKind := tkCase
          else if WordIsAt(L, StartAt, WordLength, 4, 'char') then KeywordKind := tkChar;
        5: if WordIsAt(L, StartAt, WordLength, 5, 'const') then KeywordKind := tkConst
          else if WordIsAt(L, StartAt, WordLength, 5, 'class') then KeywordKind := tkForbidden;
        11: if WordIsAt(L, StartAt, WordLength, 11, 'constructor') then KeywordKind := tkForbidden;
      end;
    'd':
      case WordLength of
        2: if WordIsAt(L, StartAt, WordLength, 2, 'do') then KeywordKind := tkDo;
        3: if WordIsAt(L, StartAt, WordLength, 3, 'div') then KeywordKind := tkDiv;
        6: if WordIsAt(L, StartAt, WordLength, 6, 'downto') then KeywordKind := tkDownto;
        7: if WordIsAt(L, StartAt, WordLength, 7, 'dynamic') then KeywordKind := tkForbidden
          else if WordIsAt(L, StartAt, WordLength, 7, 'dispose') then KeywordKind := tkForbidden;
        10: if WordIsAt(L, StartAt, WordLength, 10, 'destructor') then KeywordKind := tkForbidden;
      end;
    'e':
      case WordLength of
        3: if WordIsAt(L, StartAt, WordLength, 3, 'end') then KeywordKind := tkEnd;
        4: if WordIsAt(L, StartAt, WordLength, 4, 'else') then KeywordKind := tkElse;
        6: if WordIsAt(L, StartAt, WordLength, 6, 'except') then KeywordKind := tkForbidden;
      end;
    'f':
      case WordLength of
        3: if WordIsAt(L, StartAt, WordLength, 3, 'for') then KeywordKind := tkFor;
        5: if WordIsAt(L, StartAt, WordLength, 5, 'false') then KeywordKind := tkFalse;
        7: if WordIsAt(L, StartAt, WordLength, 7, 'finally') then KeywordKind := tkFinally;
        8: if WordIsAt(L, StartAt, WordLength, 8, 'function') then KeywordKind := tkFunction;
      end;
    'g': if WordIsAt(L, StartAt, WordLength, 7, 'generic') then KeywordKind := tkForbidden;
    'h':
      case WordLength of
        6: if WordIsAt(L, StartAt, WordLength, 6, 'helper') then KeywordKind := tkForbidden;
        7: if WordIsAt(L, StartAt, WordLength, 7, 'helpers') then KeywordKind := tkForbidden;
      end;
    'i':
      case WordLength of
        2: if WordIsAt(L, StartAt, WordLength, 2, 'if') then KeywordKind := tkIf
          else if WordIsAt(L, StartAt, WordLength, 2, 'in') then KeywordKind := tkIn;
        5: if WordIsAt(L, StartAt, WordLength, 5, 'int64') then KeywordKind := tkInt64;
        9: if WordIsAt(L, StartAt, WordLength, 9, 'interface') then KeywordKind := tkInterface;
        14: if WordIsAt(L, StartAt, WordLength, 14, 'implementation') then KeywordKind := tkImplementation;
      end;
    'l':
      case WordLength of
        7: if WordIsAt(L, StartAt, WordLength, 7, 'longint') then KeywordKind := tkLongInt;
        8: if WordIsAt(L, StartAt, WordLength, 8, 'longword') then KeywordKind := tkLongWord;
      end;
    'm': if WordIsAt(L, StartAt, WordLength, 3, 'mod') then KeywordKind := tkMod;
    'n':
      case WordLength of
        3: if WordIsAt(L, StartAt, WordLength, 3, 'not') then KeywordKind := tkNot
          else if WordIsAt(L, StartAt, WordLength, 3, 'nil') then KeywordKind := tkNil
          else if WordIsAt(L, StartAt, WordLength, 3, 'new') then KeywordKind := tkForbidden;
      end;
    'o':
      case WordLength of
        2: if WordIsAt(L, StartAt, WordLength, 2, 'of') then KeywordKind := tkOf
          else if WordIsAt(L, StartAt, WordLength, 2, 'or') then KeywordKind := tkOr;
        3: if WordIsAt(L, StartAt, WordLength, 3, 'out') then
        begin
          if OutIsModifier(L, StartAt) then KeywordKind := tkOut;
        end;
        6: if WordIsAt(L, StartAt, WordLength, 6, 'object') then KeywordKind := tkForbidden;
        8: if WordIsAt(L, StartAt, WordLength, 8, 'overload') then KeywordKind := tkForbidden
          else if WordIsAt(L, StartAt, WordLength, 8, 'override') then KeywordKind := tkForbidden
          else if WordIsAt(L, StartAt, WordLength, 8, 'operator') then KeywordKind := tkForbidden;
      end;
    'p':
      case WordLength of
        6: if WordIsAt(L, StartAt, WordLength, 6, 'packed') then KeywordKind := tkPacked
          else if WordIsAt(L, StartAt, WordLength, 6, 'ptrint') then KeywordKind := tkInt64;
        7: if WordIsAt(L, StartAt, WordLength, 7, 'program') then KeywordKind := tkProgram
          else if WordIsAt(L, StartAt, WordLength, 7, 'pointer') then KeywordKind := tkPointer
          else if WordIsAt(L, StartAt, WordLength, 7, 'ptruint') then KeywordKind := tkPtrUInt;
        9: if WordIsAt(L, StartAt, WordLength, 9, 'procedure') then KeywordKind := tkProcedure;
      end;
    'q': if WordIsAt(L, StartAt, WordLength, 5, 'qword') then KeywordKind := tkQWord;
    'r':
      case WordLength of
        5: if WordIsAt(L, StartAt, WordLength, 5, 'raise') then KeywordKind := tkForbidden;
        6: if WordIsAt(L, StartAt, WordLength, 6, 'repeat') then KeywordKind := tkRepeat
          else if WordIsAt(L, StartAt, WordLength, 6, 'record') then KeywordKind := tkRecord;
      end;
    's':
      case WordLength of
        3: if WordIsAt(L, StartAt, WordLength, 3, 'set') then KeywordKind := tkSet
          else if WordIsAt(L, StartAt, WordLength, 3, 'shl') then KeywordKind := tkShl
          else if WordIsAt(L, StartAt, WordLength, 3, 'shr') then KeywordKind := tkShr;
        6: if WordIsAt(L, StartAt, WordLength, 6, 'string') then KeywordKind := tkStringType;
        7: if WordIsAt(L, StartAt, WordLength, 7, 'sizeint') then KeywordKind := tkInt64;
        8: if WordIsAt(L, StartAt, WordLength, 8, 'sizeuint') then KeywordKind := tkPtrUInt;
        10: if WordIsAt(L, StartAt, WordLength, 10, 'specialize') then KeywordKind := tkForbidden;
      end;
    't':
      case WordLength of
        2: if WordIsAt(L, StartAt, WordLength, 2, 'to') then KeywordKind := tkTo;
        3: if WordIsAt(L, StartAt, WordLength, 3, 'try') then KeywordKind := tkTry;
        4: if WordIsAt(L, StartAt, WordLength, 4, 'type') then KeywordKind := tkType
          else if WordIsAt(L, StartAt, WordLength, 4, 'then') then KeywordKind := tkThen
          else if WordIsAt(L, StartAt, WordLength, 4, 'true') then KeywordKind := tkTrue;
      end;
    'u':
      case WordLength of
        4: if WordIsAt(L, StartAt, WordLength, 4, 'unit') then KeywordKind := tkUnit
          else if WordIsAt(L, StartAt, WordLength, 4, 'uses') then KeywordKind := tkUses;
        5: if WordIsAt(L, StartAt, WordLength, 5, 'until') then KeywordKind := tkUntil;
        10: if WordIsAt(L, StartAt, WordLength, 10, 'utf8string') then KeywordKind := tkStringType;
        13: if WordIsAt(L, StartAt, WordLength, 13, 'unicodestring') then KeywordKind := tkStringType;
      end;
    'v':
      case WordLength of
        3: if WordIsAt(L, StartAt, WordLength, 3, 'var') then KeywordKind := tkVar;
        7: if WordIsAt(L, StartAt, WordLength, 7, 'virtual') then KeywordKind := tkForbidden
          else if WordIsAt(L, StartAt, WordLength, 7, 'variant') then KeywordKind := tkForbidden;
      end;
    'w':
      case WordLength of
        4: if WordIsAt(L, StartAt, WordLength, 4, 'word') then KeywordKind := tkWord;
        5: if WordIsAt(L, StartAt, WordLength, 5, 'while') then KeywordKind := tkWhile;
        10: if WordIsAt(L, StartAt, WordLength, 10, 'widestring') then KeywordKind := tkForbidden;
      end;
    'x': if WordIsAt(L, StartAt, WordLength, 3, 'xor') then KeywordKind := tkXor;
  end;
end;

{ MakeToken кличеться рівно раз на лексему, і FPC 3.2.2 не вбудовує його
  сам: у згенерованому asm на кожну лексему припадав call, пролог, епілог і
  повернення 32-байтового запису через прихований покажчик. Hint inline
  знімає цей виклик. Поведінка та сама: ті самі шість полів у тому самому
  порядку, жодна перевірка не змінилася. Міряно лексером на корпусі
  kernel/src (29 файлів, 800 проходів у процесі): лексер -1,4 %, розбір
  разом із лексером -0,8 %. CORPUS_BENCH це не розрізняє - там шум ширший. }
procedure MakeToken(const L: TLexer; Kind: TTokenKind;
  StartAt, StartLine, StartColumn: LongInt; var T: TToken); inline;
begin
  T.Kind := Kind;
  T.Offset := StartAt;
  T.Length := L.Offset - StartAt;
  T.Line := StartLine;
  T.Column := StartColumn;
  T.NumberValue := 0;
end;

{ Тіло AT&T-блока лексеми Pascal не описують (%rax, $0x200, .Lмітка): його
  читає kistochka_att. Тут лише доходимо до слова end, не з'їдаючи його. }
procedure SkipAttBody(var L: TLexer);
var
  C, Before: Char;
  Depth: LongInt;
begin
  Before := ' ';
  while L.Offset < L.SourceLength do
  begin
    C := At(L, 0);
    if C = '{' then
    begin
      Depth := 0;
      repeat
        if At(L, 0) = '{' then Depth := Depth + 1;
        if At(L, 0) = '}' then Depth := Depth - 1;
        Advance(L);
      until (Depth = 0) or (L.Offset >= L.SourceLength);
      Before := ' ';
    end
    else if (C = '/') and (At(L, 1) = '/') then
    begin
      while (L.Offset < L.SourceLength) and (At(L, 0) <> #10) do
        Advance(L);
      Before := ' ';
    end
    else
    begin
      if ((C = 'e') or (C = 'E')) and ((At(L, 1) = 'n') or (At(L, 1) = 'N')) and
         ((At(L, 2) = 'd') or (At(L, 2) = 'D')) and
         not IsIdentifierPart(At(L, 3)) and not IsIdentifierPart(Before) and
         (Before <> '.') and (Before <> '%') then
        Exit;
      Before := C;
      Advance(L);
    end;
  end;
end;

procedure ReadIdentifier(var L: TLexer; var T: TToken);
var
  StartAt, StartLine, StartColumn, Off, Len: LongInt;
  Src: PChar;
begin
  StartAt := L.Offset;
  StartLine := L.Line;
  StartColumn := L.Column;
  { Тіло ідентифікатора - лише літери, цифри й підкреслення, а серед них
    немає #10 і #13. Тому Advance на такому символі робить рівно "+1 до
    зсуву, +1 до стовпця", і прямий крок тут нічого не змінює.
    Натомість зникає другий At і друга перевірка меж на кожен символ:
    цей цикл - найгарячіше місце лексера (18,5 % часу розбору за gprof).
    Межі перевіряє умова циклу, а Source = nil дає порожній цикл - так
    само, як At повертав #0 і IsIdentifierPart його не приймала.
    Покажчик, зсув і довжину беремо в локальні перед циклом: у тілі циклу
    немає викликів, які могли б змінити L, тож повторне читання
    L.Source/L.Offset/L.SourceLength з запису на кожен байт нічого не
    давало. Стовпець додаємо одним додаванням у кінці: у тілі
    ідентифікатора немає #10 і #13, тож Advance додав би рівно стільки
    одиниць, скільки байтів проковтнув цикл. }
  if L.Source <> nil then
  begin
    Src := L.Source;
    Off := L.Offset;
    Len := L.SourceLength;
    while (Off < Len) and IsIdentifierPart(Src[Off]) do
      Off := Off + 1;
    L.Column := L.Column + (Off - L.Offset);
    L.Offset := Off;
  end;
  MakeToken(L, KeywordKind(L, StartAt, L.Offset - StartAt),
    StartAt, StartLine, StartColumn, T);
  if (T.Kind = tkAsm) and not L.AsmModeIntel then
  begin
    if L.AsmModeAtt then
      SkipAttBody(L)
    else
      T.Kind := tkForbidden;
  end;
end;

procedure ReadInteger(var L: TLexer; var T: TToken);
var
  StartAt, StartLine, StartColumn, Base, Digit, Probe: LongInt;
  Value, Limit, Rest: QWord;
  C: Char;
  HasDigit, KeepReading: Boolean;
  Src: PChar;
  Off, Len: LongInt;
begin
  StartAt := L.Offset;
  StartLine := L.Line;
  StartColumn := L.Column;
  Base := 10;
  if At(L, 0) = '$' then
  begin
    Base := 16;
    Advance(L);
  end
  else if At(L, 0) = '&' then
  begin
    { Вісімковий літерал: &755 - це 493. Саме ним kistochka.lpr
      ставить права на образ, і через нього саморозбір упирався
      в рядок 527. }
    Base := 8;
    Advance(L);
  end
  else
  begin
    { Free Pascal also accepts hexadecimal literals with an H suffix, e.g. 70h. }
    { Цифри шістнадцяткового префікса читаємо з джерела напряму, як
      ReadIdentifier читає тіло ідентифікатора. At на кожен байт перевіряв
      ще й Source = nil, зсув < 0 та межу - для Probe >= 0 зсув < 0
      неможливий, а Source = nil сталий для всього літерала, тож цю
      перевірку винесено за цикл. Покажчик, зсув і довжину беремо в
      локальні: у тілі циклу немає викликів, які могли б змінити L, і
      повторне читання L.Source/L.Offset/L.SourceLength з пам'яті на кожен
      байт нічого не давало. Межі перевіряє умова циклу, а IsHexDigit(#0)
      хибний - рівно як At повертав #0 за кінцем джерела й на nil.
      Порівняння з 'h' лишилося на At: воно читає вже інший байт, і саме
      тому Probe лишається зсувом від L.Offset. }
    Src := L.Source;
    Probe := 0;
    if Src <> nil then
    begin
      Off := L.Offset;
      Len := L.SourceLength;
      while (Off < Len) and IsHexDigit(Src[Off]) do
      begin
        Inc(Off);
        Inc(Probe);
      end;
    end;
    if (At(L, Probe) = 'h') or (At(L, Probe) = 'H') then
      Base := 16;
  end;

  Value := 0;
  HasDigit := False;
  KeepReading := True;
  { Поріг переповнення рахуємо один раз на літерал, а не на кожну цифру.
    Умова Value > (Макс - Digit) div Base - це 64-бітне ділення, а Base
    у циклі стала, тож ділення на кожну цифру літерала було однаковою
    роботою з тим самим дільником. Замість нього - частка й остача від
    Макс div Base: Макс = Limit * Base + Rest, 0 <= Rest < Base, тому
    (Макс - Digit) div Base дорівнює Limit, коли Digit <= Rest, і Limit - 1
    інакше. Отже Value > (Макс - Digit) div Base тотожне Value > Limit або
    (Value = Limit і Digit > Rest). Порядок перевірок, код помилки й
    значення Value у кожному разі ті самі. }
  Limit := QWord($FFFFFFFFFFFFFFFF) div QWord(Base);
  Rest := QWord($FFFFFFFFFFFFFFFF) - Limit * QWord(Base);
  while (L.Offset < L.SourceLength) and KeepReading and
    (L.Error = leNone) do
  begin
    C := At(L, 0);
    if Base = 10 then
    begin
      if IsDigit(C) then
        Digit := Ord(C) - Ord('0')
      else
        KeepReading := False;
    end
    else
    begin
      if IsHexDigit(C) then
      begin
        Digit := HexValue(C);
        { У вісімковій базі 8 і 9 - уже не цифри. }
        if (Base = 8) and (Digit > 7) then
          KeepReading := False;
      end
      else
        KeepReading := False;
    end;

    if KeepReading then
    begin
      HasDigit := True;
      if (Value > Limit) or ((Value = Limit) and (QWord(Digit) > Rest)) then
        SetLexError(L, leIntegerOverflow)
      else
      begin
        Value := Value * QWord(Base) + QWord(Digit);
        Advance(L);
      end;
      if L.Error <> leNone then
        KeepReading := False;
    end;
  end;

  if HasDigit and (Base = 16) and
     ((At(L, 0) = 'h') or (At(L, 0) = 'H')) then
    Advance(L);

  if not HasDigit then
  begin
    SetLexError(L, leUnexpectedCharacter);
    L.ErrorOffset := StartAt;
    L.ErrorLine := StartLine;
    L.ErrorColumn := StartColumn;
  end;

  MakeToken(L, tkInteger, StartAt, StartLine, StartColumn, T);
  T.NumberValue := Value;
  if L.Error <> leNone then
    T.Kind := tkInvalid;
end;

{ Чи починається в позиції курсора дійсний літерал. Дивимося лише на
  текст, лексер не рухаємо.

  Дійсне - це цифри, крапка й цифра після неї (0.3, 1.5) або цифри й
  експонента (1E9, 1.6e-3). Двокрапка тут ні до чого: `0..N` - це
  ціле, далі tkRange, бо за крапкою стоїть друга крапка, а не цифра.
  `1.` теж лишається цілим: FPC читає його як 1 і крапку, тож і ми.

  h-суфікс перевіряється першим: `70h` і `1E9h` - шістнадцяткові цілі,
  хоч і містять `e`/`E`. Прогін шістнадцяткових цифр до `h`/`H` рівно
  повторює те, що ReadInteger робить у Probe. }
function RealLiteralAt(const L: TLexer): Boolean;
var
  I: LongInt;
begin
  RealLiteralAt := False;
  if (L.Offset < 0) or (L.Offset >= L.SourceLength) or
     not IsDigit(L.Source[L.Offset]) then
    Exit;
  { 70h, 0C0h, 1E9h: шістнадцяткове ціле з h-суфіксом, не дійсне. }
  I := L.Offset;
  while (I < L.SourceLength) and IsHexDigit(L.Source[I]) do
    Inc(I);
  if (I < L.SourceLength) and ((L.Source[I] = 'h') or (L.Source[I] = 'H')) then
    Exit;
  I := L.Offset;
  while (I < L.SourceLength) and IsDigit(L.Source[I]) do
    Inc(I);
  { Крапка з цифрою: 0.3. Крапка без цифри - це `1.` або `0..N`. }
  if (I + 1 < L.SourceLength) and (L.Source[I] = '.') and
     IsDigit(L.Source[I + 1]) then
  begin
    RealLiteralAt := True;
    Exit;
  end;
  { Експонента без крапки: 1E9, 1e+9, 1.6e-3. }
  if (I < L.SourceLength) and ((L.Source[I] = 'e') or (L.Source[I] = 'E')) then
  begin
    Inc(I);
    if (I < L.SourceLength) and ((L.Source[I] = '+') or (L.Source[I] = '-')) then
      Inc(I);
    if (I < L.SourceLength) and IsDigit(L.Source[I]) then
      RealLiteralAt := True;
  end;
end;

{ Дійсний літерал: цифри, крапка з цифрами, необов'язкова експонента.
  Значення не обчислюється - TToken.NumberValue ціле, а Double Кісточка
  ще не знає; токен, як і рядковий літерал, лише позначає діапазон
  тексту, а кодогенератор відмовляє ceUnsupported. }
procedure ReadReal(var L: TLexer; var T: TToken);
var
  StartAt, StartLine, StartColumn: LongInt;
begin
  StartAt := L.Offset;
  StartLine := L.Line;
  StartColumn := L.Column;
  while (L.Offset < L.SourceLength) and IsDigit(At(L, 0)) do
    Advance(L);
  if (At(L, 0) = '.') and IsDigit(At(L, 1)) then
  begin
    Advance(L);
    while (L.Offset < L.SourceLength) and IsDigit(At(L, 0)) do
      Advance(L);
  end;
  { Експонента належить літералу лише тоді, коли за нею справді цифри:
    `0.3e` без цифр лишається дійсним `0.3` і окремою лексемою `e`,
    як і в FPC, де така форма - помилка. }
  if (At(L, 0) = 'e') or (At(L, 0) = 'E') then
  begin
    if IsDigit(At(L, 1)) or
       (((At(L, 1) = '+') or (At(L, 1) = '-')) and IsDigit(At(L, 2))) then
    begin
      Advance(L);
      if (At(L, 0) = '+') or (At(L, 0) = '-') then
        Advance(L);
      while (L.Offset < L.SourceLength) and IsDigit(At(L, 0)) do
        Advance(L);
    end;
  end;
  MakeToken(L, tkReal, StartAt, StartLine, StartColumn, T);
end;

{ Скільки символів у літералі, що починається з лапки у позиції Start (подвоєна
  лапка це один символ); -1, якщо рядок обірвано до закритої лапки. }
function QuotedLength(const L: TLexer; Start: LongInt): LongInt;
var
  I: LongInt;
begin
  QuotedLength := 0;
  I := Start + 1;
  while I < L.SourceLength do
  begin
    if (L.Source[I] = #10) or (L.Source[I] = #13) then
    begin
      QuotedLength := -1;
      Exit;
    end;
    if L.Source[I] = '''' then
    begin
      if (I + 1 < L.SourceLength) and (L.Source[I + 1] = '''') then
      begin
        Inc(QuotedLength);
        Inc(I, 2);
      end
      else
        Exit;
    end
    else
    begin
      Inc(QuotedLength);
      Inc(I);
    end;
  end;
  QuotedLength := -1;
end;

{ Рядковий літерал: не один символ. Значення не розбирається: токен лише
  позначає діапазон тексту, а кодогенератор поки що його відхиляє. }
procedure ReadString(var L: TLexer; var T: TToken);
var
  StartAt, StartLine, StartColumn: LongInt;
  Done: Boolean;
begin
  StartAt := L.Offset;
  StartLine := L.Line;
  StartColumn := L.Column;
  Advance(L);
  Done := False;
  while not Done do
    if At(L, 0) <> '''' then
      Advance(L)
    else if At(L, 1) = '''' then
    begin
      Advance(L);
      Advance(L);
    end
    else
      Done := True;
  Advance(L);
  MakeToken(L, tkString, StartAt, StartLine, StartColumn, T);
end;

procedure ReadCharacter(var L: TLexer; var T: TToken);
var
  StartAt, StartLine, StartColumn: LongInt;
  Value: QWord;
  QuotedLen: LongInt;
begin
  StartAt := L.Offset;
  StartLine := L.Line;
  StartColumn := L.Column;
  { QuotedLength - чиста функція від (L, Start): вона читає лише
    L.Source і L.SourceLength, починаючи з Start. Обидва виклики стояли з
    тими самими аргументами, тож другий був повторним скануванням усього
    літерала: для рядка з n байтів це n зайвих порівнянь на кожен
    рядковий літерал. Результат першого виклику зберігається в локаль і
    використовується в обох перевірках; порядок перевірок і умови ті самі. }
  QuotedLen := QuotedLength(L, L.Offset);
  if (QuotedLen <> 1) and (QuotedLen >= 0) then
  begin
    ReadString(L, T);
    Exit;
  end;
  Advance(L);

  if L.Offset >= L.SourceLength then
  begin
    SetLexError(L, leUnterminatedCharacter);
    MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn, T);
    Exit;
  end;

  if At(L, 0) = '''' then
  begin
    Advance(L);
    if At(L, 0) = '''' then
    begin
      Value := Ord('''');
      Advance(L);
    end
    else
    begin
      SetLexError(L, leBadCharacterLiteral);
      MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn, T);
      Exit;
    end;
  end
  else
  begin
    if (At(L, 0) = #10) or (At(L, 0) = #13) then
    begin
      SetLexError(L, leBadCharacterLiteral);
      MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn, T);
      Exit;
    end;
    Value := Ord(At(L, 0));
    Advance(L);
  end;

  if At(L, 0) <> '''' then
  begin
    SetLexError(L, leBadCharacterLiteral);
    MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn, T);
    Exit;
  end;
  Advance(L);
  MakeToken(L, tkCharacter, StartAt, StartLine, StartColumn, T);
  T.NumberValue := Value;
end;

{ Пише лексему просто в T: LexerNextTo бере запис за var-параметром.
  Раніше LexerNext повертав TToken за значенням через прихований покажчик,
  і кожен виклик із Parser.Advance/ExpressionParser.Advance платив стековий
  тимчасовий буфер на 32 байти плюс шість копій по полях у P.Current.
  Тепер Advance передає адресу P.Current напряму. Ті самі шість полів у
  тому самому порядку, жодної перевірки не змінено. Виміряно на корпусі
  kernel/src у процесі: розбір -3,3 % (7 із 7 чергувань), CORPUS_BENCH це
  не розрізняє. }
procedure LexerNextTo(var L: TLexer; var T: TToken);
var
  C: Char;
  StartAt, StartLine, StartColumn: LongInt;
begin
  { Поля результату записує кожна гілка, що повертає лексему, тож шість
    присвоєнь, які стояли тут, були мертві на всьому гарячому шляху:
    жодне з них ніхто не дочитував. Попередньо заповнений запис потрібен
    лише чотирьом холодним виходам нижче. Поведінка та сама: на кожній
    гілці, що повертає лексему, всі шість полів і раніше перезаписувалися. }

  if L.Error <> leNone then
  begin
    T.Kind := tkInvalid;
    T.Length := 0;
    T.NumberValue := 0;
    T.Offset := L.ErrorOffset;
    T.Line := L.ErrorLine;
    T.Column := L.ErrorColumn;
    Exit;
  end;

  SkipTrivia(L);
  { Перевірка IFDEF-без-ENDIF стоїть у тій самій умові, що й повернення
    лексеми помилки, тож проміжний вихід між ними більше не потрібен.
    Раніше тут були два блоки підряд: перший повертав лексему помилки після
    SkipTrivia, другий - після SetLexError для незакритого IFDEF, і між ними
    стояло рівно шість присвоєнь у LexerNext, які другий блок перезаписував
    тими самими значеннями (SetLexError не чіпає нічого, коли L.Error вже
    встановлено, а L.ErrorOffset/Line/Column при цьому не змінюються).
    Поведінка та сама: SetLexError виконується за тих самих умов, а лексема
    помилки повертається з тими самими полями, бо її бере один блок. }
  if (L.Error = leNone) and (L.Offset >= L.SourceLength) and
     (L.IfDepth <> 0) then
  begin
    SetLexError(L, leCompilerDirective);        { IFDEF без ENDIF }
    L.IfDepth := 0;
  end;
  if L.Error <> leNone then
  begin
    T.Kind := tkInvalid;
    T.Length := 0;
    T.NumberValue := 0;
    T.Offset := L.ErrorOffset;
    T.Line := L.ErrorLine;
    T.Column := L.ErrorColumn;
    Exit;
  end;
  if L.Offset >= L.SourceLength then
  begin
    T.Kind := tkEof;
    T.Length := 0;
    T.NumberValue := 0;
    T.Offset := L.Offset;
    T.Line := L.Line;
    T.Column := L.Column;
    Exit;
  end;

  StartAt := L.Offset;
  StartLine := L.Line;
  StartColumn := L.Column;
  { Байт за курсором читаємо напряму. Вище вже перевірено, що L.Error =
    leNone і L.Offset < L.SourceLength (інакше ми б вийшли на tkEof), а
    Source = nil при SourceLength > 0 неможливий: LexerInit ставить тоді
    leInvalidSource, і перша ж перевірка помилки вивела б нас раніше. Тож
    At(L, 0) у цій точці робить рівно три вже пройдені перевірки
    (Source = nil, I < 0, I >= SourceLength) і повертає той самий байт
    L.Source[L.Offset]. Це один виклик на кожну лексему корпусу. }
  C := L.Source[L.Offset];

  if IsIdentifierStart(C) then
  begin
    ReadIdentifier(L, T);
    Exit;
  end;
  if IsDigit(C) or (C = '$') or (C = '&') then
  begin
    if RealLiteralAt(L) then
      ReadReal(L, T)
    else
      ReadInteger(L, T);
    Exit;
  end;
  if C = '''' then
  begin
    ReadCharacter(L, T);
    Exit;
  end;
  if C = '#' then
  begin
    { Код символу: #10, #$0A. Лише одиничний код 0..255. }
    Advance(L);
    if not (IsDigit(At(L, 0)) or (At(L, 0) = '$')) then
    begin
      SetLexError(L, leBadCharacterLiteral);
      MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn, T);
      Exit;
    end;
    ReadInteger(L, T);
    if (T.Kind = tkInteger) and (T.NumberValue <= 255) then
    begin
      T.Kind := tkCharacter;
      T.Offset := StartAt;
      T.Length := L.Offset - StartAt;
      T.Line := StartLine;
      T.Column := StartColumn;
    end
    else
    begin
      SetLexError(L, leBadCharacterLiteral);
      MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn, T);
    end;
    Exit;
  end;

  { Далі - лише символи-лексеми. Усі вони, як і другий байт двобайтових
    операторів нижче, не є ні #10, ні #13: кінці рядків уже проковтнув
    SkipTrivia, а в самому case їх немає. Отже Advance на кожному з них
    робить рівно "+1 до зсуву, +1 до стовпця", а перевірку Source на nil і
    перевірку межі додає лише він. Межа тут уже перевірена вище
    (L.Offset >= L.SourceLength повертає tkEof), тож пряме додавання дає
    той самий стан лексера за меншу роботу. Гілка else (байт поза
    підмножиною) теж бачить той самий L.Offset: вона бере зсув для
    повідомлення не звідси, а зі StartAt. }
  L.Offset := L.Offset + 1;
  L.Column := L.Column + 1;
  case C of
    '+': MakeToken(L, tkPlus, StartAt, StartLine, StartColumn, T);
    '-': MakeToken(L, tkMinus, StartAt, StartLine, StartColumn, T);
    '*': MakeToken(L, tkStar, StartAt, StartLine, StartColumn, T);
    '/': MakeToken(L, tkSlash, StartAt, StartLine, StartColumn, T);
    '=': MakeToken(L, tkEqual, StartAt, StartLine, StartColumn, T);
    '(': MakeToken(L, tkLParen, StartAt, StartLine, StartColumn, T);
    ')': MakeToken(L, tkRParen, StartAt, StartLine, StartColumn, T);
    '[': MakeToken(L, tkLBracket, StartAt, StartLine, StartColumn, T);
    ']': MakeToken(L, tkRBracket, StartAt, StartLine, StartColumn, T);
    '^': MakeToken(L, tkCaret, StartAt, StartLine, StartColumn, T);
    '@': MakeToken(L, tkAt, StartAt, StartLine, StartColumn, T);
    ',': MakeToken(L, tkComma, StartAt, StartLine, StartColumn, T);
    ';': MakeToken(L, tkSemicolon, StartAt, StartLine, StartColumn, T);
    ':':
      begin
        if At(L, 0) = '=' then
        begin
          L.Offset := L.Offset + 1;
          L.Column := L.Column + 1;
          MakeToken(L, tkAssign, StartAt, StartLine, StartColumn, T);
        end
        else
          MakeToken(L, tkColon, StartAt, StartLine, StartColumn, T);
      end;
    '.':
      begin
        if At(L, 0) = '.' then
        begin
          L.Offset := L.Offset + 1;
          L.Column := L.Column + 1;
          MakeToken(L, tkRange, StartAt, StartLine, StartColumn, T);
        end
        else
          MakeToken(L, tkDot, StartAt, StartLine, StartColumn, T);
      end;
    '<':
      begin
        if At(L, 0) = '=' then
        begin
          L.Offset := L.Offset + 1;
          L.Column := L.Column + 1;
          MakeToken(L, tkLessEqual, StartAt, StartLine, StartColumn, T);
        end
        else if At(L, 0) = '>' then
        begin
          L.Offset := L.Offset + 1;
          L.Column := L.Column + 1;
          MakeToken(L, tkNotEqual, StartAt, StartLine, StartColumn, T);
        end
        else
          MakeToken(L, tkLess, StartAt, StartLine, StartColumn, T);
      end;
    '>':
      begin
        if At(L, 0) = '=' then
        begin
          L.Offset := L.Offset + 1;
          L.Column := L.Column + 1;
          MakeToken(L, tkGreaterEqual, StartAt, StartLine, StartColumn, T);
        end
        else
          MakeToken(L, tkGreater, StartAt, StartLine, StartColumn, T);
      end;
  else
    begin
      { A byte-oriented, ASCII-only grammar is intentional in the first lexer. }
      SetLexError(L, leUnexpectedCharacter);
      L.ErrorOffset := StartAt;
      L.ErrorLine := StartLine;
      L.ErrorColumn := StartColumn;
      MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn, T);
    end;
  end;
end;

{ Сумісна обгортка для тих, кому потрібен TToken за значенням (codegen,
  селфтести): прихований покажчик результату передається в LexerNextTo
  без копії. }
function LexerNext(var L: TLexer): TToken;
begin
  LexerNextTo(L, LexerNext);
end;

end.
