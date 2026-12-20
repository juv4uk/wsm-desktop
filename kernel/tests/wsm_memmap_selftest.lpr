{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.memmap: розбір областей фізичної пам'яті.
  Будує буфер у пам'яті, диска й мережі не торкається. }
program wsm_memmap_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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

  { 1. Нічого не передано - відмова. }
  Check(not WsmMemMapDecode(nil, 1, S), 'nil -> False');
  Check(not WsmMemMapDecode(@Buf[0], 0, S), 'нуль областей -> False');
  Check(not WsmMemMapDecode(@Buf[0], 5000, S), 'забагато областей -> False');

  { 2. Одна придатна область. }
  SetRegion(@Buf[0], 0, 0, 1000, 0);
  R := WsmMemMapDecode(@Buf[0], 1, S);
  Check(R, 'одна придатна область розбирається');
  Check(S.Regions = 1, 'пораховано одну область');
  Check(S.UsableRegions = 1, 'одна придатна');
  Check(S.UsableBytes = 1000, 'придатних байтів 1000');
  Check(S.HighestUsableEnd = 1000, 'найвищий кінець 1000');

  { 3. Кінець перед початком - відмова. }
  SetRegion(@Buf[0], 0, 500, 100, 0);
  Check(not WsmMemMapDecode(@Buf[0], 1, S), 'кінець перед початком -> False');

  { 4. Дві області: одна придатна, одна інша. }
  SetRegion(@Buf[0], 0, 0, 1000, 0);
  SetRegion(@Buf[0], 1, 2000, 3000, 2);
  R := WsmMemMapDecode(@Buf[0], 2, S);
  Check(R, 'дві області розбираються');
  Check(S.Regions = 2, 'пораховано дві області');
  Check(S.UsableRegions = 1, 'придатна одна');
  Check(S.UsableBytes = 1000, 'придатних байтів 1000');
  Check(S.HighestUsableEnd = 1000, 'найвищий придатний кінець 1000');

  { 5. K6: перетин з ОЗП і покриття діапазону. Області йдуть НЕ за порядком: перша зайнята
       завантажувачем в середині, друга вільна на початку, третя прошивка, четверта порожня. }
  SetRegion(@Map[0], 0, $1000, $2000, 1);
  SetRegion(@Map[0], 1, 0, $1000, 0);
  SetRegion(@Map[0], 2, $2000, $3000, 2);
  SetRegion(@Map[0], 3, $9000, $9000, 0);      { порожня вільна область: не рахується }
  R := WsmMemMapRange(@Map[0], 4, $100, 16, Ov, Cov);
  Check(R and Ov and Cov, 'діапазон у вільній області: ОЗП і покритий');
  R := WsmMemMapRange(@Map[0], 4, $1800, 16, Ov, Cov);
  Check(R and Ov and Cov, 'діапазон у зайнятій завантажувачем області: теж ОЗП');
  R := WsmMemMapRange(@Map[0], 4, $2000, $1000, Ov, Cov);
  Check(R and (not Ov) and Cov, 'діапазон лише в області прошивки: не ОЗП, покритий');
  R := WsmMemMapRange(@Map[0], 4, $0F00, $200, Ov, Cov);
  Check(R and Ov and Cov, 'діапазон через межу двох областей покритий');
  R := WsmMemMapRange(@Map[0], 4, $0000, $3000, Ov, Cov);
  Check(R and Ov and Cov, 'діапазон через три області поспіль покритий, хоч вони не за порядком');
  R := WsmMemMapRange(@Map[0], 4, $2F00, $200, Ov, Cov);
  Check(R and (not Ov) and (not Cov), 'діапазон, що виходить за кінець області: не покритий');
  R := WsmMemMapRange(@Map[0], 4, $3000, 16, Ov, Cov);
  Check(R and (not Ov) and (not Cov), 'діапазон у дірі між областями: не ОЗП і не покритий');
  R := WsmMemMapRange(@Map[0], 4, $9000, 16, Ov, Cov);
  Check(R and (not Ov) and (not Cov), 'порожня область нічого не покриває й не є ОЗП');
  R := WsmMemMapRange(@Map[0], 4, $800000000, $4000, Ov, Cov);
  Check(R and (not Ov) and (not Cov), 'BAR 64-бітного вікна: не ОЗП, не покритий картою');
  R := WsmMemMapRange(@Map[0], 4, $1000, 1, Ov, Cov);
  Check(R and Ov and Cov, 'діапазон з одного байта на початку області');
  R := WsmMemMapRange(@Map[0], 4, $3000 - 1, 1, Ov, Cov);
  Check(R and (not Ov) and Cov, 'останній байт області прошивки покритий');
  R := WsmMemMapRange(@Map[0], 4, 0, 0, Ov, Cov);
  Check((not R) and Ov and (not Cov), 'нульова довжина -> False, і за невідомого відмовляємо');
  R := WsmMemMapRange(@Map[0], 4, High(QWord) - 3, 16, Ov, Cov);
  Check((not R) and Ov and (not Cov), 'переповнення -> False, і за невідомого відмовляємо');
  R := WsmMemMapRange(nil, 4, 0, 16, Ov, Cov);
  Check((not R) and Ov and (not Cov), 'нема областей -> False');
  R := WsmMemMapRange(@Map[0], 0, 0, 16, Ov, Cov);
  Check((not R) and Ov and (not Cov), 'нуль областей -> False');
  R := WsmMemMapRange(@Map[0], 5000, 0, 16, Ov, Cov);
  Check((not R) and Ov and (not Cov), 'забагато областей -> False');
  SetRegion(@Map[0], 3, 500, 100, 0);          { кінець перед початком }
  R := WsmMemMapRange(@Map[0], 4, $100, 16, Ov, Cov);
  Check((not R) and Ov, 'зіпсована область -> False');

  { 6. ÷казівник і кількість областей з BootInfo. }
  FillChar(Info, SizeOf(Info), 0);
  PutU64(@Info[0], $08, QWord(PtrUInt(@Map[0])));
  PutU64(@Info[0], $10, 4);
  Check(WsmMemMapRegionsFromBootInfo(@Info[0], Ptr, Cnt) and (Ptr = @Map[0]) and (Cnt = 4),
    'BootInfo дає вказівник і кількість');
  PutU64(@Info[0], $10, 0);
  Check((not WsmMemMapRegionsFromBootInfo(@Info[0], Ptr, Cnt)) and (Ptr = nil) and (Cnt = 0),
    'нуль областей у BootInfo -> False');
  PutU64(@Info[0], $10, 9999);
  Check(not WsmMemMapRegionsFromBootInfo(@Info[0], Ptr, Cnt), 'забагато областей у BootInfo -> False');
  PutU64(@Info[0], $08, 0);
  PutU64(@Info[0], $10, 4);
  Check(not WsmMemMapRegionsFromBootInfo(@Info[0], Ptr, Cnt), 'нульовий вказівник у BootInfo -> False');
  Check(not WsmMemMapRegionsFromBootInfo(nil, Ptr, Cnt), 'nil BootInfo -> False');

  WriteLn('wsm.memmap selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
