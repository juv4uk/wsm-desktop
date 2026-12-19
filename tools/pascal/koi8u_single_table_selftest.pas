{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вартовий: у репозиторії одна таблиця KOI8-U, і всі її споживачі з нею
  збігаються. Доти таблицю тримали три модулі окремо, і копії могли
  розійтися мовчки — цей тест робить таку розбіжність неможливою. }
program koi8u_single_table_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, koi8_u_table, koi8_u, koi8u;

var
  Failures: LongInt;

procedure Fail(const Text: string);
begin
  WriteLn('FAIL: ', Text);
  Inc(Failures);
end;

{ Еталон: tools/pascal/koi8_u_oracle.txt, по рядку «байт кодова точка». }
function LoadOracle(const Path: string; var Values: array of LongWord): Boolean;
var
  Lines: TStringList;
  I, Code: LongInt;
  Line: string;
  B, Cp: LongWord;
begin
  Result := False;
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(Path);
  except
    Exit;
  end;
  try
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Trim(Lines[I]);
      if Length(Line) < 7 then
        Continue;
      if Line[1] = '{' then
        Continue;
      if not TryStrToInt('$' + Copy(Line, 1, 2), Code) then
        Continue;
      B := LongWord(Code);
      if not TryStrToInt('$' + Copy(Line, 4, 4), Code) then
        Continue;
      Cp := LongWord(Code);
      Values[B] := Cp;
    end;
  finally
    Lines.Free;
  end;
  Result := True;
end;

var
  Oracle: array[0..255] of LongWord;
  B: Byte;
  Back: Byte;
  A1, A2, A3: LongWord;
  Path: string;
  Checked: LongInt;

begin
  Failures := 0;
  for B := 0 to 255 do
    Oracle[B] := $FFFFFFFF;

  Path := 'koi8_u_oracle.txt';
  if ParamCount >= 1 then
    Path := ParamStr(1);
  if not LoadOracle(Path, Oracle) then
    Fail('не вдалося прочитати еталон ' + Path);

  Checked := 0;
  for B := 0 to 255 do
  begin
    A1 := Koi8uCodepoint[B];
    A2 := koi8_u.Koi8uToCodepoint(B);
    A3 := koi8u.Koi8uToCodepoint(B);

    if (A1 <> A2) or (A1 <> A3) then
      Fail('байт $' + IntToHex(B, 2) + ': спільна таблиця $' + IntToHex(A1, 4) +
        ', koi8_u $' + IntToHex(A2, 4) + ', koi8u $' + IntToHex(A3, 4));

    if Oracle[B] <> $FFFFFFFF then
    begin
      Inc(Checked);
      if A1 <> Oracle[B] then
        Fail('байт $' + IntToHex(B, 2) + ': таблиця $' + IntToHex(A1, 4) +
          ', еталон $' + IntToHex(Oracle[B], 4));
    end;

    { Зворотне зіставлення мусить повернути той самий байт. }
    if not Koi8uByteForCodepoint(A1, Back) or (Back <> B) then
      Fail('байт $' + IntToHex(B, 2) + ': зворотне зіставлення не збіглось');

    if not koi8u.CodepointToKoi8u(A1, Back) or (Back <> B) then
      Fail('байт $' + IntToHex(B, 2) + ': koi8u.CodepointToKoi8u не збіглось');

    { Нижня половина — ASCII identity, як вимагає RFC 2319. }
    if (B < $80) and (A1 <> B) then
      Fail('байт $' + IntToHex(B, 2) + ': нижня половина не ASCII identity');
  end;

  if Checked <> 256 then
    Fail('з еталону прочитано ' + IntToStr(Checked) + ' позицій, чекали 256');

  if Failures > 0 then
  begin
    WriteLn('koi8u_single_table_selftest: FAIL ', Failures);
    Halt(1);
  end;
  WriteLn('koi8u_single_table_selftest: PASS 256 байтів, одна таблиця, еталон збігся');
end.
