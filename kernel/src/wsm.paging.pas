{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K2 (ADR 0032): таблиці сторінок ядра x86_64 — чотири рівні, сторінки 2 MiB.

  Модуль лише будує таблиці в арені, яку дає викликач, і вміє пройти їх назад
  (Translate). Він не вмикає пейджинг, не пише CR3, не читає CR0 і не чіпає
  пристроїв: увімкнення режиму — окремий крок із власним прийманням у QEMU.

  Арена приходить двома значеннями: вказівником, яким ядро пише, і фізичною
  адресою, яку бачить процесор. Записи таблиць містять саме фізичні адреси, а
  зворотний переклад для обходу береться як «фізична + (вказівник − фізична)»,
  тобто лінійне відображення. Ні тотожного відображення, ні його відсутності
  модуль не припускає: обидва числа дає викликач, зсув обчислюється з них, і
  нуль тут — такий самий випадок, як і будь-який інший. Якщо відображення
  викликача не лінійне, Translate не використовуйте: будувати таблиці це не
  заважає, а обхід — ні.

  Два рівні сторінок: 2 MiB (запис PD) і 1 GiB (запис PDPT). Змішувати їх в
  одному гігабайті не можна — запис PDPT або вказує на PD, або сам є сторінкою
  1 GiB. Обидва рівні відмовляють на такому перетині замість того, щоб
  трактувати чужий запис як свій: інакше 2 MiB-відображення писало б у пам'ять
  за адресою сторінки 1 GiB.

  Відмова завжди явна: замала або невирівняна арена, нульова фізична адреса,
  нульова чи невирівняна межа, вичерпана арена — усе це False, і після False
  структура недійсна, а Translate теж відмовляє.
}
unit wsm.paging;

{$mode fpc}{$H+}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm.frames;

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
  { Скільки таблиць може взяти WsmPagingArenaFromFrames за один раз. }
  WSM_PAGING_MAX_ARENA_TABLES = 64;

type
  TWsmPagingStats = record
    Root: QWord;
    Tables: LongInt;
    MappedBytes: QWord;
    ArenaBytes: PtrUInt;
    ArenaUsed: PtrUInt;
    ArenaPhysical: QWord;
    Delta: QWord;
  end;

  TWsmPaging = record
    Arena: PByte;
    ArenaPhysical: QWord;
    ArenaBytes: PtrUInt;
    NextOffset: PtrUInt;
    Root: PQWord;
    Delta: QWord;
    Flags: QWord;
    Tables: LongInt;
    MappedBytes: QWord;
    Initialized: Boolean;
  end;

{ Готує PML4 у першій таблиці арени. Arena — вказівник для запису, ArenaPhysical —
  фізична адреса тієї самої арени; обидва мусять бути вирівняні на 4096, а
  фізична ще й не нульова (кадр 0 завжди зарезервований). Flags додаються до
  кожного запису (типово WSM_PAGING_WRITABLE). }
function WsmPagingInit(var P: TWsmPaging; Arena: PByte; ArenaBytes: PtrUInt;
  ArenaPhysical: QWord; Flags: QWord): Boolean;

{ Тотожне відображення [0, Limit) сторінками 2 MiB. Limit мусить бути кратний
  2 MiB: останню неповну сторінку модуль не відображає мовчки. Повторний виклик
  з тим самим або меншим Limit нічого не дублює.

  Непридатний Limit — False, і P лишається недоторканим. Вичерпана арена або
  перетин із уже відображеним гігабайтом — False, і після цього P недійсний:
  половину таблиць використовувати не можна. }
function WsmPagingMapIdentity2MiB(var P: TWsmPaging; Limit: QWord): Boolean;

{ Вікно [VirtBase, VirtBase + Limit) → [PhysBase, PhysBase + Limit) сторінками
  1 GiB. Обидві бази й межа мусять бути кратні 1 GiB. Потрібне ядру, яке живе у
  вищій половині: образ скомпонований на 0xffffffff80000000, а фізична пам'ять
  доступна через вікно завантажувача, тож тотожного відображення тут замало.

  Непридатні аргументи — False, і P лишається недоторканим. Перетин із уже
  відображеним гігабайтом або вичерпана арена — False, і після цього P
  недійсний. }
function WsmPagingMapWindow1GiB(var P: TWsmPaging; VirtBase, PhysBase,
  Limit: QWord): Boolean;

{ Тотожне відображення [0, Limit) сторінками 1 GiB. Limit мусить бути кратний
  1 GiB. Так закривають увесь фізичний простір, до якого ядро може торкнутися,
  двома таблицями: 512 GiB на одну PDPT.

  Непридатний Limit — False, і P лишається недоторканим. Уже наявні 2 MiB-
  сторінки в цьому гігабайті або вичерпана арена — False, і після цього P
  недійсний. }
function WsmPagingMapIdentity1GiB(var P: TWsmPaging; Limit: QWord): Boolean;

{ Пройти таблиці: що фізично стоїть за Virt і якою сторінкою. False — запис
  відсутній, тобто адреса не відображена. }
function WsmPagingTranslate(const P: TWsmPaging; Virt: QWord;
  var Phys: QWord; var PageBytes: QWord): Boolean;

{ Фізична адреса кореня (те, що йде в CR3). }
function WsmPagingRootPhysical(const P: TWsmPaging): QWord;

function WsmPagingStats(const P: TWsmPaging): TWsmPagingStats;

{ Арена таблиць із розподільника кадрів wsm.frames: Count послідовних кадрів.
  Таблиці зв'язуються лінійно, тому розрив у арені зламав би зв'язок: якщо
  розподільник видав несуміжні кадри, узяті кадри повертаються і функція
  відмовляє, нічого не лишивши за собою. Delta — зсув лінійного відображення:
  вказівник = фізична адреса + Delta. }
function WsmPagingArenaFromFrames(var F: TWsmFrames; Count, Delta: QWord;
  var Arena: PByte; var ArenaPhysical: QWord; var ArenaBytes: PtrUInt): Boolean;

implementation

{ Фізична адреса → вказівник за лінійним відображенням викликача. }
function PtrAt(const P: TWsmPaging; Physical: QWord): PQWord;
begin
  PtrAt := PQWord(PtrUInt(Physical + P.Delta));
end;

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

function TakeTable(var P: TWsmPaging; var Offset: PtrUInt): Boolean;
begin
  TakeTable := False;
  Offset := 0;
  if P.Arena = nil then
    Exit;
  if P.NextOffset + WSM_PAGING_PAGE_BYTES > P.ArenaBytes then
    Exit;                            { арена вичерпалась — явна відмова }
  Offset := P.NextOffset;
  Inc(P.NextOffset, WSM_PAGING_PAGE_BYTES);
  ZeroTable(PQWord(P.Arena + Offset));
  Inc(P.Tables);
  TakeTable := True;
end;

function WsmPagingInit(var P: TWsmPaging; Arena: PByte; ArenaBytes: PtrUInt;
  ArenaPhysical: QWord; Flags: QWord): Boolean;
begin
  P.Arena := nil;
  P.ArenaPhysical := 0;
  P.ArenaBytes := 0;
  P.NextOffset := 0;
  P.Root := nil;
  P.Delta := 0;
  P.Flags := 0;
  P.Tables := 0;
  P.MappedBytes := 0;
  P.Initialized := False;
  WsmPagingInit := False;

  if Arena = nil then
    Exit;
  if (PtrUInt(Arena) and (WSM_PAGING_PAGE_BYTES - 1)) <> 0 then
    Exit;                            { невирівняний вказівник — відмова }
  if (ArenaPhysical = 0) or
    ((ArenaPhysical and (WSM_PAGING_PAGE_BYTES - 1)) <> 0) then
    Exit;                            { непридатна фізична адреса — відмова }
  if ArenaBytes < WSM_PAGING_MIN_ARENA_BYTES then
    Exit;

  P.Arena := Arena;
  P.ArenaPhysical := ArenaPhysical;
  P.ArenaBytes := ArenaBytes;
  P.Delta := QWord(PtrUInt(Arena)) - ArenaPhysical;
  P.Flags := Flags;
  P.Root := PQWord(Arena);
  ZeroTable(P.Root);
  P.Tables := 1;
  P.NextOffset := WSM_PAGING_PAGE_BYTES;
  P.Initialized := True;
  WsmPagingInit := True;
end;

function WsmPagingMapIdentity2MiB(var P: TWsmPaging; Limit: QWord): Boolean;
var
  Addr, Entry, Link: QWord;
  I4, I3, I2: LongInt;
  Pml4, Pdpt, Pd: PQWord;
  Offset: PtrUInt;
begin
  WsmPagingMapIdentity2MiB := False;
  if not P.Initialized then
    Exit;
  if (Limit = 0) or ((Limit and (WSM_PAGING_LARGE_BYTES - 1)) <> 0) then
    Exit;                            { неповна остання сторінка не відображається }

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
      Link := P.ArenaPhysical + QWord(Offset);
      Entry := Link or P.Flags or WSM_PAGING_PRESENT;
      Pml4[I4] := Entry;
    end;

    Pdpt := PtrAt(P, Entry and WSM_PAGING_ADDRESS_MASK);
    Entry := Pdpt[I3];
    if (Entry and WSM_PAGING_PRESENT) <> 0 then
      if (Entry and WSM_PAGING_LARGE) <> 0 then
      begin
        { Тут уже сторінка 1 GiB: розщепити її цей модуль не вміє, а трактувати
          запис як вказівник на PD означало б писати в чужу пам'ять. }
        P.Initialized := False;
        Exit;
      end;
    if (Entry and WSM_PAGING_PRESENT) = 0 then
    begin
      if not TakeTable(P, Offset) then
      begin
        P.Initialized := False;
        Exit;
      end;
      Link := P.ArenaPhysical + QWord(Offset);
      Entry := Link or P.Flags or WSM_PAGING_PRESENT;
      Pdpt[I3] := Entry;
    end;

    Pd := PtrAt(P, Entry and WSM_PAGING_ADDRESS_MASK);
    if (Pd[I2] and WSM_PAGING_PRESENT) = 0 then
    begin
      Pd[I2] := (Addr and WSM_PAGING_LARGE_MASK) or P.Flags or
        WSM_PAGING_PRESENT or WSM_PAGING_LARGE;
      Inc(P.MappedBytes, WSM_PAGING_LARGE_BYTES);
    end
    else if (Pd[I2] and WSM_PAGING_LARGE_MASK) <> (Addr and WSM_PAGING_LARGE_MASK) then
    begin
      { Той самий 2 MiB-діапазон уже веде на іншу фізичну адресу: мовчки лишити
        старий запис означало б відобразити не те, що просили. }
      P.Initialized := False;
      Exit;
    end;

    Inc(Addr, WSM_PAGING_LARGE_BYTES);
  end;
  WsmPagingMapIdentity2MiB := True;
end;

function WsmPagingMapWindow1GiB(var P: TWsmPaging; VirtBase, PhysBase,
  Limit: QWord): Boolean;
var
  Addr, Entry, Link: QWord;
  I4, I3: LongInt;
  Pml4, Pdpt: PQWord;
  Offset: PtrUInt;
begin
  WsmPagingMapWindow1GiB := False;
  if not P.Initialized then
    Exit;
  if (Limit = 0) or ((Limit and (WSM_PAGING_HUGE_BYTES - 1)) <> 0) then
    Exit;                            { неповний гігабайт не відображається }
  if ((VirtBase and (WSM_PAGING_HUGE_BYTES - 1)) <> 0) or
    ((PhysBase and (WSM_PAGING_HUGE_BYTES - 1)) <> 0) then
    Exit;                            { бази мусять бути кратні гігабайту }
  { Вікно переповнює адресний простір, якщо останній його байт не влізає:
    VirtBase + Limit - 1 > High(QWord). Вікно, що закінчується рівно на вершині
    простору (як образ ядра на 0xffffffff80000000 з 2 GiB), — припустиме. }
  if VirtBase > High(QWord) - (Limit - 1) then
    Exit;
  if PhysBase > High(QWord) - (Limit - 1) then
    Exit;

  Addr := 0;
  while Addr < Limit do
  begin
    I4 := LongInt(((VirtBase + Addr) shr 39) and (WSM_PAGING_ENTRIES - 1));
    I3 := LongInt(((VirtBase + Addr) shr 30) and (WSM_PAGING_ENTRIES - 1));

    Pml4 := P.Root;
    Entry := Pml4[I4];
    if (Entry and WSM_PAGING_PRESENT) = 0 then
    begin
      if not TakeTable(P, Offset) then
      begin
        P.Initialized := False;
        Exit;
      end;
      Link := P.ArenaPhysical + QWord(Offset);
      Entry := Link or P.Flags or WSM_PAGING_PRESENT;
      Pml4[I4] := Entry;
    end;

    Pdpt := PtrAt(P, Entry and WSM_PAGING_ADDRESS_MASK);
    Entry := Pdpt[I3];
    if (Entry and WSM_PAGING_PRESENT) <> 0 then
    begin
      if (Entry and WSM_PAGING_LARGE) = 0 then
      begin
        { Тут уже стоїть PD зі сторінками 2 MiB: перекрити його гігабайтом
          означало б викинути чинне відображення. }
        P.Initialized := False;
        Exit;
      end;
      if (Entry and WSM_PAGING_HUGE_MASK) <>
        ((PhysBase + Addr) and WSM_PAGING_HUGE_MASK) then
      begin
        { Той самий гігабайт уже веде на іншу фізичну адресу — це перекриття, а
          не повторне відображення. }
        P.Initialized := False;
        Exit;
      end;
    end
    else
    begin
      Pdpt[I3] := ((PhysBase + Addr) and WSM_PAGING_HUGE_MASK) or P.Flags or
        WSM_PAGING_PRESENT or WSM_PAGING_LARGE;
      Inc(P.MappedBytes, WSM_PAGING_HUGE_BYTES);
    end;

    Inc(Addr, WSM_PAGING_HUGE_BYTES);
  end;
  WsmPagingMapWindow1GiB := True;
end;

function WsmPagingMapIdentity1GiB(var P: TWsmPaging; Limit: QWord): Boolean;
begin
  WsmPagingMapIdentity1GiB := WsmPagingMapWindow1GiB(P, 0, 0, Limit);
end;

function WsmPagingTranslate(const P: TWsmPaging; Virt: QWord;
  var Phys: QWord; var PageBytes: QWord): Boolean;
var
  Entry: QWord;
  I4, I3, I2, I1: LongInt;
  Pml4, Pdpt, Pd, Pt: PQWord;
begin
  WsmPagingTranslate := False;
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

  Pdpt := PtrAt(P, Entry and WSM_PAGING_ADDRESS_MASK);
  Entry := Pdpt[I3];
  if (Entry and WSM_PAGING_PRESENT) = 0 then
    Exit;
  if (Entry and WSM_PAGING_LARGE) <> 0 then
  begin
    Phys := (Entry and WSM_PAGING_HUGE_MASK) + (Virt and (WSM_PAGING_HUGE_BYTES - 1));
    PageBytes := WSM_PAGING_HUGE_BYTES;
    Exit(True);
  end;

  Pd := PtrAt(P, Entry and WSM_PAGING_ADDRESS_MASK);
  Entry := Pd[I2];
  if (Entry and WSM_PAGING_PRESENT) = 0 then
    Exit;
  if (Entry and WSM_PAGING_LARGE) <> 0 then
  begin
    Phys := (Entry and WSM_PAGING_LARGE_MASK) + (Virt and (WSM_PAGING_LARGE_BYTES - 1));
    PageBytes := WSM_PAGING_LARGE_BYTES;
    Exit(True);
  end;

  Pt := PtrAt(P, Entry and WSM_PAGING_ADDRESS_MASK);
  Entry := Pt[I1];
  if (Entry and WSM_PAGING_PRESENT) = 0 then
    Exit;
  Phys := (Entry and WSM_PAGING_ADDRESS_MASK) + (Virt and (WSM_PAGING_PAGE_BYTES - 1));
  PageBytes := WSM_PAGING_PAGE_BYTES;
  WsmPagingTranslate := True;
end;

function WsmPagingRootPhysical(const P: TWsmPaging): QWord;
begin
  WsmPagingRootPhysical := P.ArenaPhysical;
end;

function WsmPagingStats(const P: TWsmPaging): TWsmPagingStats;
begin
  WsmPagingStats.Root := P.ArenaPhysical;
  WsmPagingStats.Tables := P.Tables;
  WsmPagingStats.MappedBytes := P.MappedBytes;
  WsmPagingStats.ArenaBytes := P.ArenaBytes;
  WsmPagingStats.ArenaUsed := P.NextOffset;
  WsmPagingStats.ArenaPhysical := P.ArenaPhysical;
  WsmPagingStats.Delta := P.Delta;
end;

function WsmPagingArenaFromFrames(var F: TWsmFrames; Count, Delta: QWord;
  var Arena: PByte; var ArenaPhysical: QWord; var ArenaBytes: PtrUInt): Boolean;
var
  Taken: array[0..WSM_PAGING_MAX_ARENA_TABLES - 1] of QWord;
  I: LongInt;
  Physical: QWord;
  Ok: Boolean;
begin
  Arena := nil;
  ArenaPhysical := 0;
  ArenaBytes := 0;
  WsmPagingArenaFromFrames := False;
  if (Count = 0) or (Count > WSM_PAGING_MAX_ARENA_TABLES) then
    Exit;

  I := 0;
  Ok := True;
  while I < LongInt(Count) do
  begin
    Physical := 0;
    if not WsmFramesAlloc(F, Physical) then
    begin
      Ok := False;
      Break;
    end;
    Taken[I] := Physical;
    if I > 0 then
      if Physical <> Taken[0] + QWord(I) * WSM_FRAME_BYTES then
        Ok := False;                 { розрив в арені — зв'язок таблиць зламався б }
    Inc(I);
    if not Ok then
      Break;
  end;

  if not Ok then
  begin
    while I > 0 do
    begin
      Dec(I);
      WsmFramesFree(F, Taken[I]);
    end;
    Exit;
  end;

  ArenaPhysical := Taken[0];
  ArenaBytes := PtrUInt(Count) * WSM_PAGING_PAGE_BYTES;
  Arena := PByte(PtrUInt(ArenaPhysical + Delta));
  WsmPagingArenaFromFrames := True;
end;

end.
