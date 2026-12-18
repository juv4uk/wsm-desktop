{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.acpi: розб╕р RSDP ╕ RSDT з╕ штучно╖ таблиц╕ в пам'ят╕.
  Контрольн╕ суми рахуються так само, як у специф╕кац╕╖ ACPI. }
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
  Check(not WsmAcpiRead(0, @Map, S), #$C1#$C4#$D2#$C5#$D3#$C1' 0 '#$2D#$3E' False');
  Check(not WsmAcpiRead(RsdpAt, nil, S), #$CE#$C5#$CD#$C1#$A4' Map '#$2D#$3E' False');

  { 2. Правильна таблиця: одна таблиця прийнята. }
  BuildGood;
  Ok := WsmAcpiRead(RsdpAt, @Map, S);
  Check(Ok, #$D0#$D2#$C1#$D7#$C9#$CC#$D8#$CE#$C9#$CA' RSDP '#$2D#$3E' True');
  Check(S.Revision = 0, #$D2#$C5#$D7#$A6#$DA#$A6#$D1' 0');
  Check(S.Tables = 1, #$CF#$C4#$CE#$C1' '#$D4#$C1#$C2#$CC#$C9#$C3#$D1' '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$C1);
  Check(S.BadTables = 0, #$D6#$CF#$C4#$CE#$CF#$A7' '#$D7#$A6#$C4#$CB#$C9#$CE#$D5#$D4#$CF#$A7);

  { 3. З╕псована сигнатура RSDP. }
  BuildGood;
  PutByte(RsdpAt, Ord('X'));
  FixChecksum(RsdpAt, 20, 8);
  Check(not WsmAcpiRead(RsdpAt, @Map, S), #$DE#$D5#$D6#$C1' '#$D3#$C9#$C7#$CE#$C1#$D4#$D5#$D2#$C1' RSDP '#$2D#$3E' False');

  { 4. З╕псована контрольна сума RSDP. }
  BuildGood;
  PutByte(RsdpAt + 8, Byte(Buf[RsdpAt + 8] + 1));
  Check(not WsmAcpiRead(RsdpAt, @Map, S), #$DA#$CC#$C1#$CD#$C1#$CE#$C1' '#$D3#$D5#$CD#$C1' RSDP '#$2D#$3E' False');

  { 5. Таблиця з поганою сумою в╕дкида╓ться, але розб╕р трива╓. }
  BuildGood;
  PutByte(FacpAt + 9, Byte(Buf[FacpAt + 9] + 1));
  Ok := WsmAcpiRead(RsdpAt, @Map, S);
  Check(Ok, 'RSDP '#$C3#$A6#$CC#$C9#$CA' '#$2D#$3E' True '#$CE#$C1#$D7#$A6#$D4#$D8' '#$A6#$DA' '#$D0#$CF#$C7#$C1#$CE#$CF#$C0' '#$D4#$C1#$C2#$CC#$C9#$C3#$C5#$C0);
  Check(S.Tables = 0, #$D0#$CF#$C7#$C1#$CE#$C1' '#$D4#$C1#$C2#$CC#$C9#$C3#$D1' '#$CE#$C5' '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$C1);
  Check(S.BadTables = 1, #$D0#$CF#$C7#$C1#$CE#$C1' '#$D4#$C1#$C2#$CC#$C9#$C3#$D1' '#$DA#$C1#$D2#$C1#$C8#$CF#$D7#$C1#$CE#$C1' '#$D1#$CB' '#$D7#$A6#$C4#$CB#$C9#$CE#$D5#$D4#$C1);

  { 6. Таблиця з╕ закоротким заголовком в╕дкида╓ться. }
  BuildGood;
  PutU32(FacpAt + 4, 10);
  Ok := WsmAcpiRead(RsdpAt, @Map, S);
  Check(Ok, 'RSDP '#$C3#$A6#$CC#$C9#$CA' '#$2D#$3E' True '#$A6#$DA' '#$DA#$C1#$CB#$CF#$D2#$CF#$D4#$CB#$CF#$C0' '#$D4#$C1#$C2#$CC#$C9#$C3#$C5#$C0);
  Check(S.Tables = 0, #$DA#$C1#$CB#$CF#$D2#$CF#$D4#$CB#$C1' '#$D4#$C1#$C2#$CC#$C9#$C3#$D1' '#$CE#$C5' '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$C1);

  WriteLn('wsm.acpi selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7);
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF);
  Halt(Failures);
end.
