{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K2 (ADR 0032): таблиці сторінок ядра x86_64 — чотири рівні, сторінки 2 MiB.

  Модуль лише будує таблиці в арені, яку дає викликач, і вміє пройти їх назад
  (Translate). Він не вмикає пейджинг, не пише CR3, не читає CR0 і не чіпає
  пристроїв: увімкнення режиму — окремий крок із власним прийманням у QEMU.

  Арена мусить бути придатною для запису, вирівняною на 4096 і містити стільки
  таблиць, скільки потрібно: PML4 + по одній PDPT на кожен 1 GiB + по одній PD на
  кожен 1 GiB (тобто 3 таблиці на перший гігабайт, далі +2 на гігабайт).
  Таблиці зв'язуються адресою як є, тобто арена має бути в тотожному відображенні
  (identity), у якому фізична адреса дорівнює віртуальній — саме так ядро й
  починає роботу після завантажувача.

  Відмова завжди явна: замала арена, невирівняна арена, нульова межа або
  неініціалізована структура дають False, і після False Translate теж відмовляє.
}
unit wsm.paging;

{$mode objfpc}{$H+}{$J-}{$CODEPAGE UTF8}

interface

const
  WSM_PAGING_PAGE_BYTES = 4096;
  WSM_PAGING_ENTRIES = 512;
  WSM_PAGING_LARGE_BYTES = 2 * 1024 * 1024;        { один запис PD, біт PS }
  WSM_PAGING_HUGE_BYTES = 1024 * 1024 * 1024;      { один запис PDPT, біт PS }

  WSM_PAGING_PRESENT = QWord(1);
  WSM_PAGING_WRITABLE = QWord(2);
  WSM_PAGING_USER = QWord(4);
  WSM_PAGING_LARGE = QWord($80);
  WSM_PAGING_NO_EXEC = QWord(1) shl 63;

  { Біти 12..51 — адреса таблиці або кадру. }
  WSM_PAGING_ADDRESS_MASK = QWord($000FFFFFFFFFF000);
  { Те саме для сторінки 2 MiB: молодші 21 біт належать зсуву. }
  WSM_PAGING_LARGE_MASK = QWord($000FFFFFFFE00000);
  { Те саме для сторінки 1 GiB: молодші 30 біт належать зсуву. }
  WSM_PAGING_HUGE_MASK = QWord($000FFFFFC0000000);

  { Найменша арена: PML4 + PDPT + PD. }
  WSM_PAGING_MIN_ARENA_BYTES = 3 * 4096;

type
  TWsmPagingStats = record
    Root: QWord;
    Tables: LongInt;
    MappedBytes: QWord;
    ArenaBytes: PtrUInt;
    ArenaUsed: PtrUInt;
  end;

  TWsmPaging = record
    Arena: PByte;
    ArenaBytes: PtrUInt;
    NextOffset: PtrUInt;
    Root: PQWord;
    Flags: QWord;
    Tables: LongInt;
    MappedBytes: QWord;
    Initialized: Boolean;
  end;

{ Готує PML4 у першому кілобайті арени. Flags додаються до кожного запису
  (типово WSM_PAGING_WRITABLE). False — арена не придатна, і P недійсний. }
function WsmPagingInit(var P: TWsmPaging; Arena: PByte; ArenaBytes: PtrUInt;
  Flags: QWord): Boolean;

{ Тотожне відображення [0, Limit) сторінками 2 MiB. Повторний виклик з тим самим
  або меншим Limit нічого не дублює. False — арена вичерпалась або Limit = 0;
  після False P недійсний, і половину таблиць не використовувати. }
function WsmPagingMapIdentity2MiB(var P: TWsmPaging; Limit: QWord): Boolean;

{ Пройти таблиці: що фізично стоїть за Virt і якою сторінкою. False — запис
  відсутній, тобто адреса не відображена. }
function WsmPagingTranslate(const P: TWsmPaging; Virt: QWord;
  out Phys: QWord; out PageBytes: QWord): Boolean;

{ Фізична адреса кореня (те, що йде в CR3). }
function WsmPagingRootPhysical(const P: TWsmPaging): QWord;

function WsmPagingStats(const P: TWsmPaging): TWsmPagingStats;

implementation

procedure ZeroTable(P: PQWord);
var
  I: LongInt;
begin
  I := 0;
  while I < WSM_PAGING_ENTRIES do
  begin
    P[I] := 0;
    Inc(I);
  end;
end;

function TakeTable(var P: TWsmPaging; out Offset: PtrUInt): Boolean;
begin
  Result := False;
  Offset := 0;
  if P.Arena = nil then
    Exit;
  if P.NextOffset + WSM_PAGING_PAGE_BYTES > P.ArenaBytes then
    Exit;                            { арена вичерпалась — явна відмова }
  Offset := P.NextOffset;
  Inc(P.NextOffset, WSM_PAGING_PAGE_BYTES);
  ZeroTable(PQWord(P.Arena + Offset));
  Inc(P.Tables);
  Result := True;
end;

function WsmPagingInit(var P: TWsmPaging; Arena: PByte; ArenaBytes: PtrUInt;
  Flags: QWord): Boolean;
begin
  P.Arena := nil;
  P.ArenaBytes := 0;
  P.NextOffset := 0;
  P.Root := nil;
  P.Flags := 0;
  P.Tables := 0;
  P.MappedBytes := 0;
  P.Initialized := False;
  Result := False;

  if Arena = nil then
    Exit;
  if (PtrUInt(Arena) and (WSM_PAGING_PAGE_BYTES - 1)) <> 0 then
    Exit;                            { невирівняна арена — відмова }
  if ArenaBytes < WSM_PAGING_MIN_ARENA_BYTES then
    Exit;

  P.Arena := Arena;
  P.ArenaBytes := ArenaBytes;
  P.Flags := Flags;
  P.Root := PQWord(Arena);
  ZeroTable(P.Root);
  P.Tables := 1;
  P.NextOffset := WSM_PAGING_PAGE_BYTES;
  P.Initialized := True;
  Result := True;
end;

function WsmPagingMapIdentity2MiB(var P: TWsmPaging; Limit: QWord): Boolean;
var
  Addr, Entry: QWord;
  I4, I3, I2: LongInt;
  Pml4, Pdpt, Pd: PQWord;
  Offset: PtrUInt;
begin
  Result := False;
  if (not P.Initialized) or (Limit = 0) then
    Exit;

  Addr := 0;
  while Addr < Limit do
  begin
    I4 := LongInt((Addr shr 39) and (WSM_PAGING_ENTRIES - 1));
    I3 := LongInt((Addr shr 30) and (WSM_PAGING_ENTRIES - 1));
    I2 := LongInt((Addr shr 21) and (WSM_PAGING_ENTRIES - 1));

    Pml4 := P.Root;
    Entry := Pml4[I4];
    if (Entry and WSM_PAGING_PRESENT) = 0 then
    begin
      if not TakeTable(P, Offset) then
      begin
        P.Initialized := False;
        Exit;
      end;
      Entry := QWord(P.Arena + Offset) or P.Flags or WSM_PAGING_PRESENT;
      Pml4[I4] := Entry;
    end;

    Pdpt := PQWord(PtrUInt(Entry and WSM_PAGING_ADDRESS_MASK));
    Entry := Pdpt[I3];
    if (Entry and WSM_PAGING_PRESENT) = 0 then
    begin
      if not TakeTable(P, Offset) then
      begin
        P.Initialized := False;
        Exit;
      end;
      Entry := QWord(P.Arena + Offset) or P.Flags or WSM_PAGING_PRESENT;
      Pdpt[I3] := Entry;
    end;

    Pd := PQWord(PtrUInt(Entry and WSM_PAGING_ADDRESS_MASK));
    if (Pd[I2] and WSM_PAGING_PRESENT) = 0 then
    begin
      Pd[I2] := (Addr and WSM_PAGING_LARGE_MASK) or P.Flags or
        WSM_PAGING_PRESENT or WSM_PAGING_LARGE;
      Inc(P.MappedBytes, WSM_PAGING_LARGE_BYTES);
    end;

    Inc(Addr, WSM_PAGING_LARGE_BYTES);
  end;
  Result := True;
end;

function WsmPagingTranslate(const P: TWsmPaging; Virt: QWord;
  out Phys: QWord; out PageBytes: QWord): Boolean;
var
  Entry: QWord;
  I4, I3, I2, I1: LongInt;
  Pml4, Pdpt, Pd, Pt: PQWord;
begin
  Result := False;
  Phys := 0;
  PageBytes := 0;
  if (not P.Initialized) or (P.Root = nil) then
    Exit;

  I4 := LongInt((Virt shr 39) and (WSM_PAGING_ENTRIES - 1));
  I3 := LongInt((Virt shr 30) and (WSM_PAGING_ENTRIES - 1));
  I2 := LongInt((Virt shr 21) and (WSM_PAGING_ENTRIES - 1));
  I1 := LongInt((Virt shr 12) and (WSM_PAGING_ENTRIES - 1));

  Pml4 := P.Root;
  Entry := Pml4[I4];
  if (Entry and WSM_PAGING_PRESENT) = 0 then
    Exit;

  Pdpt := PQWord(PtrUInt(Entry and WSM_PAGING_ADDRESS_MASK));
  Entry := Pdpt[I3];
  if (Entry and WSM_PAGING_PRESENT) = 0 then
    Exit;
  if (Entry and WSM_PAGING_LARGE) <> 0 then
  begin
    Phys := (Entry and WSM_PAGING_HUGE_MASK) + (Virt and (WSM_PAGING_HUGE_BYTES - 1));
    PageBytes := WSM_PAGING_HUGE_BYTES;
    Exit(True);
  end;

  Pd := PQWord(PtrUInt(Entry and WSM_PAGING_ADDRESS_MASK));
  Entry := Pd[I2];
  if (Entry and WSM_PAGING_PRESENT) = 0 then
    Exit;
  if (Entry and WSM_PAGING_LARGE) <> 0 then
  begin
    Phys := (Entry and WSM_PAGING_LARGE_MASK) + (Virt and (WSM_PAGING_LARGE_BYTES - 1));
    PageBytes := WSM_PAGING_LARGE_BYTES;
    Exit(True);
  end;

  Pt := PQWord(PtrUInt(Entry and WSM_PAGING_ADDRESS_MASK));
  Entry := Pt[I1];
  if (Entry and WSM_PAGING_PRESENT) = 0 then
    Exit;
  Phys := (Entry and WSM_PAGING_ADDRESS_MASK) + (Virt and (WSM_PAGING_PAGE_BYTES - 1));
  PageBytes := WSM_PAGING_PAGE_BYTES;
  Result := True;
end;

function WsmPagingRootPhysical(const P: TWsmPaging): QWord;
begin
  Result := QWord(P.Root);
end;

function WsmPagingStats(const P: TWsmPaging): TWsmPagingStats;
begin
  Result.Root := QWord(P.Root);
  Result.Tables := P.Tables;
  Result.MappedBytes := P.MappedBytes;
  Result.ArenaBytes := P.ArenaBytes;
  Result.ArenaUsed := P.NextOffset;
end;

end.
