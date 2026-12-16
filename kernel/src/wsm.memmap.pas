{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  H1 (ADR 0033): карта фізичної пам'яті з BootInfo (bootloader 0.11.17). Чисте декодування байтів,
  без RTL. Область це 24 байти: start (u64), end (u64, не включно), kind (u32: 0 вільна, 1 зайнята
  завантажувачем, 2 і 3 невідома від UEFI чи BIOS) і 4 байти коду прошивки.
}
unit wsm.memmap;

{$mode objfpc}{$J-}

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
function WsmMemMapDecode(Regions: PByte; Count: QWord; out Summary: TWsmMemSummary): Boolean;
function WsmMemMapFromBootInfo(BootInfo: PByte; out Summary: TWsmMemSummary): Boolean;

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

end.
