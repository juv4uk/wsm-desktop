{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест wsm.memmap: розбір областей фізичної пам'яті.
  Будує буфер у пам'яті, диска й мережі не торкається. }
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
  S: TWsmMemSummary;
  R: Boolean;
begin
  Failures := 0;

  { 1. Нічого не передано — відмова. }
  Check(not WsmMemMapDecode(nil, 1, S), 'nil → False');
  Check(not WsmMemMapDecode(@Buf[0], 0, S), 'нуль областей → False');
  Check(not WsmMemMapDecode(@Buf[0], 5000, S), 'забагато областей → False');

  { 2. Одна придатна область. }
  SetRegion(@Buf[0], 0, 0, 1000, 0);
  R := WsmMemMapDecode(@Buf[0], 1, S);
  Check(R, 'одна придатна область розбирається');
  Check(S.Regions = 1, 'пораховано одну область');
  Check(S.UsableRegions = 1, 'одна придатна');
  Check(S.UsableBytes = 1000, 'придатних байтів 1000');
  Check(S.HighestUsableEnd = 1000, 'найвищий кінець 1000');

  { 3. Кінець перед початком — відмова. }
  SetRegion(@Buf[0], 0, 500, 100, 0);
  Check(not WsmMemMapDecode(@Buf[0], 1, S), 'кінець перед початком → False');

  { 4. Дві області: одна придатна, одна інша. }
  SetRegion(@Buf[0], 0, 0, 1000, 0);
  SetRegion(@Buf[0], 1, 2000, 3000, 2);
  R := WsmMemMapDecode(@Buf[0], 2, S);
  Check(R, 'дві області розбираються');
  Check(S.Regions = 2, 'пораховано дві області');
  Check(S.UsableRegions = 1, 'придатна одна');
  Check(S.UsableBytes = 1000, 'придатних байтів 1000');
  Check(S.HighestUsableEnd = 1000, 'найвищий придатний кінець 1000');

  WriteLn('wsm.memmap selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
