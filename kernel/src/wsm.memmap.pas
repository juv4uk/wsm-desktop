{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  H1 (ADR 0033): карта фізичної пам'яті з BootInfo (bootloader 0.11.17). Чисте декодування байтів,
  без RTL. Область це 24 байти: start (u64), end (u64, не включно), kind (u32: 0 вільна, 1 зайнята
  завантажувачем, 2 і 3 невідома від UEFI чи BIOS) і 4 байти коду прошивки.
}
unit wsm.memmap;

{$mode fpc}{$J-}{$CODEPAGE UTF8}

interface

const
  WSM_MEMMAP_REGION_BYTES = 24;
  WSM_MEMMAP_MAX_REGIONS = 4096;
  WSM_MEMMAP_PTR_OFFSET = $08;   { у BootInfo: вказівник на області }
  WSM_MEMMAP_LEN_OFFSET = $10;   { у BootInfo: їх кількість }

type
  TWsmMemSummary = record
    Regions: LongInt;
    UsableRegions: LongInt;
    UsableBytes: QWord;
    BootloaderBytes: QWord;
    OtherBytes: QWord;
    HighestUsableEnd: QWord;
  end;

{ False, якщо дані неправдоподібні (нема областей, забагато, кінець перед початком, переповнення
  суми); Summary тоді не використовувати. }
function WsmMemMapDecode(Regions: PByte; Count: QWord; var Summary: TWsmMemSummary): Boolean;
function WsmMemMapFromBootInfo(BootInfo: PByte; var Summary: TWsmMemSummary): Boolean;

{ K6: вказівник і кількість областей з BootInfo. False, якщо їх нема або забагато. }
function WsmMemMapRegionsFromBootInfo(BootInfo: PByte; var Regions: PByte;
  var Count: QWord): Boolean;

{ K6: що кажуть області про [Start, Start+Length). OverlapsRam: є перетин з областями
  kind 0 (вільна) чи 1 (зайнята завантажувачем), тобто з оперативною памяттю.
  Covered: кожен байт діапазону лежить в якійсь області будь-якого роду. False, якщо
  аргументи неправдоподібні (нема областей, нульова довжина, переповнення); тоді
  OverlapsRam=True, Covered=False: за невідомого відмовляємо. }
function WsmMemMapRange(Regions: PByte; Count, Start, Length: QWord;
  var OverlapsRam, Covered: Boolean): Boolean;

implementation

function ReadU32(P: PByte): LongWord;
begin
  ReadU32 := LongWord(P[0]) or (LongWord(P[1]) shl 8) or (LongWord(P[2]) shl 16) or
    (LongWord(P[3]) shl 24);
end;

function ReadU64(P: PByte): QWord;
begin
  ReadU64 := QWord(ReadU32(P)) or (QWord(ReadU32(P + 4)) shl 32);
end;

function WsmMemMapDecode(Regions: PByte; Count: QWord; var Summary: TWsmMemSummary): Boolean;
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
  WsmMemMapDecode := False;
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
  WsmMemMapDecode := True;
end;

function WsmMemMapFromBootInfo(BootInfo: PByte; var Summary: TWsmMemSummary): Boolean;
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
    begin WsmMemMapFromBootInfo := False; Exit; end;
  Address := ReadU64(BootInfo + WSM_MEMMAP_PTR_OFFSET);
  WsmMemMapFromBootInfo := WsmMemMapDecode(PByte(PtrUInt(Address)),
    ReadU64(BootInfo + WSM_MEMMAP_LEN_OFFSET), Summary);
end;

function WsmMemMapRegionsFromBootInfo(BootInfo: PByte; var Regions: PByte;
  var Count: QWord): Boolean;
begin
  Regions := nil;
  Count := 0;
  if BootInfo = nil then
    begin WsmMemMapRegionsFromBootInfo := False; Exit; end;
  Regions := PByte(PtrUInt(ReadU64(BootInfo + WSM_MEMMAP_PTR_OFFSET)));
  Count := ReadU64(BootInfo + WSM_MEMMAP_LEN_OFFSET);
  WsmMemMapRegionsFromBootInfo := (Regions <> nil) and (Count > 0) and (Count <= WSM_MEMMAP_MAX_REGIONS);
  if not WsmMemMapRegionsFromBootInfo then
  begin
    Regions := nil;
    Count := 0;
  end;
end;

function WsmMemMapRange(Regions: PByte; Count, Start, Length: QWord;
  var OverlapsRam, Covered: Boolean): Boolean;
var
  I, Pass, First, Last, Cursor, Stop: QWord;
  Moved: Boolean;
  R: PByte;
begin
  OverlapsRam := True;
  Covered := False;
  WsmMemMapRange := False;
  if (Regions = nil) or (Count = 0) or (Count > WSM_MEMMAP_MAX_REGIONS) or (Length = 0) then
    Exit;
  if Start > High(QWord) - (Length - 1) then
    Exit;
  Stop := Start + (Length - 1);   { останній байт включно }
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
  { Покриття: рухаємо курсор через області, що його містять; кожен прохід або зсуває
    курсор, або зупиняє цикл, тож проходів не більше, ніж областей. }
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
  WsmMemMapRange := True;
end;

end.
