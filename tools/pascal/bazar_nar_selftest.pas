{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест bazar_nar: кодування рядка в NAR — 8 байтів довжини молодшим
  байтом уперед, самі байти, добивання нулями до межі 8. }
program bazar_nar_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, bazar_nar;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

type
  TByteArray = array of Byte;

function Encoded(const T: string): TByteArray;
var
  M: TMemoryStream;
begin
  M := TMemoryStream.Create;
  try
    PutStr(M, T);
    SetLength(Result, M.Size);
    if M.Size > 0 then
    begin
      M.Position := 0;
      M.ReadBuffer(Result[0], M.Size);
    end;
  finally
    M.Free;
  end;
end;

var
  B: TByteArray;
  I: LongInt;
  AllZero: Boolean;
begin
  Failures := 0;

  { 1. Порожній рядок — лише вісім байтів довжини, усі нулі. }
  B := Encoded('');
  Check(Length(B) = 8, 'порожній рядок кодується у 8 байтів');
  AllZero := True;
  for I := 0 to Length(B) - 1 do
    if B[I] <> 0 then
      AllZero := False;
  Check(AllZero, 'довжина порожнього рядка — нулі');

  { 2. «abc»: довжина 3 молодшим байтом уперед, далі байти, далі 5 нулів. }
  B := Encoded('abc');
  Check(Length(B) = 16, '«abc» кодується у 16 байтів (8 + 3 + 5 добивання)');
  Check(B[0] = 3, 'перший байт — довжина 3');
  Check((B[1] = 0) and (B[7] = 0), 'старші байти довжини нульові');
  Check((B[8] = Ord('a')) and (B[9] = Ord('b')) and (B[10] = Ord('c')),
        'байти рядка на своєму місці');
  Check((B[11] = 0) and (B[12] = 0) and (B[13] = 0) and (B[14] = 0) and (B[15] = 0),
        'добивання нулями після рядка');

  { 3. Рядок, кратний восьми, не добивається. }
  B := Encoded('abcdefgh');
  Check(Length(B) = 16, '«abcdefgh» кодується у 16 байтів без добивання');

  { 4. Довжина 8 записана молодшим байтом. }
  Check(B[0] = 8, 'перший байт — довжина 8');

  { 5. Рядок довжиною 9 дає 8 + 9 + 7 = 24 байти. }
  B := Encoded('abcdefghi');
  Check(Length(B) = 24, '«abcdefghi» кодується у 24 байти');
  Check(B[0] = 9, 'перший байт — довжина 9');

  WriteLn('bazar_nar selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
