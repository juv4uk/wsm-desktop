{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ EPT: друга трансляція адрес, якою гіпервізор бачить пам'ять гостя. Відображення
  тотожне на перші 512 ГіБ. Гігабайт, де є пам'ять (і перші чотири), ділиться на
  сторінки по 2 МіБ: кешована лише та, що вся є пам'яттю за картою прошивки.
  Решта гігабайтів лягає сторінками по 1 ГіБ без кешу, тож вікна пристроїв над
  4 ГіБ накриті без обходу PCI. Кілька сторінок 4 КіБ можна зробити сторожовими:
  щодо запису або щодо будь-якого доступу.

  Чистий модуль: таблиці й фізичні адреси сторінок дає той, хто викликає. Тому
  будову перевіряє самотест на хості. }
unit wsm.ept;
{$mode fpc}{$J-}{$CODEPAGE UTF8}

interface

const
  WsmEptDirectories = 68;              { гігабайтів із пам'яттю: до 64 ГіБ і дірка }
  WsmEptWatchMax = 4;                  { сторожових сторінок }
  WsmEptPages = 2 + WsmEptWatchMax + WsmEptDirectories; { PML4, PDPT, PT x M, PD x N }
  WsmEptPagePml4 = 0;
  WsmEptPagePdpt = 1;
  WsmEptPagePt = 2;
  WsmEptPagePd = WsmEptPagePt + WsmEptWatchMax;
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

  TWsmEptWatched = record
    Page: QWord;                       { фізична адреса сторінки }
    Reads: Boolean;                    { True: ловимо й читання }
  end;

  TWsmEpt = record
    Table: array[0..WsmEptPages - 1] of PWsmEptTable;
    Phys: array[0..WsmEptPages - 1] of QWord;
    Directories: LongInt;              { скільки PD зайнято }
    Watch: array[0..WsmEptWatchMax - 1] of TWsmEptWatched;
    Watches: LongInt;
    Splits: LongInt;                   { скільки PT зайнято }
  end;

{ Table і Phys заповнює той, хто викликає. Regions: області BootInfo (по 24
  байти: початок, кінець, вид). False, коли карти нема, пам'ять не вміщується
  в наявні таблиці чи лежить за 512 ГіБ. }
function WsmEptBuild(var E: TWsmEpt; Regions: PByte; Count: QWord): Boolean;
{ Розбиває 2 МіБ навколо Address на 4 КіБ і забирає в однієї сторінки запис,
  а з Reads усі права. Відмова: сторінок уже WsmEptWatchMax, ця вже стоїть,
  адреса лежить на гігабайтній сторінці або не відображена. }
function WsmEptWatch(var E: TWsmEpt; Address: QWord; Reads: Boolean): Boolean;
function WsmEptWatched(const E: TWsmEpt; Address: QWord): Boolean;
{ Тимчасово дозволяє все (на одну команду) або забирає знову. }
procedure WsmEptAllow(var E: TWsmEpt; Address: QWord; Allow: Boolean);
{ Забирає права в усіх сторожових. }
procedure WsmEptProtectAll(var E: TWsmEpt);
{ Запис, який знайде процесор для Address: 0, якщо адреса не відображена. }
function WsmEptEntry(const E: TWsmEpt; Address: QWord): QWord;
function WsmEptPointer(const E: TWsmEpt): QWord;
{ Де закінчується пам'ять за картою прошивки. }
function WsmEptRamEnd(Regions: PByte; Count: QWord): QWord;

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
  ReadU32 := PLongWord(P)^;
end;

function ReadU64(P: PByte): QWord;
begin
  ReadU64 := PQWord(P)^;
end;

{ Скільки байтів вікна [Start, Start + Size) є пам'яттю. Області прошивки не
  перетинаються, тому перетини можна просто додати, і порядок не важить. }
function RamBytes(Regions: PByte; Count, Start, Size: QWord): QWord;
var
  I, First, Last: QWord;
  R: PByte;
begin
  RamBytes := 0;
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
      RamBytes := RamBytes + (Last - First);
  end;
end;

function RamEnd(Regions: PByte; Count: QWord): QWord;
var
  I: QWord;
  R: PByte;
begin
  RamEnd := 0;
  I := 0;
  while I < Count do
  begin
    R := Regions + PtrUInt(I) * WSM_MEMMAP_REGION_BYTES;
    Inc(I);
    if (ReadU32(R + 16) <= KindRamMax) and (ReadU64(R + 8) > RamEnd) then
      RamEnd := ReadU64(R + 8);
  end;
end;

function WsmEptRamEnd(Regions: PByte; Count: QWord): QWord;
begin
  WsmEptRamEnd := RamEnd(Regions, Count);
end;

function WsmEptBuild(var E: TWsmEpt; Regions: PByte; Count: QWord): Boolean;
var
  I, G, Page: LongInt;
  Base, Entry: QWord;
begin
  E.Watches := 0;
  E.Splits := 0;
  E.Directories := 0;
  for I := 0 to WsmEptPages - 1 do
    FillChar(E.Table[I]^, SizeOf(TWsmEptTable), 0);
  if (Regions = nil) or (Count = 0) or (Count > WSM_MEMMAP_MAX_REGIONS) or
     (RamEnd(Regions, Count) > WsmEptLimit) then
    begin WsmEptBuild := False; Exit; end;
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
      begin WsmEptBuild := False; Exit; end;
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
  WsmEptBuild := True;
end;

{ Таблиця PD для адреси; nil, коли гігабайт лежить однією сторінкою або відсутній. }
function Directory(const E: TWsmEpt; Address: QWord): PWsmEptTable;
var
  Entry: QWord;
  I: LongInt;
begin
  Directory := nil;
  if Address >= WsmEptLimit then
    Exit;
  Entry := E.Table[WsmEptPagePdpt]^[Address shr 30];
  if (Entry = 0) or ((Entry and WsmEptLarge) <> 0) then
    Exit;
  for I := WsmEptPagePd to WsmEptPagePd + E.Directories - 1 do
    if E.Phys[I] = (Entry and AddressMask) then
      begin Directory := E.Table[I]; Exit; end;
end;

{ PT, у яку веде запис PD; nil, коли ці 2 МіБ ще не розбиті. }
function SplitTable(const E: TWsmEpt; Entry: QWord): PWsmEptTable;
var
  I: LongInt;
begin
  SplitTable := nil;
  if (Entry and WsmEptLarge) <> 0 then
    Exit;
  for I := WsmEptPagePt to WsmEptPagePt + E.Splits - 1 do
    if E.Phys[I] = (Entry and AddressMask) then
      begin SplitTable := E.Table[I]; Exit; end;
end;

function WatchIndex(const E: TWsmEpt; Address: QWord): LongInt;
var
  I: LongInt;
begin
  WatchIndex := -1;
  for I := 0 to E.Watches - 1 do
    if E.Watch[I].Page = (Address and AddressMask) then
      begin WatchIndex := I; Exit; end;
end;

function WsmEptWatched(const E: TWsmEpt; Address: QWord): Boolean;
begin
  WsmEptWatched := WatchIndex(E, Address) >= 0;
end;

procedure WsmEptAllow(var E: TWsmEpt; Address: QWord; Allow: Boolean);
var
  Pd, Pt: PWsmEptTable;
  W, Index: LongInt;
  Entry: QWord;
begin
  W := WatchIndex(E, Address);
  Pd := Directory(E, Address);
  if (W < 0) or (Pd = nil) then
    Exit;
  Pt := SplitTable(E, Pd^[(Address shr 21) and 511]);
  if Pt = nil then
    Exit;
  Index := (Address shr 12) and 511;
  Entry := Pt^[Index] or WsmEptRwx;
  if not Allow then
    if E.Watch[W].Reads then
      Entry := Entry and not QWord(WsmEptRwx)      { без читання не буває й виконання }
    else
      Entry := Entry and not QWord(WsmEptWrite);
  Pt^[Index] := Entry;
end;

procedure WsmEptProtectAll(var E: TWsmEpt);
var
  I: LongInt;
begin
  for I := 0 to E.Watches - 1 do
    WsmEptAllow(E, E.Watch[I].Page, False);
end;

function WsmEptWatch(var E: TWsmEpt; Address: QWord; Reads: Boolean): Boolean;
var
  Base, Kind, Entry: QWord;
  Pd: PWsmEptTable;
  I, Page, Slot: LongInt;
begin
  Pd := Directory(E, Address);
  if (Pd = nil) or (E.Watches >= WsmEptWatchMax) or WsmEptWatched(E, Address) then
    begin WsmEptWatch := False; Exit; end;
  Slot := (Address shr 21) and 511;
  Entry := Pd^[Slot];
  if (Entry and WsmEptLarge) <> 0 then
  begin
    { розбиваємо: усі 512 сторінок дістають той самий тип пам'яті }
    Page := WsmEptPagePt + E.Splits;
    Inc(E.Splits);
    Base := Address and not (LargeSize - 1);
    Kind := Entry and WsmEptWriteBack;
    for I := 0 to 511 do
      E.Table[Page]^[I] := (Base + QWord(I) shl 12) or WsmEptRwx or Kind;
    Pd^[Slot] := E.Phys[Page] or WsmEptRwx;
  end;
  E.Watch[E.Watches].Page := Address and AddressMask;
  E.Watch[E.Watches].Reads := Reads;
  Inc(E.Watches);
  WsmEptAllow(E, Address, False);
  WsmEptWatch := True;
end;

function WsmEptEntry(const E: TWsmEpt; Address: QWord): QWord;
var
  Pd, Pt: PWsmEptTable;
begin
  if Address >= WsmEptLimit then
    begin WsmEptEntry := 0; Exit; end;
  Pd := Directory(E, Address);
  if Pd = nil then
    begin WsmEptEntry := E.Table[WsmEptPagePdpt]^[Address shr 30]; Exit; end;
  WsmEptEntry := Pd^[(Address shr 21) and 511];
  Pt := SplitTable(E, WsmEptEntry);
  if Pt <> nil then
    WsmEptEntry := Pt^[(Address shr 12) and 511];
end;

{ WB для самих таблиць, чотири рівні. }
function WsmEptPointer(const E: TWsmEpt): QWord;
begin
  WsmEptPointer := E.Phys[WsmEptPagePml4] or 6 or (3 shl 3);
end;

end.
