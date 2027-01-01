{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Звірка: чи посилання в GRAMMAR.md ведуть на справжні процедури розбору.
  Читає tools/pascal/kistochka/GRAMMAR.md, витягує пари
  `ParseX` (`kistochka_parser.pas:NNNN`) і звіряє з рядками, де насправді
  оголошені ці процедури. Код виходу 1, якщо хоч одне посилання хибне. }
program grammar_check;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils;

const
  MaxBuffer = 1024 * 1024;
  MaxQuestionMarkRun = 8;

type
  TText = record
    Data: array[0..MaxBuffer - 1] of Char;
    Len: LongInt;
  end;

  TRef = record
    Name: ShortString;
    Line: LongInt;
  end;

var
  Grammar, Parser: TText;
  Refs: array[0..255] of TRef;
  RefCount: LongInt;
  Defs: array[0..255] of TRef;
  DefCount: LongInt;
  Bad: LongInt;

{ Шлях від кореня репозиторію або від tools/pascal - дивлячись, звідки
  запустили. Makefile кличе чекер із tools/pascal, тому шлях мусить бути
  однаковий в обох випадках. }
function ExistingPath(const Path: string): string;
begin
  if FileExists(Path) then
    ExistingPath := Path
  else if FileExists('tools/pascal/' + Path) then
    ExistingPath := 'tools/pascal/' + Path
  else
    ExistingPath := Path;
end;

procedure Load(const Path: string; var T: TText);
var
  F: File;
  Got: LongInt;
begin
  T.Len := 0;
  Assign(F, Path);
  {$I-}
  Reset(F, 1);
  {$I+}
  if IOResult <> 0 then
  begin
    WriteLn('FAIL: не читається ', Path);
    Halt(1);
  end;
  BlockRead(F, T.Data, MaxBuffer, Got);
  Close(F);
  if Got < 0 then Got := 0;
  T.Len := Got;
end;

function At(const T: TText; I: LongInt): Char;
begin
  if (I >= 0) and (I < T.Len) then
    At := T.Data[I]
  else
    At := #0;
end;

function StartsAt(const T: TText; I: LongInt; const S: string): Boolean;
var
  K: LongInt;
begin
  StartsAt := True;
  for K := 1 to Length(S) do
    if At(T, I + K - 1) <> S[K] then
    begin
      StartsAt := False;
      Exit;
    end;
end;

function IsIdentChar(C: Char): Boolean;
begin
  IsIdentChar := ((C >= 'A') and (C <= 'Z')) or ((C >= 'a') and (C <= 'z')) or
            ((C >= '0') and (C <= '9')) or (C = '_');
end;

function LineAt(const T: TText; Pos: LongInt): LongInt;
var
  I: LongInt;
begin
  LineAt := 1;
  for I := 0 to Pos - 1 do
    if T.Data[I] = #10 then
      Inc(LineAt);
end;

{ Довга серія '?' не є синтаксисом: це ознака, що кирилицю замінили
  заповнювачами під час хибного перетворення кодування. }
function HasQuestionMarkPlaceholder(const T: TText;
  var MarkLine: LongInt): Boolean;
var
  I, RunStart, RunLength: LongInt;
begin
  HasQuestionMarkPlaceholder := False;
  MarkLine := 0;
  RunStart := 0;
  RunLength := 0;
  for I := 0 to T.Len - 1 do
  begin
    if T.Data[I] = '?' then
    begin
      if RunLength = 0 then
        RunStart := I;
      Inc(RunLength);
      if RunLength >= MaxQuestionMarkRun then
      begin
        MarkLine := LineAt(T, RunStart);
        HasQuestionMarkPlaceholder := True;
        Exit;
      end;
    end
    else
      RunLength := 0;
  end;
end;

{ Перевіряємо і поріг, і номер рядка на синтетичному фрагменті.
  Для тимчасових байтів використовуємо буфер Parser до завантаження файлу. }
procedure TestQuestionMarkGuard;
var
  I, MarkLine: LongInt;
begin
  Parser.Len := 9;
  Parser.Data[0] := 'x';
  Parser.Data[1] := #10;
  for I := 2 to 8 do
    Parser.Data[I] := '?';
  if HasQuestionMarkPlaceholder(Parser, MarkLine) then
  begin
    WriteLn('FAIL: захист відхилив серію коротшу за поріг');
    Halt(1);
  end;

  Parser.Len := 10;
  for I := 2 to 9 do
    Parser.Data[I] := '?';
  if (not HasQuestionMarkPlaceholder(Parser, MarkLine)) or (MarkLine <> 2) then
  begin
    WriteLn('FAIL: захист не знайшов пошкоджений рядок');
    Halt(1);
  end;
  Parser.Len := 0;
end;

{ Посилання "`ParseX` (`kistochka_parser.pas:NNNN`)" у документі. }
procedure CollectRefs(const T: TText);
var
  I, J: LongInt;
  Name: ShortString;
  Num: LongInt;
begin
  RefCount := 0;
  I := 0;
  while I < T.Len - 1 do
  begin
    { ім'я в лапках: "`ParseX`" }
    if (At(T, I) = '`') and StartsAt(T, I + 1, 'Parse') then
    begin
      J := I + 1;
      Name := '';
      while IsIdentChar(At(T, J)) and (Length(Name) < 120) do
      begin
        Name := Name + At(T, J);
        Inc(J);
      end;
      { далі - "` (`kistochka_parser.pas:NNNN`)" }
      while (J < T.Len) and ((At(T, J) = '`') or (At(T, J) = ' ')) do
        Inc(J);
      if At(T, J) = '(' then
        Inc(J);
      if At(T, J) = '`' then
        Inc(J);
      Num := 0;
      if StartsAt(T, J, 'kistochka_parser.pas:') then
      begin
        Inc(J, Length('kistochka_parser.pas:'));
        while (At(T, J) >= '0') and (At(T, J) <= '9') do
        begin
          Num := Num * 10 + (Ord(At(T, J)) - Ord('0'));
          Inc(J);
        end;
      end;
      if (Num > 0) and (Length(Name) > 5) then
      begin
        if RefCount <= High(Refs) then
        begin
          Refs[RefCount].Name := Name;
          Refs[RefCount].Line := Num;
          Inc(RefCount);
        end;
      end;
      I := J;
    end
    else
      Inc(I);
  end;
end;

{ Оголошення procedure ParseX у парсері. }
procedure CollectDefs(const T: TText);
var
  I, J: LongInt;
  Name: ShortString;
begin
  DefCount := 0;
  I := 0;
  while I < T.Len do
  begin
    if ((I = 0) or (At(T, I - 1) = #10)) and StartsAt(T, I, 'procedure Parse') then
    begin
      J := I + Length('procedure ');
      Name := '';
      while IsIdentChar(At(T, J)) and (Length(Name) < 120) do
      begin
        Name := Name + At(T, J);
        Inc(J);
      end;
      if DefCount <= High(Defs) then
      begin
        Defs[DefCount].Name := Name;
        Defs[DefCount].Line := LineAt(T, I);
        Inc(DefCount);
      end;
      I := J;
    end
    else
      Inc(I);
  end;
end;

function DefLine(const Name: ShortString): LongInt;
var
  K: LongInt;
begin
  DefLine := -1;
  { останнє оголошення - тіло процедури; попереднє може бути forward }
  for K := 0 to DefCount - 1 do
    if Defs[K].Name = Name then
      DefLine := Defs[K].Line;
end;

function RefCountOf(const Name: ShortString): LongInt;
var
  K: LongInt;
begin
  RefCountOf := 0;
  for K := 0 to RefCount - 1 do
    if Refs[K].Name = Name then
      Inc(RefCountOf);
end;

var
  K, Real, BadLine: LongInt;
begin
  Load(ExistingPath('kistochka/GRAMMAR.md'), Grammar);
  TestQuestionMarkGuard;
  if HasQuestionMarkPlaceholder(Grammar, BadLine) then
  begin
    WriteLn('FAIL: GRAMMAR.md:', BadLine,
      ' - серія з 8+ символів "?"; імовірне пошкодження кодування');
    Halt(1);
  end;
  Load(ExistingPath('kistochka/kistochka_parser.pas'), Parser);
  CollectRefs(Grammar);
  CollectDefs(Parser);

  if RefCount = 0 then
  begin
    WriteLn('FAIL: у GRAMMAR.md не знайдено жодного посилання');
    Halt(1);
  end;
  if DefCount = 0 then
  begin
    WriteLn('FAIL: у парсері не знайдено жодного procedure Parse*');
    Halt(1);
  end;

  Bad := 0;
  for K := 0 to RefCount - 1 do
  begin
    Real := DefLine(Refs[K].Name);
    if Real < 0 then
    begin
      WriteLn('FAIL: ', Refs[K].Name, ' - у парсері такої процедури немає');
      Inc(Bad);
    end
    else if Real <> Refs[K].Line then
    begin
      WriteLn('FAIL: ', Refs[K].Name, ' - документ каже :', Refs[K].Line,
        ', а в коді :', Real);
      Inc(Bad);
    end;
  end;

  for K := 0 to DefCount - 1 do
    if RefCountOf(Defs[K].Name) = 0 then
    begin
      WriteLn('FAIL: ', Defs[K].Name, ' (:', Defs[K].Line, ') - немає в GRAMMAR.md');
      Inc(Bad);
    end;

  WriteLn('GRAMMAR_CHECK: посилань ', RefCount, ', процедур ', DefCount,
    ', розбіжностей ', Bad);
  if Bad > 0 then
    Halt(1);
end.
