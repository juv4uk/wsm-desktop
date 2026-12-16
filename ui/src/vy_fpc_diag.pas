{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Мінімальний розбір діагностик зовнішнього FPC.
  Формат FPC: шлях(рядок,стовпець) Рівень: повідомлення.
  Текст шляху не нормалізуємо й не перекодовуємо: UTF-8/кирилиця лишаються
  такими, якими їх надрукував компілятор. Це не Pascal source parser.
}
unit vy_fpc_diag;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

type
  TFpcDiagKind = (fdkError, fdkFatal, fdkWarning, fdkNote, fdkHint);

  TFpcDiagnostic = record
    FileName: UTF8String;
    Line: LongInt;       { 1-based }
    Column: LongInt;     { 1-based; 0 якщо FPC не надрукував стовпець }
    Kind: TFpcDiagKind;
    MessageText: UTF8String;
  end;

function FpcDiagnosticParseLine(const Text: UTF8String; out Item: TFpcDiagnostic): Boolean;
function FpcDiagnosticKindName(Kind: TFpcDiagKind): UTF8String;

implementation

function TrimAscii(const S: UTF8String): UTF8String;
var
  A, B: LongInt;
begin
  A := 1;
  B := Length(S);
  while (A <= B) and (S[A] in [' ', #9, #13]) do Inc(A);
  while (B >= A) and (S[B] in [' ', #9, #13]) do Dec(B);
  Result := Copy(S, A, B - A + 1);
end;

function ParsePositive(const S: UTF8String; out Value: LongInt): Boolean;
var
  I, Digit: LongInt;
begin
  Value := 0;
  Result := S <> '';
  if not Result then Exit;
  for I := 1 to Length(S) do
  begin
    if not (S[I] in ['0'..'9']) then Exit(False);
    Digit := Ord(S[I]) - Ord('0');
    if Value > High(LongInt) div 10 then Exit(False);
    if (Value = High(LongInt) div 10) and (Digit > High(LongInt) mod 10) then Exit(False);
    Value := Value * 10 + Digit;
  end;
  Result := Value > 0;
end;

function ParseLocation(const S: UTF8String; out LineNo, ColumnNo: LongInt): Boolean;
var
  P: LongInt;
begin
  P := Pos(',', S);
  if P = 0 then
  begin
    ColumnNo := 0;
    Result := ParsePositive(TrimAscii(S), LineNo);
  end
  else
    Result := ParsePositive(TrimAscii(Copy(S, 1, P - 1)), LineNo) and
      ParsePositive(TrimAscii(Copy(S, P + 1, Length(S))), ColumnNo);
end;

function ParseKind(const S: UTF8String; out Kind: TFpcDiagKind): Boolean;
var
  W: string;
  I: LongInt;
begin
  W := S;
  for I := 1 to Length(W) do
    if W[I] in ['A'..'Z'] then
      W[I] := Chr(Ord(W[I]) + Ord('a') - Ord('A'));
  if W = 'error' then Kind := fdkError
  else if W = 'fatal' then Kind := fdkFatal
  else if W = 'warning' then Kind := fdkWarning
  else if W = 'note' then Kind := fdkNote
  else if W = 'hint' then Kind := fdkHint
  else Exit(False);
  Result := True;
end;

function FpcDiagnosticParseLine(const Text: UTF8String; out Item: TFpcDiagnostic): Boolean;
var
  S, Tail, Level, Location, Candidate: UTF8String;
  ClosePos, OpenPos, ColonPos: LongInt;
begin
  Item.FileName := '';
  Item.Line := 0;
  Item.Column := 0;
  Item.Kind := fdkError;
  Item.MessageText := '';
  Result := False;

  S := Text;
  while (Length(S) > 0) and (S[Length(S)] in [#10, #13]) do
    Delete(S, Length(S), 1);
  if S = '' then Exit;

  { Діагностика може містити дужки в самому повідомленні. Тому шукаємо
    останню ')' після якої стоїть саме рівень FPC, а не просто останню ')'. }
  ClosePos := Length(S);
  while ClosePos > 0 do
  begin
    if S[ClosePos] = ')' then
    begin
      Tail := TrimAscii(Copy(S, ClosePos + 1, Length(S)));
      ColonPos := Pos(':', Tail);
      if ColonPos > 0 then
      begin
        Level := TrimAscii(Copy(Tail, 1, ColonPos - 1));
        if ParseKind(Level, Item.Kind) then Break;
      end;
    end;
    Dec(ClosePos);
  end;
  if ClosePos = 0 then Exit;
  Item.MessageText := TrimAscii(Copy(Tail, ColonPos + 1, Length(Tail)));

  { Шлях може містити дужки: перевіряємо кандидатів від останньої '(' назад,
    доки не знайдемо дужки з числовими координатами. }
  OpenPos := ClosePos - 1;
  while OpenPos > 0 do
  begin
    if S[OpenPos] = '(' then
    begin
      Location := Copy(S, OpenPos + 1, ClosePos - OpenPos - 1);
      if ParseLocation(Location, Item.Line, Item.Column) then
      begin
        Candidate := TrimAscii(Copy(S, 1, OpenPos - 1));
        if Candidate <> '' then
        begin
          Item.FileName := Candidate;
          Exit(True);
        end;
      end;
    end;
    Dec(OpenPos);
  end;
end;

function FpcDiagnosticKindName(Kind: TFpcDiagKind): UTF8String;
begin
  case Kind of
    fdkError: Result := 'Помилка';
    fdkFatal: Result := 'Критична';
    fdkWarning: Result := 'Попередження';
    fdkNote: Result := 'Примітка';
    fdkHint: Result := 'Підказка';
  end;
end;

end.
