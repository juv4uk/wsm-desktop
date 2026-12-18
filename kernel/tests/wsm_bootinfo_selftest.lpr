{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.bootinfo: читання RSDP з╕ структури завантажувача.
  Буду╓ буфер у пам'ят╕, н╕чого не чита╓ ззовн╕. }
program wsm_bootinfo_selftest;

{$mode objfpc}{$H+}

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
  Check(not WsmBootInfoReadRsdp(nil, Rsdp), 'nil '#$2D#$3E' False');
  Check(Rsdp = 0, 'nil '#$2D#$3E' Rsdp = 0');

  { 2. Тег не той - в╕дмова. }
  FillChar(Buf, SizeOf(Buf), 0);
  Buf[TagOffset] := 7;
  Rsdp := 12345;
  Check(not WsmBootInfoReadRsdp(@Buf[0], Rsdp), #$DE#$D5#$D6#$C9#$CA' '#$D4#$C5#$C7' '#$2D#$3E' False');
  Check(Rsdp = 0, #$DE#$D5#$D6#$C9#$CA' '#$D4#$C5#$C7' '#$2D#$3E' Rsdp = 0');

  { 3. Тег правильний, але значення нульове - False. }
  FillChar(Buf, SizeOf(Buf), 0);
  Buf[TagOffset] := 0;
  Rsdp := 12345;
  Check(not WsmBootInfoReadRsdp(@Buf[0], Rsdp), #$CE#$D5#$CC#$D8#$CF#$D7#$C5' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$2D#$3E' False');
  Check(Rsdp = 0, #$CE#$D5#$CC#$D8#$CF#$D7#$C5' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$2D#$3E' Rsdp = 0');

  { 4. Тег правильний ╕ значення ненульове - True ╕ точне значення. }
  FillChar(Buf, SizeOf(Buf), 0);
  Buf[TagOffset] := 0;
  V := QWord($00000000DEADBEEF);
  Move(V, Buf[ValueOffset], 8);
  Rsdp := 0;
  R := WsmBootInfoReadRsdp(@Buf[0], Rsdp);
  Check(R, #$D0#$D2#$C1#$D7#$C9#$CC#$D8#$CE#$C9#$CA' '#$D4#$C5#$C7' '#$A6' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$2D#$3E' True');
  Check(Rsdp = V, 'Rsdp '#$C4#$CF#$D2#$A6#$D7#$CE#$C0#$A4' '#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$CF#$CD#$D5' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$C0);

  WriteLn('wsm.bootinfo selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7);
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF);
  Halt(Failures);
end.
