{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.bootinfo: читання RSDP з╕ структури завантажувача.
  Буду╓ буфер у пам'ят╕, н╕чого не чита╓ ззовн╕. }
program wsm_bootinfo_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, wsm.bootinfo;

const
  BufSize = 256;
  TagOffset = $70;
  ValueOffset = $78;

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

var
  Buf: array[0..BufSize - 1] of Byte;
  Rsdp: QWord;
  R: Boolean;
  V: QWord;
begin
  Failures := 0;

  { 1. Н╕чого не передано - в╕дмова, значення обнулене. }
  Rsdp := 12345;
  Check(not WsmBootInfoReadRsdp(nil, Rsdp), 'nil -> False');
  Check(Rsdp = 0, 'nil -> Rsdp = 0');

  { 2. Тег не той - в╕дмова. }
  FillChar(Buf, SizeOf(Buf), 0);
  Buf[TagOffset] := 7;
  Rsdp := 12345;
  Check(not WsmBootInfoReadRsdp(@Buf[0], Rsdp), 'чужий тег -> False');
  Check(Rsdp = 0, 'чужий тег -> Rsdp = 0');

  { 3. Тег правильний, але значення нульове - False. }
  FillChar(Buf, SizeOf(Buf), 0);
  Buf[TagOffset] := 0;
  Rsdp := 12345;
  Check(not WsmBootInfoReadRsdp(@Buf[0], Rsdp), 'нульове значення -> False');
  Check(Rsdp = 0, 'нульове значення -> Rsdp = 0');

  { 4. Тег правильний ╕ значення ненульове - True ╕ точне значення. }
  FillChar(Buf, SizeOf(Buf), 0);
  Buf[TagOffset] := 0;
  V := QWord($00000000DEADBEEF);
  Move(V, Buf[ValueOffset], 8);
  Rsdp := 0;
  R := WsmBootInfoReadRsdp(@Buf[0], Rsdp);
  Check(R, 'правильний тег ╕ значення -> True');
  Check(Rsdp = V, 'Rsdp дор╕вню╓ записаному значенню');

  WriteLn('wsm.bootinfo selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
