{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест bazar_nar: кодування рядка в NAR - 8 байт╕в довжини молодшим
  байтом уперед, сам╕ байти, добивання нулями до меж╕ 8. }
program bazar_nar_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, bazar_nar;

type
  TByteArray = array of Byte;

var
  Failures: LongInt;
  Stream: TMemoryStream;
  B: TByteArray;
  I: LongInt;
  AllZero, Refused: Boolean;
  TooLarge: string;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function Encoded(const T: string): TByteArray;
var
  M: TMemoryStream;
begin
  Result := nil;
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

begin
  Failures := 0;

  { Межа токена перев╕ря╓ться до запису будь-яких байт╕в у NAR. }
  Check(NarTokenLengthAllowed(0), 'нульова довжина токена дозволена');
  Check(NarTokenLengthAllowed(NarMaxToken), 'граничний токен 1 MiB дозволений');
  Check(not NarTokenLengthAllowed(QWord(NarMaxToken) + 1),
        'токен на один байт понад 1 MiB в╕дхиля╓ться');

  Stream := TMemoryStream.Create;
  try
    PutStr(Stream, StringOfChar('x', NarMaxToken));
    Check(Stream.Size = Int64(8) + NarMaxToken,
      'PutStr прийма╓ р╕вно 1 MiB без додаткового padding');
  finally
    Stream.Free;
  end;

  TooLarge := StringOfChar('x', NarMaxToken + 1);
  Stream := TMemoryStream.Create;
  try
    Refused := False;
    try
      PutStr(Stream, TooLarge);
    except
      on ENar do
        Refused := True;
    end;
    Check(Refused, 'PutStr в╕дхиля╓ токен понад 1 MiB');
    Check(Stream.Size = 0, 'в╕дхилений токен не залиша╓ часткового запису');
  finally
    Stream.Free;
  end;

  { 1. Порожн╕й рядок - лише в╕с╕м байт╕в довжини, ус╕ нул╕. }
  B := Encoded('');
  Check(Length(B) = 8, 'порожн╕й рядок коду╓ться у 8 байт╕в');
  AllZero := True;
  for I := 0 to Length(B) - 1 do
    if B[I] <> 0 then
      AllZero := False;
  Check(AllZero, 'довжина порожнього рядка - нул╕');

  { 2. ~abc~: довжина 3 молодшим байтом уперед, дал╕ байти, дал╕ 5 нул╕в. }
  B := Encoded('abc');
  Check(Length(B) = 16, '~abc~ коду╓ться у 16 байт╕в (8 + 3 + 5 добивання)');
  Check(B[0] = 3, 'перший байт - довжина 3');
  Check((B[1] = 0) and (B[7] = 0), 'старш╕ байти довжини нульов╕');
  Check((B[8] = Ord('a')) and (B[9] = Ord('b')) and (B[10] = Ord('c')),
        'байти рядка на сво╓му м╕сц╕');
  Check((B[11] = 0) and (B[12] = 0) and (B[13] = 0) and (B[14] = 0) and (B[15] = 0),
        'добивання нулями п╕сля рядка');

  { 3. Рядок, кратний восьми, не добива╓ться. }
  B := Encoded('abcdefgh');
  Check(Length(B) = 16, '~abcdefgh~ коду╓ться у 16 байт╕в без добивання');

  { 4. Довжина 8 записана молодшим байтом. }
  Check(B[0] = 8, 'перший байт - довжина 8');

  { 5. Рядок довжиною 9 да╓ 8 + 9 + 7 = 24 байти. }
  B := Encoded('abcdefghi');
  Check(Length(B) = 24, '~abcdefghi~ коду╓ться у 24 байти');
  Check(B[0] = 9, 'перший байт - довжина 9');

  WriteLn('bazar_nar selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
