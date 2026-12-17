{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вимір відхилення від «простої підмножини» Паскаля.

  Ідея: системний код має обходитися без класів, винятків,
  керованих рядків і динамічних масивів — щоб компілятор не
  підставляв за тебе прихований рантайм.

  Поточний код цьому не відповідає. Тому тут не заборона, а
  ратчет: числа зафіксовані в pascal-subset-baseline.txt, і
  перевірка падає, якщо якесь із них ВИРОСЛО. Зменшувати можна
  завжди.

  Використання: wsm-pascal-subset КАТАЛОГ БАЗОВИЙ_ПЕРЕЛІК }

program wsm_pascal_subset;

{$mode objfpc}{$H+}{$codepage utf8}

uses
  SysUtils;

const
  { Порядок і назви мусять збігатися з базовим переліком. }
  MAXK = 5;
  Keys: array[0..MAXK - 1] of string =
    ('string', 'array of', 'try', 'TStringList', 'class');

type
  TCounts = array[0..MAXK - 1] of LongInt;
  TTokenKind = (tkNone, tkIdentifier, tkNumber, tkSymbol);

var
  SelfChecks, SelfFailures: LongInt;
  LexerError: Boolean;
  SR: TSearchRec;
  Current, Base: TCounts;
  k, Grew: LongInt;


function IsPascalIdentifierStart(C: Char): Boolean;
begin
  { Байти UTF-8 також є складовими ідентифікатора: не можна розривати назву,
    що випадково закінчується словом "string". }
  Result := (C in ['a'..'z', 'A'..'Z', '_']) or (Ord(C) >= $80);
end;

function IsPascalIdentifierPart(C: Char): Boolean;
begin
  Result := IsPascalIdentifierStart(C) or (C in ['0'..'9']);
end;

function IsPascalDigit(C: Char): Boolean;
begin
  Result := C in ['0'..'9'];
end;

{ Читає один токен Паскаля. Коментарі й рядкові літерали пропускаються, а не
  токенізуються, тож їхній вміст неможливо сплутати з назвою типу. }
function NextPascalToken(const Source: RawByteString; var Position: LongInt;
  out Token: string; out Kind: TTokenKind): Boolean;
var
  C: Char;
  Start, Depth: LongInt;
  Closed: Boolean;
  CommentStack: array[0..255] of Byte;
begin
  if LexerError then
    Exit(False);
  Token := '';
  Kind := tkNone;
  while Position <= Length(Source) do
  begin
    C := Source[Position];
    if C <= ' ' then
    begin
      Inc(Position);
      Continue;
    end;

    { Однорядкові коментарі // }
    if (C = '/') and (Position < Length(Source)) and
       (Source[Position + 1] = '/') then
    begin
      while (Position <= Length(Source)) and
            not (Source[Position] in [#10, #13]) do
        Inc(Position);
      Continue;
    end;

    { Коментарі можуть вкладатися, але переповнення стека й незакритий
      коментар є лексичною помилкою: не можна тихо пропускати решту файла. }
    if (C = '{') or ((C = '(') and (Position < Length(Source)) and
                     (Source[Position + 1] = '*')) then
    begin
      Depth := 1;
      if C = '{' then
      begin
        CommentStack[0] := 1;
        Inc(Position);
      end
      else
      begin
        CommentStack[0] := 2;
        Inc(Position, 2);
      end;

      while (Position <= Length(Source)) and (Depth > 0) do
      begin
        if Source[Position] = '{' then
        begin
          if Depth > High(CommentStack) then
          begin
            LexerError := True;
            Position := Length(Source) + 1;
            Exit(False);
          end;
          CommentStack[Depth] := 1;
          Inc(Depth);
          Inc(Position);
        end
        else if (Source[Position] = '(') and
                (Position < Length(Source)) and
                (Source[Position + 1] = '*') then
        begin
          if Depth > High(CommentStack) then
          begin
            LexerError := True;
            Position := Length(Source) + 1;
            Exit(False);
          end;
          CommentStack[Depth] := 2;
          Inc(Depth);
          Inc(Position, 2);
        end
        else if (Source[Position] = '}') and
                (CommentStack[Depth - 1] = 1) then
        begin
          Dec(Depth);
          Inc(Position);
        end
        else if (Source[Position] = '*') and
                (Position < Length(Source)) and
                (Source[Position + 1] = ')') and
                (CommentStack[Depth - 1] = 2) then
        begin
          Dec(Depth);
          Inc(Position, 2);
        end
        else
          Inc(Position);
      end;
      if Depth > 0 then
      begin
        LexerError := True;
        Position := Length(Source) + 1;
        Exit(False);
      end;
      Continue;
    end;

    { У рядкових літералах Паскаля подвоєний апостроф означає один апостроф. }
    if C = #39 then
    begin
      Closed := False;
      Inc(Position);
      while Position <= Length(Source) do
      begin
        if Source[Position] = #39 then
        begin
          if (Position < Length(Source)) and
             (Source[Position + 1] = #39) then
            Inc(Position, 2)
          else
          begin
            Inc(Position);
            Closed := True;
            Break;
          end;
        end
        else
          Inc(Position);
      end;
      if not Closed then
      begin
        LexerError := True;
        Position := Length(Source) + 1;
        Exit(False);
      end;
      Continue;
    end;

    if IsPascalIdentifierStart(C) then
    begin
      Start := Position;
      Inc(Position);
      while (Position <= Length(Source)) and
            IsPascalIdentifierPart(Source[Position]) do
        Inc(Position);
      Token := LowerCase(Copy(Source, Start, Position - Start));
      Kind := tkIdentifier;
      Exit(True);
    end;

    if IsPascalDigit(C) then
    begin
      Start := Position;
      Inc(Position);
      while (Position <= Length(Source)) and
            IsPascalDigit(Source[Position]) do
        Inc(Position);
      Token := Copy(Source, Start, Position - Start);
      Kind := tkNumber;
      Exit(True);
    end;

    Token := C;
    if (C = ':') and (Position < Length(Source)) and
       (Source[Position + 1] = '=') then
    begin
      Token := ':=';
      Inc(Position, 2);
    end
    else
      Inc(Position);
    Kind := tkSymbol;
    Exit(True);
  end;
  Result := False;
end;

{ Розпізнає обмежені рядки лише як послідовність токенів у позиції типу.
  Ознака секції типів не дає сплутати константний вираз після "=" із псевдонімом типу. }
{ Межа типу в Паскалі — константний вираз, а не обов'язково десятковий
  літерал: у проєкті є назви на кшталт ActionIdentifierMax та IconSize.
  Приймає непорожній збалансований вираз у першій парі квадратних дужок,
  але відхиляє порожній або незавершений суфікс. }
function HasBoundedStringSuffix(const Source: RawByteString;
  StartAt: LongInt): Boolean;
var
  ScanPosition, BracketDepth, ParenDepth: LongInt;
  Token: string;
  Kind: TTokenKind;
  HasValue: Boolean;
begin
  Result := False;
  ScanPosition := StartAt;
  if not NextPascalToken(Source, ScanPosition, Token, Kind) then
    Exit;
  if (Kind <> tkSymbol) or (Token <> '[') then
    Exit;

  BracketDepth := 1;
  ParenDepth := 0;
  HasValue := False;

  while NextPascalToken(Source, ScanPosition, Token, Kind) do
  begin
    if Kind = tkSymbol then
    begin
      if Token = '[' then
        Inc(BracketDepth)
      else if Token = ']' then
      begin
        Dec(BracketDepth);
        if BracketDepth = 0 then
        begin
          Result := HasValue and (ParenDepth = 0);
          Exit;
        end;
        if BracketDepth < 0 then
          Exit;
      end
      else if Token = '(' then
        Inc(ParenDepth)
      else if Token = ')' then
      begin
        Dec(ParenDepth);
        if ParenDepth < 0 then
          Exit;
      end
      else if Token = ';' then
        Exit
      else if (Token = ',') and (BracketDepth = 1) and
              (ParenDepth = 0) then
        Exit;
    end;

    if Kind in [tkIdentifier, tkNumber] then
      HasValue := True;
  end;
end;

{ Обмежені рядки рахує лише там, де синтаксис Паскаля очікує тип.
  Той самий лексер пропускає коментарі й літерали з обох боків
  віднімання у ратчеті. }
function CountBoundedString(const Text: RawByteString): LongInt;
var
  Position: LongInt;
  Token, Previous, Previous2: string;
  Kind, PreviousKind, Previous2Kind: TTokenKind;
  TypeContext, InTypeSection: Boolean;
begin
  Result := 0;
  Position := 1;
  Previous := '';
  Previous2 := '';
  PreviousKind := tkNone;
  Previous2Kind := tkNone;
  InTypeSection := False;

  while NextPascalToken(Text, Position, Token, Kind) do
  begin
    TypeContext := False;
    if PreviousKind = tkSymbol then
    begin
      TypeContext := (Previous = ':') or
        ((Previous = '=') and InTypeSection);
      if (not TypeContext) and (Previous = '^') then
        TypeContext :=
          ((Previous2Kind = tkSymbol) and (Previous2 = ':')) or
          ((Previous2Kind = tkIdentifier) and (Previous2 = 'of')) or
          (((Previous2 = '=') or (Previous2 = 'type')) and InTypeSection);
    end
    else if PreviousKind = tkIdentifier then
      TypeContext := (Previous = 'of') or
        ((Previous = 'type') and InTypeSection);

    if (Kind = tkIdentifier) and (Token = 'string') and TypeContext and
       HasBoundedStringSuffix(Text, Position) then
      Inc(Result);

    if Kind = tkIdentifier then
    begin
      if Token = 'type' then
        InTypeSection := True
      else if (Token = 'var') or (Token = 'const') or
              (Token = 'threadvar') or (Token = 'resourcestring') or
              (Token = 'begin') or (Token = 'implementation') or
              (Token = 'initialization') or (Token = 'finalization') then
        InTypeSection := False;
    end;

    Previous2 := Previous;
    Previous2Kind := PreviousKind;
    Previous := Token;
    PreviousKind := Kind;
  end;
end;

{ Цей ратчет рахує точний ідентифікатор Паскаля "string". Псевдоніми
  керованих рядків UTF8String, AnsiString, RawByteString та UnicodeString —
  окремі мовні конструкції; ця метрика навмисно не поширюється на них.
  Майбутня окрема категорія керованих рядків має визначити їх і вимірювати явно. }
function CountStringTokens(const Text: RawByteString): LongInt;
var
  Position: LongInt;
  Token: string;
  Kind: TTokenKind;
begin
  Result := 0;
  Position := 1;
  while NextPascalToken(Text, Position, Token, Kind) do
    if (Kind = tkIdentifier) and (Token = 'string') then
      Inc(Result);
end;

function CountUnboundedString(const Text: RawByteString): LongInt;
begin
  LexerError := False;
  { Обидва боки віднімання обробляє той самий лексер. Тому коментарі й
    літерали не впливають ані на кількість керованих рядків, ані на
    виключення обмежених типів. }
  Result := CountStringTokens(Text) - CountBoundedString(Text);
end;

{ Та сама умова визначає завершальний код CLI й перевіряється самотестом.
  Підрахунок токенів сам по собі не доводить, що перевищення зупиняє збірку. }
function RatchetExitCode(const Current, Baseline: TCounts): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to MAXK - 1 do
    if Current[I] > Baseline[I] then
    begin
      Result := 1;
      Exit;
    end;
end;

procedure SelfCheck(const Name: string; Ok: Boolean);
begin
  Inc(SelfChecks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    Inc(SelfFailures);
  end;
end;

function LoadRawFile(const Path: string; out Data: RawByteString): Boolean; forward;

procedure TestFileBackedRawReader;
const
  FixturePath = 'wsm-pascal-subset-utf8-fixture.tmp';
var
  Handle: File;
  Fixture, ReadBack: RawByteString;
  Written, ErrorCode, CloseCode: LongInt;
begin
  Fixture := 'var S: string[NamedBound]; // ' + #$D1#$89 + #10 +
    'const T = ' + #39 + 'string[7]' + #39 + ';';

  Assign(Handle, FixturePath);
  {$I-}
  Rewrite(Handle, 1);
  ErrorCode := IOResult;
  {$I+}
  if ErrorCode <> 0 then
  begin
    SelfCheck('file-backed UTF-8 fixture can be created', False);
    Exit;
  end;

  Written := 0;
  {$I-}
  BlockWrite(Handle, Fixture[1], Length(Fixture), Written);
  ErrorCode := IOResult;
  Close(Handle);
  CloseCode := IOResult;
  {$I+}

  if (ErrorCode <> 0) or (CloseCode <> 0) or
     (Written <> Length(Fixture)) then
  begin
    SysUtils.DeleteFile(FixturePath);
    SelfCheck('file-backed UTF-8 fixture can be written completely', False);
    Exit;
  end;

  if LoadRawFile(FixturePath, ReadBack) then
    SelfCheck('file-backed raw UTF-8 reader preserves bytes and token rules',
      (ReadBack = Fixture) and (CountBoundedString(ReadBack) = 1) and
      (CountUnboundedString(ReadBack) = 0))
  else
    SelfCheck('file-backed raw UTF-8 reader preserves bytes and token rules', False);

  SysUtils.DeleteFile(FixturePath);
end;

procedure CountOtherKeys(const Source: RawByteString; var C: TCounts); forward;

procedure RunSelfTest;
const
  Quote = #39;
var
  TestCounts, RatchetCurrent, RatchetBase: TCounts;
  k, I: LongInt;
  Fixture: RawByteString;
begin
  SelfChecks := 0;
  SelfFailures := 0;

  for k := 0 to MAXK - 1 do
  begin
    RatchetCurrent[k] := 10;
    RatchetBase[k] := 10;
  end;
  SelfCheck('ратчет приймає точну межу без зростання',
    RatchetExitCode(RatchetCurrent, RatchetBase) = 0);
  for k := 0 to MAXK - 1 do
  begin
    Inc(RatchetCurrent[k]);
    SelfCheck('ратчет відхиляє перевищення: ' + Keys[k],
      RatchetExitCode(RatchetCurrent, RatchetBase) = 1);
    Dec(RatchetCurrent[k]);
  end;

  SelfCheck('bounded type після двокрапки виключено',
    (CountBoundedString('var S: string[63];') = 1) and
    (CountUnboundedString('var S: string[63];') = 0));
  SelfCheck('named constant type bound виключено',
    (CountBoundedString('var S: string[ActionIdentifierMax];') = 1) and
    (CountUnboundedString('var S: string[ActionIdentifierMax];') = 0));
  SelfCheck('constant-expression type bound виключено',
    CountUnboundedString('type T = string[High(Byte) - 1];') = 0);
  SelfCheck('bounded type після equals у type section виключено',
    CountUnboundedString('type T = string[63];') = 0);
  SelfCheck('constant expression після equals не є type alias',
    (CountBoundedString('const S = string[63];') = 0) and
    (CountUnboundedString('const S = string[63];') = 1));
  SelfCheck('type alias bounded string після type виключено',
    CountUnboundedString('type T = type string[63];') = 0);
  SelfCheck('array of bounded string виключено',
    CountUnboundedString('var A: array of string[63];') = 0);
  SelfCheck('pointer type alias після equals виключено',
    CountUnboundedString('type P = ^string[63];') = 0);
  SelfCheck('pointer field after colon excluded',
    CountUnboundedString('var P: ^string[63];') = 0);
  SelfCheck('пробіли й перенос рядка між токенами дозволені',
    (CountBoundedString('var S: string' + #10 + ' [ 63 ];') = 1) and
    (CountUnboundedString('var S: string' + #10 + ' [ 63 ];') = 0));
  SelfCheck('коментар між токенами є пробілом',
    CountBoundedString('var S: string { довжина } [63];') = 1);
  SelfCheck('assignment expression не є type expression',
    (CountBoundedString('S := string[63];') = 0) and
    (CountUnboundedString('S := string[63];') = 1));
  SelfCheck('call expression не є type expression',
    (CountBoundedString('WriteLn(string[63]);') = 0) and
    (CountUnboundedString('WriteLn(string[63]);') = 1));
  SelfCheck('ідентифікатор mystring не є типом string',
    CountBoundedString('var mystring[63];') = 0);
  SelfCheck('UTF-8 частина імені не відділяє suffix string',
    CountBoundedString('var імstring[63];') = 0);
  SelfCheck('керований string у коді рахується',
    CountUnboundedString('var S: string;') = 1);
  SelfCheck('UTF8String alias поза точним string keyword metric',
    CountUnboundedString('var S: UTF8String;') = 0);
  SelfCheck('AnsiString alias поза точним string keyword metric',
    CountUnboundedString('var S: AnsiString;') = 0);
  SelfCheck('RawByteString alias поза точним string keyword metric',
    CountUnboundedString('var S: RawByteString;') = 0);
  SelfCheck('UnicodeString alias поза точним string keyword metric',
    CountUnboundedString('var S: UnicodeString;') = 0);
  SelfCheck('line comment повністю виключено з метрики',
    CountUnboundedString('// string[63]') = 0);
  SelfCheck('brace comment повністю виключено з метрики',
    CountUnboundedString('{ string[63] }') = 0);
  SelfCheck('paren-star comment повністю виключено з метрики',
    CountUnboundedString('(* string[63] *)') = 0);
  SelfCheck('nested comments не видають tokens',
    CountBoundedString('(* outer { string[12] } (* string[8] *) *)') = 0);
  SelfCheck('string literal не впливає на метрику',
    CountUnboundedString('const S = ' + Quote + 'string[63]' + Quote + ';') = 0);
  SelfCheck('escaped apostrophe не завершує string literal',
    CountUnboundedString('const S = ' + Quote + 'it' + Quote + Quote +
      's string[63]' + Quote + ';') = 0);
  SelfCheck('comment markers inside string literal stay literal',
    CountBoundedString('const S = ' + Quote + '(* string[63] *)' +
      Quote + ';') = 0);
  SelfCheck('comments are ignored but real managed strings remain counted',
    CountUnboundedString('{ string[63] } var S: string;') = 1);
  TestFileBackedRawReader;

  for k := 0 to MAXK - 1 do
    TestCounts[k] := 0;
  CountOtherKeys(
    'type TBytes = array of Byte; try class TStringList;' +
    ' // array of try class TStringList' + #10 +
    '{ array of try class TStringList }' + #10 +
    'const S = ' + Quote + 'array of try class TStringList' + Quote + ';',
    TestCounts);
  SelfCheck('інші конструкції рахуються як токени, не з коментарів і рядків',
    (TestCounts[1] = 1) and (TestCounts[2] = 1) and
    (TestCounts[3] = 1) and (TestCounts[4] = 1));

  for k := 0 to MAXK - 1 do
    TestCounts[k] := 0;
  CountOtherKeys(
    'MyArray of Byte; MyTry MyClass MyTStringList;',
    TestCounts);
  SelfCheck('інші конструкції не рахують частини довших ідентифікаторів',
    (TestCounts[1] = 0) and (TestCounts[2] = 0) and
    (TestCounts[3] = 0) and (TestCounts[4] = 0));

  { Стек [0..255] має вміщувати 256 одночасно відкритих коментарів;
    257-й рівень мусить зупинити ратчет, а не перетворити хвіст файла на EOF. }
  Fixture := '';
  for I := 1 to 256 do
    if Odd(I) then
      Fixture := Fixture + '(*'
    else
      Fixture := Fixture + '{';
  for I := 256 downto 1 do
    if Odd(I) then
      Fixture := Fixture + '*)'
    else
      Fixture := Fixture + '}';
  Fixture := Fixture + 'class';
  for k := 0 to MAXK - 1 do
    TestCounts[k] := 0;
  CountOtherKeys(Fixture, TestCounts);
  SelfCheck('256 рівнів вкладення проходять і токен після коментаря рахується',
    (not LexerError) and (TestCounts[4] = 1));

  Fixture := '';
  for I := 1 to 257 do
    if Odd(I) then
      Fixture := Fixture + '(*'
    else
      Fixture := Fixture + '{';
  for I := 257 downto 1 do
    if Odd(I) then
      Fixture := Fixture + '*)'
    else
      Fixture := Fixture + '}';
  Fixture := Fixture + 'class';
  for k := 0 to MAXK - 1 do
    TestCounts[k] := 0;
  CountOtherKeys(Fixture, TestCounts);
  SelfCheck('257-й рівень вкладення відхиляється, а не приховує хвіст файла',
    LexerError and (TestCounts[4] = 0));
  SelfCheck('string-ратчет також відхиляє джерело з переповненим коментарем',
    (CountUnboundedString(Fixture) = 0) and LexerError);

  Fixture := 'const S = ' + Quote + 'незакритий class string';
  for k := 0 to MAXK - 1 do
    TestCounts[k] := 0;
  CountOtherKeys(Fixture, TestCounts);
  SelfCheck('незакритий рядковий літерал відхиляє і приховує хвостовий токен',
    LexerError and (TestCounts[4] = 0));
  SelfCheck('string-ратчет також відхиляє незакритий рядковий літерал',
    (CountUnboundedString(Fixture) = 0) and LexerError);

  WriteLn('Pascal subset lexer: ', SelfChecks, ' checks, ', SelfFailures, ' failures');
  if SelfFailures > 0 then
  begin
    WriteLn('PASCAL_SUBSET_LEXER=FAIL');
    Halt(1);
  end;
  WriteLn('PASCAL_SUBSET_LEXER=PASS');
end;

{ Читає файли як байти. Інструмент навмисно не залежить від менеджера
  Unicode-рядків: джерела й базовий перелік є послідовностями байтів UTF-8. }
function LoadRawFile(const Path: string; out Data: RawByteString): Boolean;
var
  FileHandle: File;
  ErrorCode, CloseCode, FileLength, ReadLength: LongInt;
begin
  Data := '';
  Result := False;
  Assign(FileHandle, Path);
  {$I-}
  Reset(FileHandle, 1);
  ErrorCode := IOResult;
  {$I+}
  if ErrorCode <> 0 then
    Exit;

  FileLength := System.FileSize(FileHandle);
  if FileLength < 0 then
  begin
    {$I-}
    Close(FileHandle);
    {$I+}
    Exit;
  end;

  SetLength(Data, FileLength);
  ReadLength := 0;
  if FileLength > 0 then
  begin
    {$I-}
    BlockRead(FileHandle, Data[1], FileLength, ReadLength);
    ErrorCode := IOResult;
    {$I+}
    if (ErrorCode <> 0) or (ReadLength <> FileLength) then
    begin
      {$I-}
      Close(FileHandle);
      {$I+}
      Data := '';
      Exit;
    end;
  end;

  {$I-}
  Close(FileHandle);
  CloseCode := IOResult;
  {$I+}
  Result := CloseCode = 0;
  if not Result then
    Data := '';
end;

procedure CountOtherKeys(const Source: RawByteString; var C: TCounts);
var
  Position, k: LongInt;
  Token, Previous: string;
  Kind, PreviousKind: TTokenKind;
begin
  LexerError := False;
  Position := 1;
  Previous := '';
  PreviousKind := tkNone;
  while NextPascalToken(Source, Position, Token, Kind) do
  begin
    if Kind = tkIdentifier then
      for k := 0 to MAXK - 1 do
      begin
        if Keys[k] = 'array of' then
        begin
          if (PreviousKind = tkIdentifier) and (Previous = 'array') and
             (Token = 'of') then
            Inc(C[k]);
        end
        else if (Keys[k] <> 'string') and
                (Token = LowerCase(Keys[k])) then
          Inc(C[k]);
      end;

    Previous := Token;
    PreviousKind := Kind;
  end;
end;

function CountInFile(const Path: string; var C: TCounts): Boolean;
var
  SourceText: RawByteString;
  k: LongInt;
begin
  if not LoadRawFile(Path, SourceText) then
    Exit(False);
  CountOtherKeys(SourceText, C);
  if LexerError then
    Exit(False);
  for k := 0 to MAXK - 1 do
    if Keys[k] = 'string' then
      Inc(C[k], CountUnboundedString(SourceText));
  Result := not LexerError;
end;

function LoadBaseline(const Path: string; out Baseline: TCounts): Boolean;
var
  Source: RawByteString;
  Line, KeyText, ValueText: RawByteString;
  Position, LineStart, SourceLength, EqualAt, k: LongInt;
begin
  for k := 0 to MAXK - 1 do
    Baseline[k] := 0;
  if not LoadRawFile(Path, Source) then
    Exit(False);

  SourceLength := Length(Source);
  Position := 1;
  LineStart := 1;
  while Position <= SourceLength + 1 do
  begin
    if (Position > SourceLength) or
       (Source[Position] in [#10, #13]) then
    begin
      Line := Trim(Copy(Source, LineStart, Position - LineStart));
      EqualAt := Pos('=', Line);
      if EqualAt > 0 then
      begin
        KeyText := Trim(Copy(Line, 1, EqualAt - 1));
        ValueText := Trim(Copy(Line, EqualAt + 1, Length(Line)));
        for k := 0 to MAXK - 1 do
          if KeyText = Keys[k] then
            Baseline[k] := StrToIntDef(ValueText, 0);
      end;

      if (Position <= SourceLength) and (Source[Position] = #13) and
         (Position < SourceLength) and (Source[Position + 1] = #10) then
        Inc(Position);
      LineStart := Position + 1;
    end;
    Inc(Position);
  end;
  Result := True;
end;


begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
  begin
    RunSelfTest;
    Halt(0);
  end;

  if ParamCount < 2 then
  begin
    WriteLn('Використання: wsm-pascal-subset КАТАЛОГ БАЗОВИЙ_ПЕРЕЛІК');
    Halt(2);
  end;

  for k := 0 to MAXK - 1 do Current[k] := 0;

  if FindFirst(IncludeTrailingPathDelimiter(ParamStr(1)) + '*.pas', faAnyFile, SR) = 0 then
  try
    repeat
      if (SR.Attr and faDirectory) = 0 then
        if not CountInFile(IncludeTrailingPathDelimiter(ParamStr(1)) + SR.Name, Current) then
        begin
          WriteLn('::error::не вдалося прочитати або лексично розібрати Pascal source: ', SR.Name);
          Halt(1);
        end;
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;

  { Базовий перелік: рядки виду "string=1407". }
  if not LoadBaseline(ParamStr(2), Base) then
  begin
    WriteLn('::error::не вдалося прочитати subset baseline');
    Halt(1);
  end;

  Grew := RatchetExitCode(Current, Base);
  for k := 0 to MAXK - 1 do
  begin
    WriteLn(Keys[k], ' ', Current[k], ' (база ', Base[k], ')');
    if Current[k] > Base[k] then
      WriteLn('::error::', Keys[k], ' стало більше за базу (',
        Current[k], ' > ', Base[k], ') — підмножина має лише звужуватися');
  end;

  if Grew <> 0 then Halt(1);
  WriteLn('підмножина: відхилення не зросло');
end.
