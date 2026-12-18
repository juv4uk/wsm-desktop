{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.memmap: розб╕р областей ф╕зично╖ пам'ят╕.
  Буду╓ буфер у пам'ят╕, диска й мереж╕ не торка╓ться. }
program wsm_memmap_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, wsm.memmap;

const
  RegionBytes = 24;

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

procedure PutU64(Buf: PByte; Offset: PtrUInt; V: QWord);
begin
  Move(V, (Buf + Offset)^, 8);
end;

procedure PutU32(Buf: PByte; Offset: PtrUInt; V: LongWord);
begin
  Move(V, (Buf + Offset)^, 4);
end;

procedure SetRegion(Buf: PByte; Index: Integer; First, Last: QWord; Kind: LongWord);
var
  R: PByte;
begin
  R := Buf + PtrUInt(Index) * RegionBytes;
  PutU64(R, 0, First);
  PutU64(R, 8, Last);
  PutU32(R, 16, Kind);
end;

var
  Buf: array[0..RegionBytes * 3 - 1] of Byte;
  Map: array[0..RegionBytes * 4 - 1] of Byte;
  Info: array[0..$17] of Byte;
  Ptr: PByte;
  Cnt: QWord;
  S: TWsmMemSummary;
  R: Boolean;
  Ov, Cov: Boolean;
begin
  Failures := 0;

  { 1. Н╕чого не передано - в╕дмова. }
  Check(not WsmMemMapDecode(nil, 1, S), 'nil '#$2D#$3E' False');
  Check(not WsmMemMapDecode(@Buf[0], 0, S), #$CE#$D5#$CC#$D8' '#$CF#$C2#$CC#$C1#$D3#$D4#$C5#$CA' '#$2D#$3E' False');
  Check(not WsmMemMapDecode(@Buf[0], 5000, S), #$DA#$C1#$C2#$C1#$C7#$C1#$D4#$CF' '#$CF#$C2#$CC#$C1#$D3#$D4#$C5#$CA' '#$2D#$3E' False');

  { 2. Одна придатна область. }
  SetRegion(@Buf[0], 0, 0, 1000, 0);
  R := WsmMemMapDecode(@Buf[0], 1, S);
  Check(R, #$CF#$C4#$CE#$C1' '#$D0#$D2#$C9#$C4#$C1#$D4#$CE#$C1' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8' '#$D2#$CF#$DA#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1);
  Check(S.Regions = 1, #$D0#$CF#$D2#$C1#$C8#$CF#$D7#$C1#$CE#$CF' '#$CF#$C4#$CE#$D5' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8);
  Check(S.UsableRegions = 1, #$CF#$C4#$CE#$C1' '#$D0#$D2#$C9#$C4#$C1#$D4#$CE#$C1);
  Check(S.UsableBytes = 1000, #$D0#$D2#$C9#$C4#$C1#$D4#$CE#$C9#$C8' '#$C2#$C1#$CA#$D4#$A6#$D7' 1000');
  Check(S.HighestUsableEnd = 1000, #$CE#$C1#$CA#$D7#$C9#$DD#$C9#$CA' '#$CB#$A6#$CE#$C5#$C3#$D8' 1000');

  { 3. К╕нець перед початком - в╕дмова. }
  SetRegion(@Buf[0], 0, 500, 100, 0);
  Check(not WsmMemMapDecode(@Buf[0], 1, S), #$CB#$A6#$CE#$C5#$C3#$D8' '#$D0#$C5#$D2#$C5#$C4' '#$D0#$CF#$DE#$C1#$D4#$CB#$CF#$CD' '#$2D#$3E' False');

  { 4. Дв╕ област╕: одна придатна, одна ╕нша. }
  SetRegion(@Buf[0], 0, 0, 1000, 0);
  SetRegion(@Buf[0], 1, 2000, 3000, 2);
  R := WsmMemMapDecode(@Buf[0], 2, S);
  Check(R, #$C4#$D7#$A6' '#$CF#$C2#$CC#$C1#$D3#$D4#$A6' '#$D2#$CF#$DA#$C2#$C9#$D2#$C1#$C0#$D4#$D8#$D3#$D1);
  Check(S.Regions = 2, #$D0#$CF#$D2#$C1#$C8#$CF#$D7#$C1#$CE#$CF' '#$C4#$D7#$A6' '#$CF#$C2#$CC#$C1#$D3#$D4#$A6);
  Check(S.UsableRegions = 1, #$D0#$D2#$C9#$C4#$C1#$D4#$CE#$C1' '#$CF#$C4#$CE#$C1);
  Check(S.UsableBytes = 1000, #$D0#$D2#$C9#$C4#$C1#$D4#$CE#$C9#$C8' '#$C2#$C1#$CA#$D4#$A6#$D7' 1000');
  Check(S.HighestUsableEnd = 1000, #$CE#$C1#$CA#$D7#$C9#$DD#$C9#$CA' '#$D0#$D2#$C9#$C4#$C1#$D4#$CE#$C9#$CA' '#$CB#$A6#$CE#$C5#$C3#$D8' 1000');

  { 5. K6: перетин з ОЗП ╕ покриття д╕апазону. Област╕ йдуть НЕ за порядком: перша зайнята
       завантажувачем в середин╕, друга в╕льна на початку, третя прошивка, четверта порожня. }
  SetRegion(@Map[0], 0, $1000, $2000, 1);
  SetRegion(@Map[0], 1, 0, $1000, 0);
  SetRegion(@Map[0], 2, $2000, $3000, 2);
  SetRegion(@Map[0], 3, $9000, $9000, 0);      { порожня в╕льна область: не раху╓ться }
  R := WsmMemMapRange(@Map[0], 4, $100, 16, Ov, Cov);
  Check(R and Ov and Cov, #$C4#$A6#$C1#$D0#$C1#$DA#$CF#$CE' '#$D5' '#$D7#$A6#$CC#$D8#$CE#$A6#$CA' '#$CF#$C2#$CC#$C1#$D3#$D4#$A6': '#$EF#$FA#$F0' '#$A6' '#$D0#$CF#$CB#$D2#$C9#$D4#$C9#$CA);
  R := WsmMemMapRange(@Map[0], 4, $1800, 16, Ov, Cov);
  Check(R and Ov and Cov, #$C4#$A6#$C1#$D0#$C1#$DA#$CF#$CE' '#$D5' '#$DA#$C1#$CA#$CE#$D1#$D4#$A6#$CA' '#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$D5#$D7#$C1#$DE#$C5#$CD' '#$CF#$C2#$CC#$C1#$D3#$D4#$A6': '#$D4#$C5#$D6' '#$EF#$FA#$F0);
  R := WsmMemMapRange(@Map[0], 4, $2000, $1000, Ov, Cov);
  Check(R and (not Ov) and Cov, #$C4#$A6#$C1#$D0#$C1#$DA#$CF#$CE' '#$CC#$C9#$DB#$C5' '#$D7' '#$CF#$C2#$CC#$C1#$D3#$D4#$A6' '#$D0#$D2#$CF#$DB#$C9#$D7#$CB#$C9': '#$CE#$C5' '#$EF#$FA#$F0', '#$D0#$CF#$CB#$D2#$C9#$D4#$C9#$CA);
  R := WsmMemMapRange(@Map[0], 4, $0F00, $200, Ov, Cov);
  Check(R and Ov and Cov, #$C4#$A6#$C1#$D0#$C1#$DA#$CF#$CE' '#$DE#$C5#$D2#$C5#$DA' '#$CD#$C5#$D6#$D5' '#$C4#$D7#$CF#$C8' '#$CF#$C2#$CC#$C1#$D3#$D4#$C5#$CA' '#$D0#$CF#$CB#$D2#$C9#$D4#$C9#$CA);
  R := WsmMemMapRange(@Map[0], 4, $0000, $3000, Ov, Cov);
  Check(R and Ov and Cov, #$C4#$A6#$C1#$D0#$C1#$DA#$CF#$CE' '#$DE#$C5#$D2#$C5#$DA' '#$D4#$D2#$C9' '#$CF#$C2#$CC#$C1#$D3#$D4#$A6' '#$D0#$CF#$D3#$D0#$A6#$CC#$D8' '#$D0#$CF#$CB#$D2#$C9#$D4#$C9#$CA', '#$C8#$CF#$DE' '#$D7#$CF#$CE#$C9' '#$CE#$C5' '#$DA#$C1' '#$D0#$CF#$D2#$D1#$C4#$CB#$CF#$CD);
  R := WsmMemMapRange(@Map[0], 4, $2F00, $200, Ov, Cov);
  Check(R and (not Ov) and (not Cov), #$C4#$A6#$C1#$D0#$C1#$DA#$CF#$CE', '#$DD#$CF' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$C1' '#$CB#$A6#$CE#$C5#$C3#$D8' '#$CF#$C2#$CC#$C1#$D3#$D4#$A6': '#$CE#$C5' '#$D0#$CF#$CB#$D2#$C9#$D4#$C9#$CA);
  R := WsmMemMapRange(@Map[0], 4, $3000, 16, Ov, Cov);
  Check(R and (not Ov) and (not Cov), #$C4#$A6#$C1#$D0#$C1#$DA#$CF#$CE' '#$D5' '#$C4#$A6#$D2#$A6' '#$CD#$A6#$D6' '#$CF#$C2#$CC#$C1#$D3#$D4#$D1#$CD#$C9': '#$CE#$C5' '#$EF#$FA#$F0' '#$A6' '#$CE#$C5' '#$D0#$CF#$CB#$D2#$C9#$D4#$C9#$CA);
  R := WsmMemMapRange(@Map[0], 4, $9000, 16, Ov, Cov);
  Check(R and (not Ov) and (not Cov), #$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D0#$CF#$CB#$D2#$C9#$D7#$C1#$A4' '#$CA' '#$CE#$C5' '#$A4' '#$EF#$FA#$F0);
  R := WsmMemMapRange(@Map[0], 4, $800000000, $4000, Ov, Cov);
  Check(R and (not Ov) and (not Cov), 'BAR 64-'#$C2#$A6#$D4#$CE#$CF#$C7#$CF' '#$D7#$A6#$CB#$CE#$C1': '#$CE#$C5' '#$EF#$FA#$F0', '#$CE#$C5' '#$D0#$CF#$CB#$D2#$C9#$D4#$C9#$CA' '#$CB#$C1#$D2#$D4#$CF#$C0);
  R := WsmMemMapRange(@Map[0], 4, $1000, 1, Ov, Cov);
  Check(R and Ov and Cov, #$C4#$A6#$C1#$D0#$C1#$DA#$CF#$CE' '#$DA' '#$CF#$C4#$CE#$CF#$C7#$CF' '#$C2#$C1#$CA#$D4#$C1' '#$CE#$C1' '#$D0#$CF#$DE#$C1#$D4#$CB#$D5' '#$CF#$C2#$CC#$C1#$D3#$D4#$A6);
  R := WsmMemMapRange(@Map[0], 4, $3000 - 1, 1, Ov, Cov);
  Check(R and (not Ov) and Cov, #$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$C2#$C1#$CA#$D4' '#$CF#$C2#$CC#$C1#$D3#$D4#$A6' '#$D0#$D2#$CF#$DB#$C9#$D7#$CB#$C9' '#$D0#$CF#$CB#$D2#$C9#$D4#$C9#$CA);
  R := WsmMemMapRange(@Map[0], 4, 0, 0, Ov, Cov);
  Check((not R) and Ov and (not Cov), #$CE#$D5#$CC#$D8#$CF#$D7#$C1' '#$C4#$CF#$D7#$D6#$C9#$CE#$C1' '#$2D#$3E' False, '#$A6' '#$DA#$C1' '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$CF#$C7#$CF' '#$D7#$A6#$C4#$CD#$CF#$D7#$CC#$D1#$A4#$CD#$CF);
  R := WsmMemMapRange(@Map[0], 4, High(QWord) - 3, 16, Ov, Cov);
  Check((not R) and Ov and (not Cov), #$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1' '#$2D#$3E' False, '#$A6' '#$DA#$C1' '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$CF#$C7#$CF' '#$D7#$A6#$C4#$CD#$CF#$D7#$CC#$D1#$A4#$CD#$CF);
  R := WsmMemMapRange(nil, 4, 0, 16, Ov, Cov);
  Check((not R) and Ov and (not Cov), #$CE#$C5#$CD#$C1' '#$CF#$C2#$CC#$C1#$D3#$D4#$C5#$CA' '#$2D#$3E' False');
  R := WsmMemMapRange(@Map[0], 0, 0, 16, Ov, Cov);
  Check((not R) and Ov and (not Cov), #$CE#$D5#$CC#$D8' '#$CF#$C2#$CC#$C1#$D3#$D4#$C5#$CA' '#$2D#$3E' False');
  R := WsmMemMapRange(@Map[0], 5000, 0, 16, Ov, Cov);
  Check((not R) and Ov and (not Cov), #$DA#$C1#$C2#$C1#$C7#$C1#$D4#$CF' '#$CF#$C2#$CC#$C1#$D3#$D4#$C5#$CA' '#$2D#$3E' False');
  SetRegion(@Map[0], 3, 500, 100, 0);          { к╕нець перед початком }
  R := WsmMemMapRange(@Map[0], 4, $100, 16, Ov, Cov);
  Check((not R) and Ov, #$DA#$A6#$D0#$D3#$CF#$D7#$C1#$CE#$C1' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8' '#$2D#$3E' False');

  { 6. Вказ╕вник ╕ к╕льк╕сть областей з BootInfo. }
  FillChar(Info, SizeOf(Info), 0);
  PutU64(@Info[0], $08, QWord(PtrUInt(@Map[0])));
  PutU64(@Info[0], $10, 4);
  Check(WsmMemMapRegionsFromBootInfo(@Info[0], Ptr, Cnt) and (Ptr = @Map[0]) and (Cnt = 4),
    'BootInfo '#$C4#$C1#$A4' '#$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB' '#$A6' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8);
  PutU64(@Info[0], $10, 0);
  Check((not WsmMemMapRegionsFromBootInfo(@Info[0], Ptr, Cnt)) and (Ptr = nil) and (Cnt = 0),
    #$CE#$D5#$CC#$D8' '#$CF#$C2#$CC#$C1#$D3#$D4#$C5#$CA' '#$D5' BootInfo '#$2D#$3E' False');
  PutU64(@Info[0], $10, 9999);
  Check(not WsmMemMapRegionsFromBootInfo(@Info[0], Ptr, Cnt), #$DA#$C1#$C2#$C1#$C7#$C1#$D4#$CF' '#$CF#$C2#$CC#$C1#$D3#$D4#$C5#$CA' '#$D5' BootInfo '#$2D#$3E' False');
  PutU64(@Info[0], $08, 0);
  PutU64(@Info[0], $10, 4);
  Check(not WsmMemMapRegionsFromBootInfo(@Info[0], Ptr, Cnt), #$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' '#$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB' '#$D5' BootInfo '#$2D#$3E' False');
  Check(not WsmMemMapRegionsFromBootInfo(nil, Ptr, Cnt), 'nil BootInfo '#$2D#$3E' False');

  WriteLn('wsm.memmap selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7);
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF);
  Halt(Failures);
end.
