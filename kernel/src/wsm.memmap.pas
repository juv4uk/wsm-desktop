{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  H1 (ADR 0033): карта ф╕зично╖ пам'ят╕ з BootInfo (bootloader 0.11.17). Чисте декодування байт╕в,
  без RTL. Область це 24 байти: start (u64), end (u64, не включно), kind (u32: 0 в╕льна, 1 зайнята
  завантажувачем, 2 ╕ 3 нев╕дома в╕д UEFI чи BIOS) ╕ 4 байти коду прошивки.
}
unit wsm.memmap;

{$mode objfpc}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

const
  WSM_MEMMAP_REGION_BYTES = 24;
  WSM_MEMMAP_MAX_REGIONS = 4096;
  WSM_MEMMAP_PTR_OFFSET = $08;   { у BootInfo: вказ╕вник на област╕ }
  WSM_MEMMAP_LEN_OFFSET = $10;   { у BootInfo: ╖х к╕льк╕сть }

type
  TWsmMemSummary = record
    Regions: LongInt;
    UsableRegions: LongInt;
    UsableBytes: QWord;
    BootloaderBytes: QWord;
    OtherBytes: QWord;
    HighestUsableEnd: QWord;
  end;

{ False, якщо дан╕ неправдопод╕бн╕ (нема областей, забагато, к╕нець перед початком, переповнення
  суми); Summary тод╕ не використовувати. }
function WsmMemMapDecode(Regions: PByte; Count: QWord; out Summary: TWsmMemSummary): Boolean;
function WsmMemMapFromBootInfo(BootInfo: PByte; out Summary: TWsmMemSummary): Boolean;

{ K6: вказ╕вник ╕ к╕льк╕сть областей з BootInfo. False, якщо ╖х нема або забагато. }
function WsmMemMapRegionsFromBootInfo(BootInfo: PByte; out Regions: PByte;
  out Count: QWord): Boolean;

{ K6: що кажуть област╕ про [Start, Start+Length). OverlapsRam: ╓ перетин з областями
  kind 0 (в╕льна) чи 1 (зайнята завантажувачем), тобто з оперативною памяттю.
  Covered: кожен байт д╕апазону лежить в як╕йсь област╕ будь-якого роду. False, якщо
  аргументи неправдопод╕бн╕ (нема областей, нульова довжина, переповнення); тод╕
  OverlapsRam=True, Covered=False: за нев╕домого в╕дмовля╓мо. }
function WsmMemMapRange(Regions: PByte; Count, Start, Length: QWord;
  out OverlapsRam, Covered: Boolean): Boolean;

implementation

function ReadU32(P: PByte): LongWord;
begin
  Result := LongWord(P[0]) or (LongWord(P[1]) shl 8) or (LongWord(P[2]) shl 16) or
    (LongWord(P[3]) shl 24);
end;

function ReadU64(P: PByte): QWord;
begin
  Result := QWord(ReadU32(P)) or (QWord(ReadU32(P + 4)) shl 32);
end;

function WsmMemMapDecode(Regions: PByte; Count: QWord; out Summary: TWsmMemSummary): Boolean;
var
  I, First, Last, Size: QWord;
  R: PByte;
begin
  Summary.Regions := 0;
  Summary.UsableRegions := 0;
  Summary.UsableBytes := 0;
  Summary.BootloaderBytes := 0;
  Summary.OtherBytes := 0;
  Summary.HighestUsableEnd := 0;
  Result := False;
  if (Regions = nil) or (Count = 0) or (Count > WSM_MEMMAP_MAX_REGIONS) then
    Exit;
  I := 0;
  while I < Count do
  begin
    R := Regions + PtrUInt(I) * WSM_MEMMAP_REGION_BYTES;
    First := ReadU64(R);
    Last := ReadU64(R + 8);
    if Last < First then
      Exit;
    Size := Last - First;
    case ReadU32(R + 16) of
      0:
        begin
          if Size > High(QWord) - Summary.UsableBytes then
            Exit;
          Summary.UsableBytes := Summary.UsableBytes + Size;
          Inc(Summary.UsableRegions);
          if Last > Summary.HighestUsableEnd then
            Summary.HighestUsableEnd := Last;
        end;
      1:
        begin
          if Size > High(QWord) - Summary.BootloaderBytes then
            Exit;
          Summary.BootloaderBytes := Summary.BootloaderBytes + Size;
        end;
    else
      if Size > High(QWord) - Summary.OtherBytes then
        Exit;
      Summary.OtherBytes := Summary.OtherBytes + Size;
    end;
    Inc(Summary.Regions);
    Inc(I);
  end;
  Result := True;
end;

function WsmMemMapFromBootInfo(BootInfo: PByte; out Summary: TWsmMemSummary): Boolean;
var
  Address: QWord;
begin
  Summary.Regions := 0;
  Summary.UsableRegions := 0;
  Summary.UsableBytes := 0;
  Summary.BootloaderBytes := 0;
  Summary.OtherBytes := 0;
  Summary.HighestUsableEnd := 0;
  if BootInfo = nil then
    Exit(False);
  Address := ReadU64(BootInfo + WSM_MEMMAP_PTR_OFFSET);
  Result := WsmMemMapDecode(PByte(PtrUInt(Address)),
    ReadU64(BootInfo + WSM_MEMMAP_LEN_OFFSET), Summary);
end;

function WsmMemMapRegionsFromBootInfo(BootInfo: PByte; out Regions: PByte;
  out Count: QWord): Boolean;
begin
  Regions := nil;
  Count := 0;
  if BootInfo = nil then
    Exit(False);
  Regions := PByte(PtrUInt(ReadU64(BootInfo + WSM_MEMMAP_PTR_OFFSET)));
  Count := ReadU64(BootInfo + WSM_MEMMAP_LEN_OFFSET);
  Result := (Regions <> nil) and (Count > 0) and (Count <= WSM_MEMMAP_MAX_REGIONS);
  if not Result then
  begin
    Regions := nil;
    Count := 0;
  end;
end;

function WsmMemMapRange(Regions: PByte; Count, Start, Length: QWord;
  out OverlapsRam, Covered: Boolean): Boolean;
var
  I, Pass, First, Last, Cursor, Stop: QWord;
  Moved: Boolean;
  R: PByte;
begin
  OverlapsRam := True;
  Covered := False;
  Result := False;
  if (Regions = nil) or (Count = 0) or (Count > WSM_MEMMAP_MAX_REGIONS) or (Length = 0) then
    Exit;
  if Start > High(QWord) - (Length - 1) then
    Exit;
  Stop := Start + (Length - 1);   { останн╕й байт включно }
  OverlapsRam := False;
  I := 0;
  while I < Count do
  begin
    R := Regions + PtrUInt(I) * WSM_MEMMAP_REGION_BYTES;
    First := ReadU64(R);
    Last := ReadU64(R + 8);          { не включно }
    if Last < First then
    begin
      OverlapsRam := True;
      Exit;
    end;
    if (ReadU32(R + 16) <= 1) and (Last > First) and (First <= Stop) and (Last > Start) then
      OverlapsRam := True;
    Inc(I);
  end;
  { Покриття: руха╓мо курсор через област╕, що його м╕стять; кожен прох╕д або зсува╓
    курсор, або зупиня╓ цикл, тож проход╕в не б╕льше, н╕ж областей. }
  Cursor := Start;
  Pass := 0;
  while (Cursor <= Stop) and (Pass <= Count) do
  begin
    Moved := False;
    I := 0;
    while I < Count do
    begin
      R := Regions + PtrUInt(I) * WSM_MEMMAP_REGION_BYTES;
      First := ReadU64(R);
      Last := ReadU64(R + 8);
      if (First <= Cursor) and (Cursor < Last) then
      begin
        Cursor := Last;
        Moved := True;
      end;
      Inc(I);
    end;
    if not Moved then
      Break;
    Inc(Pass);
  end;
  Covered := Cursor > Stop;
  Result := True;
end;

end.
