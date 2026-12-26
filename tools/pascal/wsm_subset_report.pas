{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Розклад ратчета підмножини по файлах.

  Сам ратчет (wsm_pascal_subset) каже лише суму: "try 161, база 154".
  Коли сума зростає, не видно, ХТО її додав - і доводиться шукати
  вручну. Цей інструмент показує внесок кожного файлу.

  Нічого не змінює й не вирішує: тільки числа.

  Використання: wsm-subset-report КАТАЛОГ [конструкція] }

program wsm_subset_report;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, cwstring;

const
  Names: array[0..4] of string =
    ('string', 'array of', 'try', 'TStringList', 'class');

{ Рахує входження підрядка з межами слова. Дужки й пробіли
  вважаємо межами, щоб 'try' не ловився всередині 'entry'. }
function CountWord(const Text, Word: string): LongInt;
var
  P, I: LongInt;
  Before, After: Char;
  Ok: Boolean;
begin
  Result := 0;
  P := Pos(Word, Text);
  while P > 0 do
  begin
    Ok := True;
    if P > 1 then
    begin
      Before := Text[P - 1];
      if Before in ['a'..'z', 'A'..'Z', '0'..'9', '_'] then Ok := False;
    end;
    I := P + Length(Word);
    if Ok and (I <= Length(Text)) then
    begin
      After := Text[I];
      if After in ['a'..'z', 'A'..'Z', '0'..'9', '_'] then Ok := False;
    end;
    if Ok then Inc(Result);
    P := Pos(Word, Text, P + 1);
  end;
end;

type
  TRow = record
    Name: string;
    Count: LongInt;
  end;

var
  Rows: array of TRow;
  F: TStringList;
  SR: TSearchRec;
  Path, Src: string;
  I, J, N, Total: LongInt;
  Tmp: TRow;
  Only: string;

procedure AddFile(const AName, AText: string);
var
  K: LongInt;
begin
  for K := 0 to High(Names) do
  begin
    if (Only <> '') and (Only <> Names[K]) then Continue;
    SetLength(Rows, Length(Rows) + 1);
    Rows[High(Rows)].Name := AName;
    Rows[High(Rows)].Count := CountWord(AText, Names[K]);
  end;
end;

begin
  if ParamCount < 1 then
  begin
    WriteLn('Використання: wsm-subset-report КАТАЛОГ [конструкція]');
    Halt(2);
  end;

  Only := '';
  if ParamCount >= 2 then Only := ParamStr(2);

  SetLength(Rows, 0);
  Path := IncludeTrailingPathDelimiter(ParamStr(1));
  F := TStringList.Create;
  try
    if FindFirst(Path + '*.pas', faAnyFile, SR) = 0 then
    try
      repeat
        if (SR.Attr and faDirectory) = 0 then
        begin
          F.LoadFromFile(Path + SR.Name);
          AddFile(SR.Name, F.Text);
        end;
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
  finally
    F.Free;
  end;

  { Сортування спадаюче, щоб зверху було видно найбільші внески. }
  N := Length(Rows);
  for I := 1 to N - 1 do
    for J := I downto 1 do
      if Rows[J].Count > Rows[J - 1].Count then
      begin
        Tmp := Rows[J]; Rows[J] := Rows[J - 1]; Rows[J - 1] := Tmp;
      end
      else Break;

  WriteLn('== Внесок файлів ==');
  Total := 0;
  for I := 0 to N - 1 do
  begin
    if Rows[I].Count = 0 then Continue;
    WriteLn(Format('  %-28s %4d', [Rows[I].Name, Rows[I].Count]));
    Inc(Total, Rows[I].Count);
  end;
  WriteLn;
  WriteLn(Format('Разом: %d', [Total]));
end.
