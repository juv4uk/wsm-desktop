{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.acpi: розбір RSDP і RSDT зі штучної таблиці в пам'яті.
  Контрольні суми рахуються так само, як у специфікації ACPI. }
program wsm_acpi_selftest;

{$mode objfpc}{$H+}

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

{ Фіктивне відображення фізичної адреси: усе лежить в одному буфері. }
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

{ Ставить байт контрольної суми так, щоб сума всіх байтів ділилась на 256. }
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

{ Будує мінімальний, але валідний RSDP + RSDT з однією таблицею FACP. }
procedure BuildGood;
begin
  FillChar(Buf, SizeOf(Buf), 0);

  { RSDP, ревізія 0 (ACPI 1.0): лише 20 байтів. }
  PutStr(RsdpAt, 'RSD PTR ');
  PutByte(RsdpAt + 15, 0);
  PutU32(RsdpAt + 16, RsdtAt);
  FixChecksum(RsdpAt, 20, 8);

  { RSDT: заголовок 36 байтів плюс один запис. }
  PutStr(RsdtAt, 'RSDT');
  PutU32(RsdtAt + 4, 40);
  PutU32(RsdtAt + 36, FacpAt);
  FixChecksum(RsdtAt, 40, 9);

  { FACP: 68 байтів, щоб дістати PM1a_CNT за зсувом 64 (потрібен для
    вимкнення через ACPI S5, задача #1817). }
  PutStr(FacpAt, 'FACP');
  PutU32(FacpAt + 4, 68);
  PutU32(FacpAt + 64, $0400);
  FixChecksum(FacpAt, 68, 9);
end;

var
  S: TWsmAcpiSummary;
  Ok: Boolean;
begin
  Failures := 0;

  { 1. Нульова адреса й відсутнє відображення — відмова. }
  Check(not WsmAcpiRead(0, @Map, S), 'адреса 0 → False');
  Check(not WsmAcpiRead(RsdpAt, nil, S), 'немає Map → False');

  { 2. Правильна таблиця: одна таблиця прийнята. }
  BuildGood;
  Ok := WsmAcpiRead(RsdpAt, @Map, S);
  Check(Ok, 'правильний RSDP → True');
  Check(S.Revision = 0, 'ревізія 0');
  Check(S.Tables = 1, 'одна таблиця прийнята');
  Check(S.Pm1aCnt = $0400, 'PM1a_CNT прочитано з FADT');
  Check(S.BadTables = 0, 'жодної відкинутої');

  { 3. Зіпсована сигнатура RSDP. }
  BuildGood;
  PutByte(RsdpAt, Ord('X'));
  FixChecksum(RsdpAt, 20, 8);
  Check(not WsmAcpiRead(RsdpAt, @Map, S), 'чужа сигнатура RSDP → False');

  { 4. Зіпсована контрольна сума RSDP. }
  BuildGood;
  PutByte(RsdpAt + 8, Byte(Buf[RsdpAt + 8] + 1));
  Check(not WsmAcpiRead(RsdpAt, @Map, S), 'зламана сума RSDP → False');

  { 5. Таблиця з поганою сумою відкидається, але розбір триває. }
  BuildGood;
  PutByte(FacpAt + 9, Byte(Buf[FacpAt + 9] + 1));
  Ok := WsmAcpiRead(RsdpAt, @Map, S);
  Check(Ok, 'RSDP цілий → True навіть із поганою таблицею');
  Check(S.Tables = 0, 'погана таблиця не прийнята');
  Check(S.BadTables = 1, 'погана таблиця зарахована як відкинута');

  { 6. Таблиця зі закоротким заголовком відкидається. }
  BuildGood;
  PutU32(FacpAt + 4, 10);
  Ok := WsmAcpiRead(RsdpAt, @Map, S);
  Check(Ok, 'RSDP цілий → True із закороткою таблицею');
  Check(S.Tables = 0, 'закоротка таблиця не прийнята');

  WriteLn('wsm.acpi selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
