{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ К╕сточка: лексичний анал╕затор строгого Pascal nucleus.
  Лише статична пам'ять ╕ System; без SysUtils, Classes, рядк╕в чи винятк╕в. }

unit kistochka_lexer;

{$mode fpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
    { Спробуй-нарешт╕ стоять у к╕нц╕ перел╕ку, щоб порядков╕ значення
      наявних лексем не зсувалися. }
    tkTry, tkFinally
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
    IfDepth: LongInt;          { в╕дкрит╕ умовн╕ р╕вн╕ }
    IfActive: array[0..15] of Boolean;  { чи взято г╕лку на цьому р╕вн╕ }
    IfElseSeen: array[0..15] of Boolean; { чи вже був ELSE на цьому р╕вн╕ }
    EnumSizeOne: Boolean;       { режим компактного збер╕гання перел╕к╕в }
  end;

procedure LexerInit(var L: TLexer; Source: PChar; SourceLength: LongInt);
function LexerNext(var L: TLexer): TToken;

implementation

procedure LexerInit(var L: TLexer; Source: PChar; SourceLength: LongInt);
var
  I: LongInt;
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
  L.EnumSizeOne := False;
  L.IfDepth := 0;
  for I := 0 to 15 do
  begin
    L.IfActive[I] := False;
    L.IfElseSeen[I] := False;
  end;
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

{ Л╕тера KOI8-U (RFC 2319, CP21866). Джерела Вишн╕ - байти KOI8-U, тож
  кирилиця в ╕менах це байти >= $A3. Не вся верхня половина: $80..$9F це
  псевдограф╕ка й знаки, а укра╖нськ╕ ╫ ╢ ╤ ╥ лежать нижче $C0, тому
  д╕апазон $C0..$FF як "усе кириличне" був би хибним.
  Наб╕р зв╕рено з кодеком koi8_u (Python), який сл╕ду╓ RFC 2319: 126
  л╕терних байт╕в, висок╕ - $A3 $A4 $A6 $A7 $AD $B3 $B4 $B6 $B7 $BD,
  $C0..$DF, $E0..$FF.
  Обидв╕ перев╕рки - один б╕товий тест у множин╕ з 256 б╕т╕в. Ран╕ше
  IsIdentifierStart робив чотири д╕апазонн╕ пор╕вняння, п'яте на
  Ord(C) >= $A3 ╕, для байт╕в понад $A3, виклик IsKoI8ULetterByte (не
  inline), а IsIdentifierPart додавав ще й IsDigit. Це найгаряч╕ший рядок
  лексера: в╕н викону╓ться на кожен байт ╕дентиф╕катора, тобто на
  б╕льш╕сть байт╕в джерела. Множина комп╕лю╓ться в перев╕рку одного б╕та,
  тож на байт лиша╓ться завантаження байта, зсув ╕ тест.
  Наб╕р байт╕в той самий: 127 байт╕в ╕з п╕дкресленням, зв╕рено поб╕тово
  на вс╕х 256 значеннях. }
function IsIdentifierStart(C: Char): Boolean inline;
begin
  IsIdentifierStart := C in ['a'..'z', 'A'..'Z', '_',
    #$A3, #$A4, #$A6, #$A7, #$AD, #$B3, #$B4, #$B6, #$B7, #$BD, #$C0..#$FF];
end;

function IsIdentifierPart(C: Char): Boolean inline;
begin
  IsIdentifierPart := C in ['a'..'z', 'A'..'Z', '_', '0'..'9',
    #$A3, #$A4, #$A6, #$A7, #$AD, #$B3, #$B4, #$B6, #$B7, #$BD, #$C0..#$FF];
end;

{ Ск╕нченний список директив, як╕ не зм╕нюють граматику п╕дмножини.
  Директива $Z1 зада╓ FPC компактний формат перел╕чень; backend К╕сточки вже
  вибира╓ ширину за к╕льк╕стю елемент╕в. Codepage UTF8 потр╕бна для ядра.
  Q- ╕ R- вимикають перев╕рки переповнення й д╕апазону: К╕сточка не ем╕тить
  н╕ тих, н╕ тих, тож вимкнений стан - це р╕вно те, що вона робить. Ув╕мкнен╕
  Q+ ╕ R+ лишаються забороненими: мовчки брати г╕лку без перев╕рок не можна.
  Modeswitch advancedrecords лише вмика╓ синтаксис; якщо файл ним
  скориста╓ться, в╕дмова буде на сам╕й конструкц╕╖, а не тут.
  Умовна комп╕ляц╕я обробля╓ться окремо нижче; include й нев╕дом╕
  директиви лишаються в╕дмовою. }
{ Директива кодування джерела. Рег╕стр ╕ написання не важлив╕, бо FPC
  FPC accepts UTF8, KOI8-U and 21866; rejects KOI8U and CP21866.
  Проф╕ль НЕ перекодову╓ байти: в╕н лише ф╕ксу╓, в якому кодуванн╕
  джерело вже записано. Ц╕льовий проф╕ль Вишн╕ - стандартний KOI8-U
  (RFC 2319, IANA MIBenum 2088, CP21866); UTF8 лиша╓ться для файл╕в,
  як╕ ще не перекодован╕. }
function AsciiUpper(C: Char): Char inline;
begin
  if (C >= 'a') and (C <= 'z') then
    AsciiUpper := Chr(Ord(C) - 32)
  else
    AsciiUpper := C;
end;

function IsCodepageDirective(const L: TLexer): Boolean;
const
  { PChar, а не string: ╕ндексац╕я з нуля, як у решт╕ коду. }
  Prefix: PChar = '{$CODEPAGE';
  Names: array[0..2] of PChar = ('KOI8-U', '21866', 'UTF8');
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
  { Дал╕ - р╕вно один проб╕л ╕ назва проф╕лю до закривно╖ дужки. }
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
  Allowed: array[0..16] of PChar =
    ('{$mode fpc}', '{$mode objfpc}', '{$H+}', '{$H-}', '{$J+}', '{$J-}', '{$Z1}',
     '{$codepage UTF8}', '{$codepage KOI8-U}', '{$asmmode intel}',
     '{$I-}', '{$I+}', '{$Q-}', '{$R-}',
     '{$modeswitch advancedrecords}', '{$modeswitch out}',
     '{$modeswitch result}');
var
  I, J: LongInt;
begin
  if IsCodepageDirective(L) then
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
  { Перемикач комп╕ляц╕╖ `{$X-}` - ВИМКНЕННЯ перев╕рки часу виконання
    FPC (д╕апазон, переповнення, коротке замикання, розм╕р). К╕сточка
    генеру╓ код прямо й таких перев╕рок не ма╓, тож вимкнення на вих╕д
    не вплива╓: об╕цянка "перев╕рок не буде" викону╓ться сама собою.
    Без цього `{$Q-}{$R-}` у kernel/wsm_block.pas валило лексер, ╕
    чотири модул╕ ядра не комп╕лювалися через залежн╕сть.

    `{$X+}` - навпаки, ВВ╤МКНЕННЯ перев╕рки. Його приймати не можна:
    програма тод╕ спод╕ва╓ться на перев╕рку, яко╖ ми не зробимо, ╕
    р╕зниця буде тихою. Так╕ директиви лишаються забороненими, ╕
    вартовий у набор╕ перев╕рок це стереже.

    Умовна комп╕ляц╕я ({$IFDEF}) ╕ включення ({$I файл}) сюди не
    потрапляють: у них п╕сля л╕тери йде не -. }
  { Прийма╓мо `{$X-}` ЛИШЕ для перемикач╕в, чия об╕цянка в п╕дмножин╕
    викону╓ться сама собою:
      Q - перев╕рка переповнення,   R - перев╕рка д╕апазону,
      S - перев╕рка стека,          C - твердження (assert),
      B - коротке замикання (К╕сточка й так обчислю╓ and/or коротко:
          зв╕рено з FPC, код виходу зб╕га╓ться).
    Решта - В╤ДМОВА, а не тиха губка: {$T-} зм╕ню╓ тип `@` (Pointer
    зам╕сть ^T), {$V-}/{$X-} м╕няють семантику перев╕рок, ╕ прийняти ╖х
    означало б об╕цяти повед╕нку, яко╖ кодогенератор не робить. }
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

{ Умовн╕ директиви та назви п╕дтриманих директив пор╕внюються без
  урахування ASCII-рег╕стру. Невзята г╕лка скану╓ться лексично:
  рядки й коментар╕ непрозор╕ для розп╕знавання умовних директив. }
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

{ Умовна комп╕ляц╕я: IFDEF, IFNDEF, ELSE, ENDIF.
  Визначеними вважаються лише т╕ символи, як╕ правдив╕ для нашо╖ ц╕л╕ й
  середовища: CPUX86_64, CPU64, ENDIAN_LITTLE (ц╕ль - x86-64 ELF) ╕ UNIX
  (К╕сточка працю╓ на Unix, #2216). Будь-який ╕нший символ не визначений -
  так само, як у FPC для символу, якого н╕хто не оголошував.
  Г╕лку, яко╖ не взято, лексер перестрибу╓: вона не потрапля╓ в AST, ╕
  саме цього не вм╕в робити попередн╕й вар╕ант, де обидв╕ г╕лки лишались
  у потоц╕, а ELSE взагал╕ був забороненою директивою. }

const
  KISTOCHKA_MAX_IF_DEPTH = 16;

function IsConditionalDirective(const L: TLexer): Boolean;
begin
  IsConditionalDirective := DirectiveIs(L, '{$IFDEF ') or DirectiveIs(L, '{$IFNDEF ') or
            DirectiveIs(L, '{$ELSE}') or DirectiveIs(L, '{$ENDIF}');
end;

{ Довжина преф╕кса умовно╖ директиви або 0, якщо це не IFDEF/IFNDEF. }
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

{ Символ визначений, якщо його ╕м'я сто╖ть у списку правдивих для ц╕л╕. }
function SymbolIsDefined(const L: TLexer; NameStart: LongInt): Boolean;
const
  Known: array[0..3] of PChar =
    ('CPUX86_64', 'CPU64', 'ENDIAN_LITTLE', 'UNIX');
var
  I, J, AfterName: LongInt;
begin
  for I := Low(Known) to High(Known) do
  begin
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
  SymbolIsDefined := False;
end;

procedure ConsumeDirective(var L: TLexer);
begin
  while (L.Offset < L.SourceLength) and (At(L, 0) <> '}') do
    Advance(L);
  if L.Offset < L.SourceLength then
    Advance(L);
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
        { Г╕лку IFDEF уже взято: решта до ENDIF не потрапля╓ в AST. }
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

{ SkipTrivia кличеться р╕вно раз на токен, ╕ FPC 3.2.2 не вбудову╓ його
  сам: у згенерованому asm на кожен токен припадав call, пролог ╕ еп╕лог.
  Гарячий шлях т╕ла короткий - один At ╕ один IsSpace, - тож hint inline
  зн╕ма╓ цей виклик. Повед╕нка та сама: це той самий код, лише без call;
  жодна перев╕рка, г╕лка чи межа не зм╕нилися. }
procedure SkipTrivia(var L: TLexer); inline;
var
  Depth: LongInt;
  KeepSkipping: Boolean;
  C: Char;
  Fast: LongInt;
begin
  KeepSkipping := True;
  while (L.Error = leNone) and (L.Offset < L.SourceLength) and
    KeepSkipping do
  begin
    { Байт п╕д курсором чита╓мо один раз на ╕терац╕ю. Ран╕ше тут стояло
      три окрем╕ At(L, 0): у IsSpace, у перев╕рц╕ подв╕йного слеша ╕ в
      перев╕рц╕ ф╕гурно╖ дужки, тобто на кожен токен припадало до трьох
      зайвих перев╕рок меж ╕ завантажень того самого байта. At не ма╓
      поб╕чних ефект╕в ╕ до Advance не зм╕ню╓ться, тож локаль да╓ той
      самий результат. }
    C := At(L, 0);
    if IsSpace(C) then
      Advance(L)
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
      if (At(L, 1) = '$') and IsConditionalDirective(L) then
        HandleConditional(L)
      else if (At(L, 1) = '$') and not IsSupportedDirective(L) then
        SetLexError(L, leCompilerDirective)
      else
      begin
        if DirectiveIs(L, '{$Z1}') then
          L.EnumSizeOne := True;
        if IsIntelAsmModeDirective(L) then
          L.AsmModeIntel := True;
        Advance(L);
        { Як у FPC, ф╕гурн╕ коментар╕ можуть м╕стити вкладен╕ р╕вн╕. }
        Depth := 1;
        while (L.Offset < L.SourceLength) and (Depth > 0) do
        begin
          { п▒п╟п╧я┌ я┌я√п╩п╟ п╨п╬п╪п╣п╫я┌п╟я─я▐ я┤п╦я┌п╟я■п╪п╬ п╬п╢п╦п╫ я─п╟п╥, я▐п╨ я√ п╠п╟п╧я┌ п╫п╟ п╡я┘п╬п╢я√
            SkipTrivia. п═п╟п╫я√я┬п╣ я┌я┐я┌ я│я┌п╬я▐п╩п╬ п╢п╡п╟ At(L, 0) п╫п╟ п╨п╬п╤п╣п╫ п╠п╟п╧я┌: п©п╣я─я┬п╦п╧
            я┐ п©п╣я─п╣п╡я√я─я├я√ '{', п╢я─я┐пЁп╦п╧ я┐ п©п╣я─п╣п╡я√я─я├я√ '}' Б─■ я┌п╬п╠я┌п╬ п╫п╟ п╨п╬п╤п╣п╫ п╠п╟п╧я┌
            п╨п╬п╪п╣п╫я┌п╟я─я▐ п©я─п╦п©п╟п╢п╟п╩п╟ п╥п╟п╧п╡п╟ п©п╣я─п╣п╡я√я─п╨п╟ п╪п╣п╤ я√ п╥п╟п╧п╡п╣ п╥п╟п╡п╟п╫я┌п╟п╤п╣п╫п╫я▐
            я┌п╬пЁп╬ я│п╟п╪п╬пЁп╬ п╠п╟п╧я┌п╟. At п╫п╣ п╪п╟я■ п©п╬п╠я√я┤п╫п╦я┘ п╣я└п╣п╨я┌я√п╡ я√ п╢п╬ Advance п╫п╣
            п╥п╪я√п╫я▌я■я┌я▄я│я▐, я┌п╬п╤ п╩п╬п╨п╟п╩я▄ п╢п╟я■ я┌п╬п╧ я│п╟п╪п╦п╧ я─п╣п╥я┐п╩я▄я┌п╟я┌. }
          { Звичайн╕ байти коментаря перестрибу╓мо одним проходом: для них
            Advance робить р╕вно "+1 до зсуву, +1 до стовпця", тож пачка з
            n таких байт╕в - це одне додавання. Дужки й к╕нц╕ рядк╕в
            лишаються на Advance, бо вони зм╕нюють глибину або рядок. }
          Fast := L.Offset;
          if L.Source <> nil then
            while (Fast < L.SourceLength) and (L.Source[Fast] <> '{') and
                  (L.Source[Fast] <> '}') and (L.Source[Fast] <> #10) and
                  (L.Source[Fast] <> #13) do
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
      { Pascal compiler directives also use the (*$...*) comment form. }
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
      KeepSkipping := False;
  end;
end;

function WordIsAt(const L: TLexer; StartAt, WordLength: LongInt;
  ExpectedLength: LongInt; Spelling: PChar): Boolean;
var
  I: LongInt;
  A, B: Char;
begin
  WordIsAt := False;
  if (L.Source = nil) or (WordLength <= 0) or (Spelling = nil) or
     (ExpectedLength <= 0) then
    Exit;
  { Швидка в╕дмова за першою л╕терою. KeywordKind перебира╓ близько 80
    вар╕ант╕в на кожен ╕дентиф╕катор; без ц╕╓╖ перев╕рки кожен ╕з них
    спершу скану╓ Spelling до #0, щоб д╕знатися довжину. Зб╕г першо╖ л╕тери
    лиша╓ повний шлях лише для ~1/26 кандидат╕в. }
  { Довжина перев╕ря╓ться першою: це одне пор╕вняння ц╕лих без жодного
    завантаження з пам'ят╕, тож б╕льш╕сть кандидат╕в в╕дс╕ю╓ться ще до
    того, як прочитано першу л╕теру. Пор╕вняння першо╖ л╕тери лишилося:
    воно теж в╕дс╕ю╓ кандидата, але п╕сля дешевшо╖ перев╕рки. }
  { Довжину л╕терала переда╓ виклик: ран╕ше вона рахувалася циклом до #0
    на кожен ╕з 80 кандидат╕в KeywordKind, тобто на кожен ╕дентиф╕катор
    файла. Стала з м╕сця виклику не може роз╕йтися з л╕тералом. }
  if WordLength <> ExpectedLength then
    Exit;
  A := L.Source[StartAt];
  B := Spelling[0];
  if (A >= 'A') and (A <= 'Z') then
    A := Chr(Ord(A) + 32);
  if (B >= 'A') and (B <= 'Z') then
    B := Chr(Ord(B) + 32);
  if A <> B then
    Exit;
  for I := 0 to WordLength - 1 do
  begin
    A := L.Source[StartAt + I];
    B := Spelling[I];
    if (A >= 'A') and (A <= 'Z') then
      A := Chr(Ord(A) + 32);
    if (B >= 'A') and (B <= 'Z') then
      B := Chr(Ord(B) + 32);
    if A <> B then
      Exit;
  end;
  WordIsAt := True;
end;

function KeywordKind(const L: TLexer; StartAt, WordLength: LongInt): TTokenKind;
var
  First: Char;
begin
  KeywordKind := tkIdentifier;
  First := L.Source[StartAt];
  if (First >= 'A') and (First <= 'Z') then
    First := Chr(Ord(First) + 32);
  { Розгалуження за першою л╕терою: ланцюжок ╕з 80 WordIsAt викликався на
    кожен ╕дентиф╕катор ц╕лком, ╕ сама лише в╕дмова за першою л╕терою
    коштувала близько 210 мкс на файл корпусу. Усередин╕ одн╕╓╖ л╕тери
    порядок перев╕рок збережено, тож результат той самий. }
  case First of
    'a': if WordIsAt(L, StartAt, WordLength, 5, 'array') then KeywordKind := tkArray
      else if WordIsAt(L, StartAt, WordLength, 3, 'asm') then KeywordKind := tkAsm
      else if WordIsAt(L, StartAt, WordLength, 3, 'and') then KeywordKind := tkAnd
      else if WordIsAt(L, StartAt, WordLength, 10, 'ansistring') then KeywordKind := tkStringType;
    'b': if WordIsAt(L, StartAt, WordLength, 5, 'begin') then KeywordKind := tkBegin
      else if WordIsAt(L, StartAt, WordLength, 4, 'byte') then KeywordKind := tkByte
      else if WordIsAt(L, StartAt, WordLength, 7, 'boolean') then KeywordKind := tkBoolean;
    'c': if WordIsAt(L, StartAt, WordLength, 5, 'const') then KeywordKind := tkConst
      else if WordIsAt(L, StartAt, WordLength, 4, 'case') then KeywordKind := tkCase
      else if WordIsAt(L, StartAt, WordLength, 4, 'char') then KeywordKind := tkChar
      else if WordIsAt(L, StartAt, WordLength, 5, 'class') then KeywordKind := tkForbidden
      else if WordIsAt(L, StartAt, WordLength, 11, 'constructor') then KeywordKind := tkForbidden;
    'd': if WordIsAt(L, StartAt, WordLength, 2, 'do') then KeywordKind := tkDo
      else if WordIsAt(L, StartAt, WordLength, 6, 'downto') then KeywordKind := tkDownto
      else if WordIsAt(L, StartAt, WordLength, 3, 'div') then KeywordKind := tkDiv
      else if WordIsAt(L, StartAt, WordLength, 7, 'dynamic') then KeywordKind := tkForbidden
      else if WordIsAt(L, StartAt, WordLength, 10, 'destructor') then KeywordKind := tkForbidden
      else if WordIsAt(L, StartAt, WordLength, 7, 'dispose') then KeywordKind := tkForbidden;
    'e': if WordIsAt(L, StartAt, WordLength, 3, 'end') then KeywordKind := tkEnd
      else if WordIsAt(L, StartAt, WordLength, 4, 'else') then KeywordKind := tkElse
      else if WordIsAt(L, StartAt, WordLength, 6, 'except') then KeywordKind := tkForbidden;
    'f': if WordIsAt(L, StartAt, WordLength, 8, 'function') then KeywordKind := tkFunction
      else if WordIsAt(L, StartAt, WordLength, 3, 'for') then KeywordKind := tkFor
      else if WordIsAt(L, StartAt, WordLength, 7, 'finally') then KeywordKind := tkFinally
      else if WordIsAt(L, StartAt, WordLength, 5, 'false') then KeywordKind := tkFalse;
    'g': if WordIsAt(L, StartAt, WordLength, 7, 'generic') then KeywordKind := tkForbidden;
    'h': if WordIsAt(L, StartAt, WordLength, 6, 'helper') then KeywordKind := tkForbidden
      else if WordIsAt(L, StartAt, WordLength, 7, 'helpers') then KeywordKind := tkForbidden;
    'i': if WordIsAt(L, StartAt, WordLength, 9, 'interface') then KeywordKind := tkInterface
      else if WordIsAt(L, StartAt, WordLength, 14, 'implementation') then KeywordKind := tkImplementation
      else if WordIsAt(L, StartAt, WordLength, 2, 'if') then KeywordKind := tkIf
      else if WordIsAt(L, StartAt, WordLength, 2, 'in') then KeywordKind := tkIn
      else if WordIsAt(L, StartAt, WordLength, 5, 'int64') then KeywordKind := tkInt64;
    'l': if WordIsAt(L, StartAt, WordLength, 8, 'longword') then KeywordKind := tkLongWord
      else if WordIsAt(L, StartAt, WordLength, 7, 'longint') then KeywordKind := tkLongInt;
    'm': if WordIsAt(L, StartAt, WordLength, 3, 'mod') then KeywordKind := tkMod;
    'n': if WordIsAt(L, StartAt, WordLength, 3, 'not') then KeywordKind := tkNot
      else if WordIsAt(L, StartAt, WordLength, 3, 'nil') then KeywordKind := tkNil
      else if WordIsAt(L, StartAt, WordLength, 3, 'new') then KeywordKind := tkForbidden;
    'o': if WordIsAt(L, StartAt, WordLength, 3, 'out') then KeywordKind := tkOut
      else if WordIsAt(L, StartAt, WordLength, 2, 'of') then KeywordKind := tkOf
      else if WordIsAt(L, StartAt, WordLength, 2, 'or') then KeywordKind := tkOr
      else if WordIsAt(L, StartAt, WordLength, 6, 'object') then KeywordKind := tkForbidden
      else if WordIsAt(L, StartAt, WordLength, 8, 'overload') then KeywordKind := tkForbidden
      else if WordIsAt(L, StartAt, WordLength, 8, 'override') then KeywordKind := tkForbidden
      else if WordIsAt(L, StartAt, WordLength, 8, 'operator') then KeywordKind := tkForbidden;
    'p': if WordIsAt(L, StartAt, WordLength, 7, 'program') then KeywordKind := tkProgram
      else if WordIsAt(L, StartAt, WordLength, 9, 'procedure') then KeywordKind := tkProcedure
      else if WordIsAt(L, StartAt, WordLength, 6, 'packed') then KeywordKind := tkPacked
      else if WordIsAt(L, StartAt, WordLength, 6, 'ptrint') then KeywordKind := tkInt64
      else if WordIsAt(L, StartAt, WordLength, 7, 'pointer') then KeywordKind := tkPointer
      else if WordIsAt(L, StartAt, WordLength, 7, 'ptruint') then KeywordKind := tkPtrUInt
      else if WordIsAt(L, StartAt, WordLength, 8, 'property') then KeywordKind := tkForbidden;
    'q': if WordIsAt(L, StartAt, WordLength, 5, 'qword') then KeywordKind := tkQWord;
    'r': if WordIsAt(L, StartAt, WordLength, 6, 'repeat') then KeywordKind := tkRepeat
      else if WordIsAt(L, StartAt, WordLength, 6, 'record') then KeywordKind := tkRecord
      else if WordIsAt(L, StartAt, WordLength, 5, 'raise') then KeywordKind := tkForbidden;
    's': if WordIsAt(L, StartAt, WordLength, 3, 'set') then KeywordKind := tkSet
      else if WordIsAt(L, StartAt, WordLength, 3, 'shl') then KeywordKind := tkShl
      else if WordIsAt(L, StartAt, WordLength, 3, 'shr') then KeywordKind := tkShr
      else if WordIsAt(L, StartAt, WordLength, 7, 'sizeint') then KeywordKind := tkInt64
      else if WordIsAt(L, StartAt, WordLength, 8, 'sizeuint') then KeywordKind := tkPtrUInt
      else if WordIsAt(L, StartAt, WordLength, 6, 'string') then KeywordKind := tkStringType
      else if WordIsAt(L, StartAt, WordLength, 10, 'specialize') then KeywordKind := tkForbidden;
    't': if WordIsAt(L, StartAt, WordLength, 4, 'type') then KeywordKind := tkType
      else if WordIsAt(L, StartAt, WordLength, 4, 'then') then KeywordKind := tkThen
      else if WordIsAt(L, StartAt, WordLength, 2, 'to') then KeywordKind := tkTo
      else if WordIsAt(L, StartAt, WordLength, 3, 'try') then KeywordKind := tkTry
      else if WordIsAt(L, StartAt, WordLength, 4, 'true') then KeywordKind := tkTrue;
    'u': if WordIsAt(L, StartAt, WordLength, 4, 'unit') then KeywordKind := tkUnit
      else if WordIsAt(L, StartAt, WordLength, 4, 'uses') then KeywordKind := tkUses
      else if WordIsAt(L, StartAt, WordLength, 5, 'until') then KeywordKind := tkUntil
      else if WordIsAt(L, StartAt, WordLength, 13, 'unicodestring') then KeywordKind := tkStringType;
    'v': if WordIsAt(L, StartAt, WordLength, 3, 'var') then KeywordKind := tkVar
      else if WordIsAt(L, StartAt, WordLength, 7, 'virtual') then KeywordKind := tkForbidden
      else if WordIsAt(L, StartAt, WordLength, 7, 'variant') then KeywordKind := tkForbidden;
    'w': if WordIsAt(L, StartAt, WordLength, 5, 'while') then KeywordKind := tkWhile
      else if WordIsAt(L, StartAt, WordLength, 4, 'word') then KeywordKind := tkWord
      else if WordIsAt(L, StartAt, WordLength, 10, 'widestring') then KeywordKind := tkForbidden;
    'x': if WordIsAt(L, StartAt, WordLength, 3, 'xor') then KeywordKind := tkXor;
  end;
end;

function MakeToken(const L: TLexer; Kind: TTokenKind;
  StartAt, StartLine, StartColumn: LongInt): TToken;
begin
  MakeToken.Kind := Kind;
  MakeToken.Offset := StartAt;
  MakeToken.Length := L.Offset - StartAt;
  MakeToken.Line := StartLine;
  MakeToken.Column := StartColumn;
  MakeToken.NumberValue := 0;
end;

function ReadIdentifier(var L: TLexer): TToken;
var
  StartAt, StartLine, StartColumn, Off, Len: LongInt;
  Src: PChar;
begin
  StartAt := L.Offset;
  StartLine := L.Line;
  StartColumn := L.Column;
  { Т╕ло ╕дентиф╕катора - лише л╕тери, цифри й п╕дкреслення, а серед них
    нема╓ #10 ╕ #13. Тому Advance на такому символ╕ робить р╕вно "+1 до
    зсуву, +1 до стовпця", ╕ прямий крок тут н╕чого не зм╕ню╓.
    Натом╕сть зника╓ другий At ╕ друга перев╕рка меж на кожен символ:
    цей цикл - найгаряч╕ше м╕сце лексера (18,5 % часу розбору за gprof).
    Меж╕ перев╕ря╓ умова циклу, а Source = nil да╓ порожн╕й цикл - так
    само, як At повертав #0 ╕ IsIdentifierPart його не приймала.
    Покажчик, зсув ╕ довжину беремо в локальн╕ перед циклом: у т╕л╕ циклу
    нема╓ виклик╕в, як╕ могли б зм╕нити L, тож повторне читання
    L.Source/L.Offset/L.SourceLength з запису на кожен байт н╕чого не
    давало. Стовпець дода╓мо одним додаванням у к╕нц╕: у т╕л╕
    ╕дентиф╕катора нема╓ #10 ╕ #13, тож Advance додав би р╕вно ст╕льки
    одиниць, ск╕льки байт╕в проковтнув цикл. }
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
  ReadIdentifier := MakeToken(L, KeywordKind(L, StartAt, L.Offset - StartAt),
    StartAt, StartLine, StartColumn);
  if (ReadIdentifier.Kind = tkAsm) and not L.AsmModeIntel then
    ReadIdentifier.Kind := tkForbidden;
end;

function ReadInteger(var L: TLexer): TToken;
var
  StartAt, StartLine, StartColumn, Base, Digit, Probe: LongInt;
  Value: QWord;
  C: Char;
  HasDigit, KeepReading: Boolean;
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
    { В╕с╕мковий л╕терал: &755 - це 493. Саме ним kistochka.lpr
      ставить права на образ, ╕ через нього саморозб╕р упирався
      в рядок 527. }
    Base := 8;
    Advance(L);
  end
  else
  begin
    { Free Pascal also accepts hexadecimal literals with an H suffix, e.g. 70h. }
    Probe := 0;
    while IsHexDigit(At(L, Probe)) do
      Inc(Probe);
    if (At(L, Probe) = 'h') or (At(L, Probe) = 'H') then
      Base := 16;
  end;

  Value := 0;
  HasDigit := False;
  KeepReading := True;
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
        { У в╕с╕мков╕й баз╕ 8 ╕ 9 - уже не цифри. }
        if (Base = 8) and (Digit > 7) then
          KeepReading := False;
      end
      else
        KeepReading := False;
    end;

    if KeepReading then
    begin
      HasDigit := True;
      if Value > (QWord($FFFFFFFFFFFFFFFF) - QWord(Digit)) div QWord(Base) then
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

  ReadInteger := MakeToken(L, tkInteger, StartAt, StartLine, StartColumn);
  ReadInteger.NumberValue := Value;
  if L.Error <> leNone then
    ReadInteger.Kind := tkInvalid;
end;

{ Ск╕льки символ╕в у л╕терал╕, що почина╓ться з лапки у позиц╕╖ Start (подво╓на
  лапка це один символ); -1, якщо рядок об╕рвано до закрито╖ лапки. }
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

{ Рядковий л╕терал: не один символ. Значення не розбира╓ться: токен лише
  познача╓ д╕апазон тексту, а кодогенератор поки що його в╕дхиля╓. }
function ReadString(var L: TLexer): TToken;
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
  ReadString := MakeToken(L, tkString, StartAt, StartLine, StartColumn);
end;

function ReadCharacter(var L: TLexer): TToken;
var
  StartAt, StartLine, StartColumn: LongInt;
  Value: QWord;
begin
  StartAt := L.Offset;
  StartLine := L.Line;
  StartColumn := L.Column;
  if (QuotedLength(L, L.Offset) <> 1) and (QuotedLength(L, L.Offset) >= 0) then
  begin
    ReadCharacter := ReadString(L);
    Exit;
  end;
  Advance(L);

  if L.Offset >= L.SourceLength then
  begin
    SetLexError(L, leUnterminatedCharacter);
    ReadCharacter := MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn);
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
      ReadCharacter := MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn);
      Exit;
    end;
  end
  else
  begin
    if (At(L, 0) = #10) or (At(L, 0) = #13) then
    begin
      SetLexError(L, leBadCharacterLiteral);
      ReadCharacter := MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn);
      Exit;
    end;
    Value := Ord(At(L, 0));
    Advance(L);
  end;

  if At(L, 0) <> '''' then
  begin
    SetLexError(L, leBadCharacterLiteral);
    ReadCharacter := MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn);
    Exit;
  end;
  Advance(L);
  ReadCharacter := MakeToken(L, tkCharacter, StartAt, StartLine, StartColumn);
  ReadCharacter.NumberValue := Value;
end;

function LexerNext(var L: TLexer): TToken;
var
  C: Char;
  StartAt, StartLine, StartColumn: LongInt;
begin
  LexerNext.Kind := tkInvalid;
  LexerNext.Offset := L.Offset;
  LexerNext.Length := 0;
  LexerNext.Line := L.Line;
  LexerNext.Column := L.Column;
  LexerNext.NumberValue := 0;

  if L.Error <> leNone then
  begin
    LexerNext.Offset := L.ErrorOffset;
    LexerNext.Line := L.ErrorLine;
    LexerNext.Column := L.ErrorColumn;
    Exit;
  end;

  SkipTrivia(L);
  if L.Error <> leNone then
  begin
    LexerNext.Offset := L.ErrorOffset;
    LexerNext.Line := L.ErrorLine;
    LexerNext.Column := L.ErrorColumn;
    Exit;
  end;

  if (L.Offset >= L.SourceLength) and (L.IfDepth <> 0) then
  begin
    SetLexError(L, leCompilerDirective);        { IFDEF без ENDIF }
    L.IfDepth := 0;
  end;
  if L.Error <> leNone then
  begin
    LexerNext.Kind := tkInvalid;
    LexerNext.Offset := L.ErrorOffset;
    LexerNext.Line := L.ErrorLine;
    LexerNext.Column := L.ErrorColumn;
    Exit;
  end;
  if L.Offset >= L.SourceLength then
  begin
    LexerNext.Kind := tkEof;
    LexerNext.Offset := L.Offset;
    LexerNext.Line := L.Line;
    LexerNext.Column := L.Column;
    Exit;
  end;

  StartAt := L.Offset;
  StartLine := L.Line;
  StartColumn := L.Column;
  C := At(L, 0);

  if IsIdentifierStart(C) then
  begin
    LexerNext := ReadIdentifier(L);
    Exit;
  end;
  if IsDigit(C) or (C = '$') or (C = '&') then
  begin
    LexerNext := ReadInteger(L);
    Exit;
  end;
  if C = '''' then
  begin
    LexerNext := ReadCharacter(L);
    Exit;
  end;
  if C = '#' then
  begin
    { Код символу: #10, #$0A. Лише одиничний код 0..255. }
    Advance(L);
    if not (IsDigit(At(L, 0)) or (At(L, 0) = '$')) then
    begin
      SetLexError(L, leBadCharacterLiteral);
      LexerNext := MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn);
      Exit;
    end;
    LexerNext := ReadInteger(L);
    if (LexerNext.Kind = tkInteger) and (LexerNext.NumberValue <= 255) then
    begin
      LexerNext.Kind := tkCharacter;
      LexerNext.Offset := StartAt;
      LexerNext.Length := L.Offset - StartAt;
      LexerNext.Line := StartLine;
      LexerNext.Column := StartColumn;
    end
    else
    begin
      SetLexError(L, leBadCharacterLiteral);
      LexerNext := MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn);
    end;
    Exit;
  end;

  Advance(L);
  case C of
    '+': LexerNext := MakeToken(L, tkPlus, StartAt, StartLine, StartColumn);
    '-': LexerNext := MakeToken(L, tkMinus, StartAt, StartLine, StartColumn);
    '*': LexerNext := MakeToken(L, tkStar, StartAt, StartLine, StartColumn);
    '/': LexerNext := MakeToken(L, tkSlash, StartAt, StartLine, StartColumn);
    '=': LexerNext := MakeToken(L, tkEqual, StartAt, StartLine, StartColumn);
    '(': LexerNext := MakeToken(L, tkLParen, StartAt, StartLine, StartColumn);
    ')': LexerNext := MakeToken(L, tkRParen, StartAt, StartLine, StartColumn);
    '[': LexerNext := MakeToken(L, tkLBracket, StartAt, StartLine, StartColumn);
    ']': LexerNext := MakeToken(L, tkRBracket, StartAt, StartLine, StartColumn);
    '^': LexerNext := MakeToken(L, tkCaret, StartAt, StartLine, StartColumn);
    '@': LexerNext := MakeToken(L, tkAt, StartAt, StartLine, StartColumn);
    ',': LexerNext := MakeToken(L, tkComma, StartAt, StartLine, StartColumn);
    ';': LexerNext := MakeToken(L, tkSemicolon, StartAt, StartLine, StartColumn);
    ':':
      begin
        if At(L, 0) = '=' then
        begin
          Advance(L);
          LexerNext := MakeToken(L, tkAssign, StartAt, StartLine, StartColumn);
        end
        else
          LexerNext := MakeToken(L, tkColon, StartAt, StartLine, StartColumn);
      end;
    '.':
      begin
        if At(L, 0) = '.' then
        begin
          Advance(L);
          LexerNext := MakeToken(L, tkRange, StartAt, StartLine, StartColumn);
        end
        else
          LexerNext := MakeToken(L, tkDot, StartAt, StartLine, StartColumn);
      end;
    '<':
      begin
        if At(L, 0) = '=' then
        begin
          Advance(L);
          LexerNext := MakeToken(L, tkLessEqual, StartAt, StartLine, StartColumn);
        end
        else if At(L, 0) = '>' then
        begin
          Advance(L);
          LexerNext := MakeToken(L, tkNotEqual, StartAt, StartLine, StartColumn);
        end
        else
          LexerNext := MakeToken(L, tkLess, StartAt, StartLine, StartColumn);
      end;
    '>':
      begin
        if At(L, 0) = '=' then
        begin
          Advance(L);
          LexerNext := MakeToken(L, tkGreaterEqual, StartAt, StartLine, StartColumn);
        end
        else
          LexerNext := MakeToken(L, tkGreater, StartAt, StartLine, StartColumn);
      end;
  else
    begin
      { A byte-oriented, ASCII-only grammar is intentional in the first lexer. }
      SetLexError(L, leUnexpectedCharacter);
      L.ErrorOffset := StartAt;
      L.ErrorLine := StartLine;
      L.ErrorColumn := StartColumn;
      LexerNext := MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn);
    end;
  end;
end;

end.
