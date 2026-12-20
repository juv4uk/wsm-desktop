{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.acpi: розб╕р RSDP ╕ RSDT з╕ штучно╖ таблиц╕ в пам'ят╕.
  Контрольн╕ суми рахуються так само, як у специф╕кац╕╖ ACPI. }
program wsm_acpi_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, wsm.acpi;

const
  RsdpAt = $20;
  RsdtAt = $100;
  FacpAt = $200;
  BufSize = $400;

var
  Failures: LongInt;
  Buf: array[0..BufSize - 1] of Byte;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

{ Ф╕ктивне в╕дображення ф╕зично╖ адреси: усе лежить в одному буфер╕. }
function Map(Phys: QWord; Length: LongWord): PByte;
begin
  if (Phys + Length > BufSize) then
    Result := nil
  else
    Result := @Buf[Phys];
end;

procedure PutByte(At: LongInt; B: Byte);
begin
  Buf[At] := B;
end;

procedure PutStr(At: LongInt; const S: string);
var
  I: LongInt;
begin
  for I := 1 to Length(S) do
    Buf[At + I - 1] := Ord(S[I]);
end;

procedure PutU32(At: LongInt; V: LongWord);
begin
  Buf[At] := Byte(V);
  Buf[At + 1] := Byte(V shr 8);
  Buf[At + 2] := Byte(V shr 16);
  Buf[At + 3] := Byte(V shr 24);
end;

{ Ставить байт контрольно╖ суми так, щоб сума вс╕х байт╕в д╕лилась на 256. }
procedure FixChecksum(At, Len, CheckOffset: LongInt);
var
  I, Sum: LongInt;
begin
  Buf[At + CheckOffset] := 0;
  Sum := 0;
  for I := 0 to Len - 1 do
    Inc(Sum, Buf[At + I]);
  Buf[At + CheckOffset] := Byte((256 - (Sum mod 256)) mod 256);
end;

{ Буду╓ м╕н╕мальний, але вал╕дний RSDP + RSDT з одн╕╓ю таблицею FACP. }
procedure BuildGood;
begin
  FillChar(Buf, SizeOf(Buf), 0);

  { RSDP, рев╕з╕я 0 (ACPI 1.0): лише 20 байт╕в. }
  PutStr(RsdpAt, 'RSD PTR ');
  PutByte(RsdpAt + 15, 0);
  PutU32(RsdpAt + 16, RsdtAt);
  FixChecksum(RsdpAt, 20, 8);

  { RSDT: заголовок 36 байт╕в плюс один запис. }
  PutStr(RsdtAt, 'RSDT');
  PutU32(RsdtAt + 4, 40);
  PutU32(RsdtAt + 36, FacpAt);
  FixChecksum(RsdtAt, 40, 9);

  { FACP: м╕н╕мальний заголовок на 36 байт╕в. }
  PutStr(FacpAt, 'FACP');
  PutU32(FacpAt + 4, 36);
  FixChecksum(FacpAt, 36, 9);
end;

var
  S: TWsmAcpiSummary;
  Ok: Boolean;
begin
  Failures := 0;

  { 1. Нульова адреса й в╕дсутн╓ в╕дображення - в╕дмова. }
  Check(not WsmAcpiRead(0, @Map, S), 'адреса 0 -> False');
  Check(not WsmAcpiRead(RsdpAt, nil, S), 'нема╓ Map -> False');

  { 2. Правильна таблиця: одна таблиця прийнята. }
  BuildGood;
  Ok := WsmAcpiRead(RsdpAt, @Map, S);
  Check(Ok, 'правильний RSDP -> True');
  Check(S.Revision = 0, 'рев╕з╕я 0');
  Check(S.Tables = 1, 'одна таблиця прийнята');
  Check(S.BadTables = 0, 'жодно╖ в╕дкинуто╖');

  { 3. З╕псована сигнатура RSDP. }
  BuildGood;
  PutByte(RsdpAt, Ord('X'));
  FixChecksum(RsdpAt, 20, 8);
  Check(not WsmAcpiRead(RsdpAt, @Map, S), 'чужа сигнатура RSDP -> False');

  { 4. З╕псована контрольна сума RSDP. }
  BuildGood;
  PutByte(RsdpAt + 8, Byte(Buf[RsdpAt + 8] + 1));
  Check(not WsmAcpiRead(RsdpAt, @Map, S), 'зламана сума RSDP -> False');

  { 5. Таблиця з поганою сумою в╕дкида╓ться, але розб╕р трива╓. }
  BuildGood;
  PutByte(FacpAt + 9, Byte(Buf[FacpAt + 9] + 1));
  Ok := WsmAcpiRead(RsdpAt, @Map, S);
  Check(Ok, 'RSDP ц╕лий -> True нав╕ть ╕з поганою таблицею');
  Check(S.Tables = 0, 'погана таблиця не прийнята');
  Check(S.BadTables = 1, 'погана таблиця зарахована як в╕дкинута');

  { 6. Таблиця з╕ закоротким заголовком в╕дкида╓ться. }
  BuildGood;
  PutU32(FacpAt + 4, 10);
  Ok := WsmAcpiRead(RsdpAt, @Map, S);
  Check(Ok, 'RSDP ц╕лий -> True ╕з закороткою таблицею');
  Check(S.Tables = 0, 'закоротка таблиця не прийнята');

  WriteLn('wsm.acpi selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
