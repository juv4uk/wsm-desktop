{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ EPT: друга трансляція адрес, якою гіпервізор бачить пам'ять гостя. Відображення
  тотожне на перші 512 ГіБ. Гігабайт, де є пам'ять (і перші чотири), ділиться на
  сторінки по 2 МіБ: кешована лише та, що вся є пам'яттю за картою прошивки.
  Решта гігабайтів лягає сторінками по 1 ГіБ без кешу, тож вікна пристроїв над
  4 ГіБ накриті без обходу PCI. Одну сторінку 4 КіБ можна зробити сторожовою.

  Чистий модуль: таблиці й фізичні адреси сторінок дає той, хто викликає. Тому
  будову перевіряє самотест на хості. }
unit wsm.ept;
{$mode objfpc}{$J-}{$CODEPAGE UTF8}

interface

const
  WsmEptDirectories = 68;              { гігабайтів із пам'яттю: до 64 ГіБ і дірка }
  WsmEptPages = 3 + WsmEptDirectories; { PML4, PDPT, PT, PD x N }
  WsmEptPagePml4 = 0;
  WsmEptPagePdpt = 1;
  WsmEptPagePt = 2;
  WsmEptPagePd = 3;                    { 3.. }
  WsmEptLimit = QWord(512) shl 30;

  WsmEptRead = 1;
  WsmEptWrite = 2;
  WsmEptExecute = 4;
  WsmEptRwx = 7;
  WsmEptLarge = $80;
  { Тип пам'яті в листі: WB для пам'яті, нуль (без кешу) для всього іншого. }
  WsmEptWriteBack = 6 shl 3;

type
  TWsmEptTable = array[0..511] of QWord;
  PWsmEptTable = ^TWsmEptTable;

  TWsmEpt = record
    Table: array[0..WsmEptPages - 1] of PWsmEptTable;
    Phys: array[0..WsmEptPages - 1] of QWord;
    Directories: LongInt;              { скільки PD зайнято }
    Watched: QWord;                    { фізична адреса сторожової сторінки }
    HasWatch: Boolean;
  end;

{ Table і Phys заповнює той, хто викликає. Regions: області BootInfo (по 24
  байти: початок, кінець, вид). False, коли карти нема, пам'ять не вміщується
  в наявні таблиці чи лежить за 512 ГіБ. }
function WsmEptBuild(var E: TWsmEpt; Regions: PByte; Count: QWord): Boolean;
{ Розбиває 2 МіБ навколо Address на 4 КіБ і забирає запис в одну сторінку.
  Сторожова сторінка одна. }
function WsmEptWatch(var E: TWsmEpt; Address: QWord): Boolean;
procedure WsmEptAllowWrite(var E: TWsmEpt; Allow: Boolean);
{ Запис, який знайде процесор для Address: 0, якщо адреса не відображена. }
function WsmEptEntry(const E: TWsmEpt; Address: QWord): QWord;
function WsmEptPointer(const E: TWsmEpt): QWord;

implementation

uses
  wsm.memmap;          { розмір і найбільша кількість областей }

const
  LargeSize = QWord(1) shl 21;
  GiantSize = QWord(1) shl 30;
  AddressMask = QWord($000FFFFFFFFFF000);
  KindRamMax = 1;                      { 0 вільна, 1 наша; 2 усе інше }

function ReadU32(P: PByte): LongWord;
begin
  Result := PLongWord(P)^;
end;

function ReadU64(P: PByte): QWord;
begin
  Result := PQWord(P)^;
end;

{ Скільки байтів вікна [Start, Start + Size) є пам'яттю. Області прошивки не
  перетинаються, тому перетини можна просто додати, і порядок не важить. }
function RamBytes(Regions: PByte; Count, Start, Size: QWord): QWord;
var
  I, First, Last: QWord;
  R: PByte;
begin
  Result := 0;
  I := 0;
  while I < Count do
  begin
    R := Regions + PtrUInt(I) * WSM_MEMMAP_REGION_BYTES;
    Inc(I);
    if ReadU32(R + 16) > KindRamMax then
      Continue;
    First := ReadU64(R);
    Last := ReadU64(R + 8);
    if First < Start then
      First := Start;
    if Last > Start + Size then
      Last := Start + Size;
    if Last > First then
      Result := Result + (Last - First);
  end;
end;

function RamEnd(Regions: PByte; Count: QWord): QWord;
var
  I: QWord;
  R: PByte;
begin
  Result := 0;
  I := 0;
  while I < Count do
  begin
    R := Regions + PtrUInt(I) * WSM_MEMMAP_REGION_BYTES;
    Inc(I);
    if (ReadU32(R + 16) <= KindRamMax) and (ReadU64(R + 8) > Result) then
      Result := ReadU64(R + 8);
  end;
end;

function WsmEptBuild(var E: TWsmEpt; Regions: PByte; Count: QWord): Boolean;
var
  I, G, Page: LongInt;
  Base, Entry: QWord;
begin
  E.HasWatch := False;
  E.Watched := 0;
  E.Directories := 0;
  for I := 0 to WsmEptPages - 1 do
    FillChar(E.Table[I]^, SizeOf(TWsmEptTable), 0);
  if (Regions = nil) or (Count = 0) or (Count > WSM_MEMMAP_MAX_REGIONS) or
     (RamEnd(Regions, Count) > WsmEptLimit) then
    Exit(False);
  E.Table[WsmEptPagePml4]^[0] := E.Phys[WsmEptPagePdpt] or WsmEptRwx;
  for G := 0 to 511 do
  begin
    Base := QWord(G) * GiantSize;
    if (G >= 4) and (RamBytes(Regions, Count, Base, GiantSize) = 0) then
    begin
      E.Table[WsmEptPagePdpt]^[G] := Base or WsmEptRwx or WsmEptLarge;
      Continue;
    end;
    if E.Directories >= WsmEptDirectories then
      Exit(False);
    Page := WsmEptPagePd + E.Directories;
    Inc(E.Directories);
    E.Table[WsmEptPagePdpt]^[G] := E.Phys[Page] or WsmEptRwx;
    for I := 0 to 511 do
    begin
      Entry := (Base + QWord(I) * LargeSize) or WsmEptRwx or WsmEptLarge;
      if RamBytes(Regions, Count, Base + QWord(I) * LargeSize, LargeSize) = LargeSize then
        Entry := Entry or WsmEptWriteBack;
      E.Table[Page]^[I] := Entry;
    end;
  end;
  Result := True;
end;

{ Таблиця PD для адреси; nil, коли гігабайт лежить однією сторінкою або відсутній. }
function Directory(const E: TWsmEpt; Address: QWord): PWsmEptTable;
var
  Entry: QWord;
  I: LongInt;
begin
  Result := nil;
  if Address >= WsmEptLimit then
    Exit;
  Entry := E.Table[WsmEptPagePdpt]^[Address shr 30];
  if (Entry = 0) or ((Entry and WsmEptLarge) <> 0) then
    Exit;
  for I := WsmEptPagePd to WsmEptPagePd + E.Directories - 1 do
    if E.Phys[I] = (Entry and AddressMask) then
      Exit(E.Table[I]);
end;

function WsmEptWatch(var E: TWsmEpt; Address: QWord): Boolean;
var
  Base, Kind: QWord;
  Pd: PWsmEptTable;
  I: LongInt;
begin
  Pd := Directory(E, Address);
  if E.HasWatch or (Pd = nil) then
    Exit(False);
  Base := Address and not (LargeSize - 1);
  Kind := Pd^[(Address shr 21) and 511] and WsmEptWriteBack;
  for I := 0 to 511 do
    E.Table[WsmEptPagePt]^[I] := (Base + QWord(I) shl 12) or WsmEptRwx or Kind;
  Pd^[(Address shr 21) and 511] := E.Phys[WsmEptPagePt] or WsmEptRwx;
  E.Watched := Address and AddressMask;
  E.HasWatch := True;
  WsmEptAllowWrite(E, False);
  Result := True;
end;

procedure WsmEptAllowWrite(var E: TWsmEpt; Allow: Boolean);
var
  Index: LongInt;
begin
  if not E.HasWatch then
    Exit;
  Index := (E.Watched shr 12) and 511;
  if Allow then
    E.Table[WsmEptPagePt]^[Index] := E.Table[WsmEptPagePt]^[Index] or WsmEptWrite
  else
    E.Table[WsmEptPagePt]^[Index] := E.Table[WsmEptPagePt]^[Index] and not QWord(WsmEptWrite);
end;

function WsmEptEntry(const E: TWsmEpt; Address: QWord): QWord;
var
  Pd: PWsmEptTable;
begin
  if Address >= WsmEptLimit then
    Exit(0);
  Pd := Directory(E, Address);
  if Pd = nil then
    Exit(E.Table[WsmEptPagePdpt]^[Address shr 30]);
  Result := Pd^[(Address shr 21) and 511];
  if (Result and WsmEptLarge) = 0 then
    Result := E.Table[WsmEptPagePt]^[(Address shr 12) and 511];
end;

{ WB для самих таблиць, чотири рівні. }
function WsmEptPointer(const E: TWsmEpt): QWord;
begin
  Result := E.Phys[WsmEptPagePml4] or 6 or (3 shl 3);
end;

end.
