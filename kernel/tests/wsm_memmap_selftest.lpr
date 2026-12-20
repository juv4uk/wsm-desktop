{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.memmap: розб╕р областей ф╕зично╖ пам'ят╕.
  Буду╓ буфер у пам'ят╕, диска й мереж╕ не торка╓ться. }
program wsm_memmap_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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
  Check(not WsmMemMapDecode(nil, 1, S), 'nil -> False');
  Check(not WsmMemMapDecode(@Buf[0], 0, S), 'нуль областей -> False');
  Check(not WsmMemMapDecode(@Buf[0], 5000, S), 'забагато областей -> False');

  { 2. Одна придатна область. }
  SetRegion(@Buf[0], 0, 0, 1000, 0);
  R := WsmMemMapDecode(@Buf[0], 1, S);
  Check(R, 'одна придатна область розбира╓ться');
  Check(S.Regions = 1, 'пораховано одну область');
  Check(S.UsableRegions = 1, 'одна придатна');
  Check(S.UsableBytes = 1000, 'придатних байт╕в 1000');
  Check(S.HighestUsableEnd = 1000, 'найвищий к╕нець 1000');

  { 3. К╕нець перед початком - в╕дмова. }
  SetRegion(@Buf[0], 0, 500, 100, 0);
  Check(not WsmMemMapDecode(@Buf[0], 1, S), 'к╕нець перед початком -> False');

  { 4. Дв╕ област╕: одна придатна, одна ╕нша. }
  SetRegion(@Buf[0], 0, 0, 1000, 0);
  SetRegion(@Buf[0], 1, 2000, 3000, 2);
  R := WsmMemMapDecode(@Buf[0], 2, S);
  Check(R, 'дв╕ област╕ розбираються');
  Check(S.Regions = 2, 'пораховано дв╕ област╕');
  Check(S.UsableRegions = 1, 'придатна одна');
  Check(S.UsableBytes = 1000, 'придатних байт╕в 1000');
  Check(S.HighestUsableEnd = 1000, 'найвищий придатний к╕нець 1000');

  { 5. K6: перетин з ОЗП ╕ покриття д╕апазону. Област╕ йдуть НЕ за порядком: перша зайнята
       завантажувачем в середин╕, друга в╕льна на початку, третя прошивка, четверта порожня. }
  SetRegion(@Map[0], 0, $1000, $2000, 1);
  SetRegion(@Map[0], 1, 0, $1000, 0);
  SetRegion(@Map[0], 2, $2000, $3000, 2);
  SetRegion(@Map[0], 3, $9000, $9000, 0);      { порожня в╕льна область: не раху╓ться }
  R := WsmMemMapRange(@Map[0], 4, $100, 16, Ov, Cov);
  Check(R and Ov and Cov, 'д╕апазон у в╕льн╕й област╕: ОЗП ╕ покритий');
  R := WsmMemMapRange(@Map[0], 4, $1800, 16, Ov, Cov);
  Check(R and Ov and Cov, 'д╕апазон у зайнят╕й завантажувачем област╕: теж ОЗП');
  R := WsmMemMapRange(@Map[0], 4, $2000, $1000, Ov, Cov);
  Check(R and (not Ov) and Cov, 'д╕апазон лише в област╕ прошивки: не ОЗП, покритий');
  R := WsmMemMapRange(@Map[0], 4, $0F00, $200, Ov, Cov);
  Check(R and Ov and Cov, 'д╕апазон через межу двох областей покритий');
  R := WsmMemMapRange(@Map[0], 4, $0000, $3000, Ov, Cov);
  Check(R and Ov and Cov, 'д╕апазон через три област╕ посп╕ль покритий, хоч вони не за порядком');
  R := WsmMemMapRange(@Map[0], 4, $2F00, $200, Ov, Cov);
  Check(R and (not Ov) and (not Cov), 'д╕апазон, що виходить за к╕нець област╕: не покритий');
  R := WsmMemMapRange(@Map[0], 4, $3000, 16, Ov, Cov);
  Check(R and (not Ov) and (not Cov), 'д╕апазон у д╕р╕ м╕ж областями: не ОЗП ╕ не покритий');
  R := WsmMemMapRange(@Map[0], 4, $9000, 16, Ov, Cov);
  Check(R and (not Ov) and (not Cov), 'порожня область н╕чого не покрива╓ й не ╓ ОЗП');
  R := WsmMemMapRange(@Map[0], 4, $800000000, $4000, Ov, Cov);
  Check(R and (not Ov) and (not Cov), 'BAR 64-б╕тного в╕кна: не ОЗП, не покритий картою');
  R := WsmMemMapRange(@Map[0], 4, $1000, 1, Ov, Cov);
  Check(R and Ov and Cov, 'д╕апазон з одного байта на початку област╕');
  R := WsmMemMapRange(@Map[0], 4, $3000 - 1, 1, Ov, Cov);
  Check(R and (not Ov) and Cov, 'останн╕й байт област╕ прошивки покритий');
  R := WsmMemMapRange(@Map[0], 4, 0, 0, Ov, Cov);
  Check((not R) and Ov and (not Cov), 'нульова довжина -> False, ╕ за нев╕домого в╕дмовля╓мо');
  R := WsmMemMapRange(@Map[0], 4, High(QWord) - 3, 16, Ov, Cov);
  Check((not R) and Ov and (not Cov), 'переповнення -> False, ╕ за нев╕домого в╕дмовля╓мо');
  R := WsmMemMapRange(nil, 4, 0, 16, Ov, Cov);
  Check((not R) and Ov and (not Cov), 'нема областей -> False');
  R := WsmMemMapRange(@Map[0], 0, 0, 16, Ov, Cov);
  Check((not R) and Ov and (not Cov), 'нуль областей -> False');
  R := WsmMemMapRange(@Map[0], 5000, 0, 16, Ov, Cov);
  Check((not R) and Ov and (not Cov), 'забагато областей -> False');
  SetRegion(@Map[0], 3, 500, 100, 0);          { к╕нець перед початком }
  R := WsmMemMapRange(@Map[0], 4, $100, 16, Ov, Cov);
  Check((not R) and Ov, 'з╕псована область -> False');

  { 6. Вказ╕вник ╕ к╕льк╕сть областей з BootInfo. }
  FillChar(Info, SizeOf(Info), 0);
  PutU64(@Info[0], $08, QWord(PtrUInt(@Map[0])));
  PutU64(@Info[0], $10, 4);
  Check(WsmMemMapRegionsFromBootInfo(@Info[0], Ptr, Cnt) and (Ptr = @Map[0]) and (Cnt = 4),
    'BootInfo да╓ вказ╕вник ╕ к╕льк╕сть');
  PutU64(@Info[0], $10, 0);
  Check((not WsmMemMapRegionsFromBootInfo(@Info[0], Ptr, Cnt)) and (Ptr = nil) and (Cnt = 0),
    'нуль областей у BootInfo -> False');
  PutU64(@Info[0], $10, 9999);
  Check(not WsmMemMapRegionsFromBootInfo(@Info[0], Ptr, Cnt), 'забагато областей у BootInfo -> False');
  PutU64(@Info[0], $08, 0);
  PutU64(@Info[0], $10, 4);
  Check(not WsmMemMapRegionsFromBootInfo(@Info[0], Ptr, Cnt), 'нульовий вказ╕вник у BootInfo -> False');
  Check(not WsmMemMapRegionsFromBootInfo(nil, Ptr, Cnt), 'nil BootInfo -> False');

  WriteLn('wsm.memmap selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
