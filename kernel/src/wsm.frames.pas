{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K2 (ADR 0032): розподільник фізичних кадрів 4 KiB за картою пам'яті UEFI.

  Чисте обчислення над байтами карти (формат wsm.memmap) і бітмапом, який дає
  викликач: без RTL, без звернень до пристроїв і прошивки, без власних виділень.
  Вичерпання, замалий бітмап, неправдоподібна карта й вихід за межі завжди дають
  явну відмову (0 або False) — жодного мовчазного nil.

  Бітмап лінійний над проміжком [Base, Base + FrameCount * 4096). Кадри, що
  лежать поза придатною областю (дірка в карті, зайняте завантажувачем, невідоме
  UEFI), позначені зайнятими під час ініціалізації, тож розподільник ніколи не
  видає адресу поза придатною пам'яттю.

  Купу (wsm.heap, wsm.kheap) цей модуль не замінює: він дає їй фізичні кадри.
}
unit wsm.frames;

{$mode objfpc}{$H+}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm.memmap;

const
  WSM_FRAME_BYTES = 4096;
  { 1 MiB бітмапу покриває 8 Mi кадрів, тобто 32 GiB адресного проміжку.
    Більший проміжок відхиляємо явно, а не мовчки обрізаємо. }
  WSM_FRAMES_MAX_BITMAP_BYTES = 1024 * 1024;

type
  TWsmFrameStats = record
    Base: QWord;
    SpanBytes: QWord;
    Frames: QWord;
    UsableFrames: QWord;
    FreeFrames: QWord;
    AllocatedFrames: QWord;
  end;

  TWsmFrames = record
    Regions: PByte;
    RegionCount: QWord;
    Bitmap: PByte;
    BitmapBytes: PtrUInt;
    ReservedBelow: QWord;
    MaxAddress: QWord;
    Base: QWord;
    FrameCount: QWord;
    UsableFrames: QWord;
    FreeFrames: QWord;
    Hint: QWord;
    Initialized: Boolean;
  end;

{ Скільки байтів бітмапу треба на проміжок SpanBytes (кратний 4096). }
function WsmFramesBitmapBytes(SpanBytes: QWord): PtrUInt;

{ Ініціалізація за картою пам'яті в форматі wsm.memmap (24 байти на область).
  ReservedBelow відтинає низьку пам'ять (ядро, BootInfo, реальний режим),
  MaxAddress — стелю адресного простору. False, якщо карта неправдоподібна,
  придатних кадрів немає, бітмап замалий або проміжок більший за
  WSM_FRAMES_MAX_BITMAP_BYTES. Після False розподільник недійсний: Alloc дає 0. }
function WsmFramesInit(var F: TWsmFrames; Regions: PByte; RegionCount: QWord;
  Bitmap: PByte; BitmapBytes: PtrUInt; ReservedBelow, MaxAddress: QWord): Boolean;

{ Один кадр, вирівняний на 4096. 0 — явна відмова (вичерпання, неініціалізований). }
function WsmFramesAlloc(var F: TWsmFrames): QWord;

{ Frames послідовних кадрів в одному придатному проміжку. 0 — відмова;
  тоді не виділено нічого (часткового виділення немає). }
function WsmFramesAllocRun(var F: TWsmFrames; Frames: QWord): QWord;

{ Серія кадрів разом із парою адрес для іншої смуги (DMA, черги й кільця
  контролера): фізична адреса, яку бачить пристрій, і вказівник, яким пише ядро.
  VirtualDelta — зсув лінійного відображення: 0 для тотожного, база прямого
  відображення інакше. MaxPhysical обмежує стелю фізичної адреси (0 — без межі),
  тож контролер без AC64 дістає кадр нижче 4 GiB. False — відмова, і тоді не
  виділено нічого. Чи VirtualDelta справді відображає цю пам'ять, перевіряє
  викликач: модуль не припускає ні тотожного відображення, ні ввімкненого paging. }
function WsmFramesAllocSpan(var F: TWsmFrames; Frames, MaxPhysical,
  VirtualDelta: QWord; out Physical, VirtualAddress: QWord): Boolean;

{ Повернення кадрів у розподільник. False і жодних змін, якщо адреса не
  вирівняна, лежить поза проміжком, кількість нульова, кадр не входить у придатну
  область (дірка в карті, пам'ять завантажувача, кадр бітмапу) або кадр уже
  вільний (подвійне звільнення не проходить мовчки). }
function WsmFramesRelease(var F: TWsmFrames; Address, Frames: QWord): Boolean;

{ Чи можна цей кадр видати: придатний і вільний. Непридатний кадр ніколи не
  «вільний», навіть якщо його біт колись скинули помилкою. }
function WsmFramesIsFree(const F: TWsmFrames; Address: QWord): Boolean;

function WsmFramesStats(const F: TWsmFrames): TWsmFrameStats;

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

function AlignUp(V, A: QWord): QWord;
begin
  Result := (V + (A - 1)) and not (A - 1);
end;

function AlignDown(V, A: QWord): QWord;
begin
  Result := V and not (A - 1);
end;

function BitIsFree(const F: TWsmFrames; Index: QWord): Boolean;
var
  B: Byte;
begin
  B := F.Bitmap[Index shr 3];
  Result := (B and (Byte(1) shl (Index and 7))) = 0;
end;

procedure SetBit(const F: TWsmFrames; Index: QWord; Used: Boolean);
var
  P: PByte;
  Mask: Byte;
begin
  P := F.Bitmap + (Index shr 3);
  Mask := Byte(1) shl (Index and 7);
  if Used then
    P^ := P^ or Mask
  else
    P^ := P^ and not Mask;
end;

{ Позначити кадр зайнятим, зменшивши лічильник лише якщо він справді був вільний. }
function TakeBit(var F: TWsmFrames; Index: QWord): Boolean;
begin
  Result := BitIsFree(F, Index);
  if Result then
  begin
    SetBit(F, Index, True);
    Dec(F.FreeFrames);
  end;
end;

{ Перший вільний кадр, починаючи з Start. FrameCount — не знайдено. }
function FindFree(const F: TWsmFrames; Start: QWord): QWord;
var
  Index: QWord;
begin
  Index := Start;
  while Index < F.FrameCount do
  begin
    if BitIsFree(F, Index) then
      Exit(Index);
    Inc(Index);
  end;
  Result := F.FrameCount;
end;

{ Кінець придатного проміжку (не включно, як індекс кадру), у якому лежить
  кадр Index: межа області карти. FrameCount — кадр поза придатною областю. }
function RegionEndFor(const F: TWsmFrames; Index: QWord): QWord;
var
  I: QWord;
  R: PByte;
  A, B, Addr: QWord;
begin
  Result := F.FrameCount;
  if Index >= F.FrameCount then
    Exit;
  Addr := F.Base + Index * WSM_FRAME_BYTES;
  I := 0;
  while I < F.RegionCount do
  begin
    R := F.Regions + PtrUInt(I) * WSM_MEMMAP_REGION_BYTES;
    if ReadU32(R + 16) = 0 then
    begin
      A := ReadU64(R);
      if A < F.ReservedBelow then
        A := F.ReservedBelow;
      B := ReadU64(R + 8);
      if B > F.MaxAddress then
        B := F.MaxAddress;
      A := AlignUp(A, WSM_FRAME_BYTES);
      B := AlignDown(B, WSM_FRAME_BYTES);
      if (B > A) and (Addr >= A) and (Addr < B) then
        Exit((B - F.Base) div WSM_FRAME_BYTES);
    end;
    Inc(I);
  end;
end;

{ Початок серії з Frames вільних кадрів підряд у межах [Start, Limit) і в межах
  однієї придатної області карти: серія не переходить у сусідню область, бо тоді
  її не можна було б звільнити одним викликом. High(QWord) — не знайдено. }
function FindRun(const F: TWsmFrames; Start, Frames, Limit: QWord): QWord;
var
  Index, Run, RunEnd: QWord;
begin
  Result := High(QWord);
  if Limit > F.FrameCount then
    Limit := F.FrameCount;
  Index := Start;
  while Index < Limit do
  begin
    if not BitIsFree(F, Index) then
    begin
      Inc(Index);
      Continue;
    end;
    RunEnd := RegionEndFor(F, Index);
    if RunEnd > Limit then
      RunEnd := Limit;
    Run := 0;
    while Index < RunEnd do
    begin
      if BitIsFree(F, Index) then
      begin
        Inc(Run);
        if Run = Frames then
          Exit(Index + 1 - Frames);
      end
      else
        Run := 0;
      Inc(Index);
    end;
  end;
end;

{ Межі придатного проміжку навколо кадру Index: [First, Last). Якщо кадр не
  придатний, First = Last = Index. Проміжок обрізається діркою в карті, межами
  ReservedBelow і MaxAddress та кадрами бітмапу, тож кадр посеред серії не може
  виявитися поза придатною пам'яттю. }
procedure UsableRun(const F: TWsmFrames; Index: QWord;
  out First, Last: QWord);
var
  I: QWord;
  R: PByte;
  A, B, Addr, BitmapStart, BitmapEnd, BitFirst, BitLast: QWord;
  Found: Boolean;
begin
  First := Index;
  Last := Index;
  if Index >= F.FrameCount then
    Exit;
  Addr := F.Base + Index * WSM_FRAME_BYTES;

  Found := False;
  A := 0;
  B := 0;
  I := 0;
  while I < F.RegionCount do
  begin
    R := F.Regions + PtrUInt(I) * WSM_MEMMAP_REGION_BYTES;
    if ReadU32(R + 16) = 0 then
    begin
      A := ReadU64(R);
      if A < F.ReservedBelow then
        A := F.ReservedBelow;
      B := ReadU64(R + 8);
      if B > F.MaxAddress then
        B := F.MaxAddress;
      A := AlignUp(A, WSM_FRAME_BYTES);
      B := AlignDown(B, WSM_FRAME_BYTES);
      if (B > A) and (Addr >= A) and (Addr < B) then
      begin
        Found := True;
        Break;
      end;
    end;
    Inc(I);
  end;
  if not Found then
    Exit;                            { дірка, пам'ять завантажувача, чужа область }

  First := (A - F.Base) div WSM_FRAME_BYTES;
  Last := (B - F.Base) div WSM_FRAME_BYTES;

  { Бітмап усередині проміжку ділить придатну пам'ять на дві частини. }
  BitmapStart := AlignDown(QWord(PtrUInt(F.Bitmap)), WSM_FRAME_BYTES);
  BitmapEnd := AlignUp(QWord(PtrUInt(F.Bitmap)) + QWord(F.BitmapBytes),
    WSM_FRAME_BYTES);
  if (BitmapEnd > F.Base) and (BitmapStart < F.Base + F.FrameCount * WSM_FRAME_BYTES) then
  begin
    BitFirst := (BitmapStart - F.Base) div WSM_FRAME_BYTES;
    BitLast := (BitmapEnd - F.Base) div WSM_FRAME_BYTES;
    if (BitLast > First) and (BitFirst < Last) then
    begin
      if Index < BitFirst then
        Last := BitFirst
      else if Index >= BitLast then
        First := BitLast
      else
      begin
        First := Index;              { сам кадр під бітмапом }
        Last := Index;
      end;
    end;
  end;
end;

function FrameUsable(const F: TWsmFrames; Index: QWord): Boolean;
var
  First, Last: QWord;
begin
  UsableRun(F, Index, First, Last);
  Result := Last > Index;
end;

function WsmFramesBitmapBytes(SpanBytes: QWord): PtrUInt;
var
  Frames: QWord;
begin
  Frames := SpanBytes div WSM_FRAME_BYTES;
  Result := PtrUInt((Frames + 7) div 8);
end;

function WsmFramesInit(var F: TWsmFrames; Regions: PByte; RegionCount: QWord;
  Bitmap: PByte; BitmapBytes: PtrUInt; ReservedBelow, MaxAddress: QWord): Boolean;
var
  I: QWord;
  R: PByte;
  First, Last, Low, High, A, B, Span, Index, FirstFrame, LastFrame: QWord;
  Have, BitmapInside: Boolean;
  Need: PtrUInt;
begin
  F.Regions := nil;
  F.RegionCount := 0;
  F.Bitmap := nil;
  F.BitmapBytes := 0;
  F.ReservedBelow := 0;
  F.MaxAddress := 0;
  F.Base := 0;
  F.FrameCount := 0;
  F.UsableFrames := 0;
  F.FreeFrames := 0;
  F.Hint := 0;
  F.Initialized := False;
  Result := False;

  if (Regions = nil) or (Bitmap = nil) then
    Exit;
  if (RegionCount = 0) or (RegionCount > WSM_MEMMAP_MAX_REGIONS) then
    Exit;

  { 1. Проміжок бітмапу: від найнижчого до найвищого придатного кадру. }
  Low := 0;
  High := 0;
  Have := False;
  I := 0;
  while I < RegionCount do
  begin
    R := Regions + PtrUInt(I) * WSM_MEMMAP_REGION_BYTES;
    First := ReadU64(R);
    Last := ReadU64(R + 8);          { не включно }
    if Last < First then
      Exit;                          { карта неправдоподібна — відмова }
    if (ReadU32(R + 16) = 0) and (Last > First) then
    begin
      A := First;
      if A < ReservedBelow then
        A := ReservedBelow;
      B := Last;
      if B > MaxAddress then
        B := MaxAddress;
      if B > A then
      begin
        A := AlignUp(A, WSM_FRAME_BYTES);
        B := AlignDown(B, WSM_FRAME_BYTES);
        if B > A then
        begin
          if (not Have) or (A < Low) then
            Low := A;
          if (not Have) or (B > High) then
            High := B;
          Have := True;
        end;
      end;
    end;
    Inc(I);
  end;
  if not Have then
    Exit;

  Span := High - Low;
  if Span < WSM_FRAME_BYTES then
    Exit;
  Need := WsmFramesBitmapBytes(Span);
  if Need = 0 then
    Exit;
  if Need > WSM_FRAMES_MAX_BITMAP_BYTES then
    Exit;                            { проміжок більший за 32 GiB — явна відмова }
  if PtrUInt(BitmapBytes) < Need then
    Exit;                            { бітмап замалий — явна відмова }

  { 2. Усе зайняте, далі звільняємо саме придатні кадри. }
  I := 0;
  while I < Need do
  begin
    Bitmap[I] := $FF;
    Inc(I);
  end;

  F.Regions := Regions;
  F.RegionCount := RegionCount;
  F.Bitmap := Bitmap;
  F.BitmapBytes := BitmapBytes;
  F.ReservedBelow := ReservedBelow;
  F.MaxAddress := MaxAddress;
  F.Base := Low;
  F.FrameCount := Span div WSM_FRAME_BYTES;
  F.UsableFrames := 0;
  F.FreeFrames := 0;
  F.Hint := 0;

  I := 0;
  while I < RegionCount do
  begin
    R := Regions + PtrUInt(I) * WSM_MEMMAP_REGION_BYTES;
    First := ReadU64(R);
    Last := ReadU64(R + 8);
    if (ReadU32(R + 16) = 0) and (Last > First) then
    begin
      A := First;
      if A < ReservedBelow then
        A := ReservedBelow;
      B := Last;
      if B > MaxAddress then
        B := MaxAddress;
      if B > A then
      begin
        A := AlignUp(A, WSM_FRAME_BYTES);
        B := AlignDown(B, WSM_FRAME_BYTES);
        if (B > A) and (A >= Low) and (B <= High) then
        begin
          FirstFrame := (A - Low) div WSM_FRAME_BYTES;
          LastFrame := (B - Low) div WSM_FRAME_BYTES;   { не включно }
          Index := FirstFrame;
          while Index < LastFrame do
          begin
            SetBit(F, Index, False);
            Inc(F.UsableFrames);
            Inc(F.FreeFrames);
            Inc(Index);
          end;
        end;
      end;
    end;
    Inc(I);
  end;

  { 3. Бітмап усередині проміжку — його кадри не можна віддавати.
    (На хості бітмап лежить у купі програми, тож це нічого не змінює; у ядрі
    він може стояти в придатній пам'яті, і тоді його треба зарезервувати.) }
  BitmapInside := (QWord(Bitmap) >= Low) and (QWord(Bitmap) < High);
  if BitmapInside then
  begin
    A := AlignDown(QWord(Bitmap), WSM_FRAME_BYTES);
    B := AlignUp(QWord(Bitmap) + QWord(BitmapBytes), WSM_FRAME_BYTES);
    if A < Low then
      A := Low;
    if B > High then
      B := High;
    if B > A then
    begin
      FirstFrame := (A - Low) div WSM_FRAME_BYTES;
      LastFrame := (B - Low) div WSM_FRAME_BYTES;
      Index := FirstFrame;
      while (Index < LastFrame) and (Index < F.FrameCount) do
      begin
        if TakeBit(F, Index) then
          Dec(F.UsableFrames);       { бітмап забирає кадр з придатних }
        Inc(Index);
      end;
    end;
  end;

  if F.FreeFrames = 0 then
  begin
    F.Initialized := False;
    Exit;
  end;
  F.Initialized := True;
  Result := True;
end;

function WsmFramesAlloc(var F: TWsmFrames): QWord;
var
  Index: QWord;
begin
  Result := 0;
  if (not F.Initialized) or (F.FreeFrames = 0) then
    Exit;
  { Спершу від підказки, потім від початку: кадри, звільнені нижче за підказку,
    теж мусять бути видані, інакше лічильник обіцяє більше, ніж видається. }
  Index := FindFree(F, F.Hint);
  if Index >= F.FrameCount then
    Index := FindFree(F, 0);
  if Index >= F.FrameCount then
  begin
    F.Hint := F.FrameCount;
    Exit;                            { розбіжність лічильника — явна відмова }
  end;
  SetBit(F, Index, True);
  Dec(F.FreeFrames);
  F.Hint := Index + 1;
  Result := F.Base + Index * WSM_FRAME_BYTES;
end;

function WsmFramesAllocRun(var F: TWsmFrames; Frames: QWord): QWord;
var
  Index, Start: QWord;
begin
  Result := 0;
  if (not F.Initialized) or (Frames = 0) or (Frames > F.FreeFrames) then
    Exit;
  Start := FindRun(F, F.Hint, Frames, F.FrameCount);
  if Start = High(QWord) then
    Start := FindRun(F, 0, Frames, F.FrameCount);
  if Start = High(QWord) then
    Exit;                            { серії немає — явна відмова, нічого не виділено }
  Index := Start;
  while Index < Start + Frames do
  begin
    SetBit(F, Index, True);
    Inc(Index);
  end;
  Dec(F.FreeFrames, Frames);
  F.Hint := Start + Frames;
  Result := F.Base + Start * WSM_FRAME_BYTES;
end;

function WsmFramesAllocSpan(var F: TWsmFrames; Frames, MaxPhysical,
  VirtualDelta: QWord; out Physical, VirtualAddress: QWord): Boolean;
var
  Index, Limit: QWord;
begin
  Physical := 0;
  VirtualAddress := 0;
  Result := False;
  if (not F.Initialized) or (Frames = 0) or (Frames > F.FreeFrames) then
    Exit;
  Limit := F.FrameCount;
  if MaxPhysical <> 0 then
  begin
    if MaxPhysical <= F.Base then
      Exit;                          { стеля нижча за перший придатний кадр }
    Index := (MaxPhysical - F.Base) div WSM_FRAME_BYTES;
    if Index < Limit then
      Limit := Index;
  end;
  if Limit < Frames then
    Exit;                            { під стелею не вміщається навіть серія }

  Index := FindRun(F, F.Hint, Frames, Limit);
  if Index = High(QWord) then
    Index := FindRun(F, 0, Frames, Limit);
  if Index = High(QWord) then
    Exit;

  Limit := Index;
  while Limit < Index + Frames do
  begin
    SetBit(F, Limit, True);
    Inc(Limit);
  end;
  Dec(F.FreeFrames, Frames);
  F.Hint := Index + Frames;
  Physical := F.Base + Index * WSM_FRAME_BYTES;
  VirtualAddress := Physical + VirtualDelta;
  Result := True;
end;

function WsmFramesRelease(var F: TWsmFrames; Address, Frames: QWord): Boolean;
var
  Index, Offset, Last, RunFirst, RunLast: QWord;
  Busy: Boolean;
begin
  Result := False;
  if (not F.Initialized) or (Frames = 0) then
    Exit;
  if (Address and (WSM_FRAME_BYTES - 1)) <> 0 then
    Exit;
  if Address < F.Base then
    Exit;
  Offset := Address - F.Base;
  Index := Offset div WSM_FRAME_BYTES;
  if Index >= F.FrameCount then
    Exit;
  if Frames > F.FrameCount - Index then
    Exit;
  UsableRun(F, Index, RunFirst, RunLast);
  if RunLast <= Index then
    Exit;                            { дірка, бітмап або чужа пам'ять — відмова }
  if Index + Frames > RunLast then
    Exit;                            { серія перетнула б межу придатного проміжку }

  { Спершу перевірка, потім зміна: часткового звільнення немає. }
  Last := Index + Frames;
  Offset := Index;
  while Offset < Last do
  begin
    if BitIsFree(F, Offset) then
      Exit;                          { кадр уже вільний — подвійне звільнення }
    Inc(Offset);
  end;
  Offset := Index;
  while Offset < Last do
  begin
    SetBit(F, Offset, False);
    Inc(F.FreeFrames);
    Inc(Offset);
  end;
  if Index < F.Hint then
    F.Hint := Index;
  Result := True;
end;

function WsmFramesIsFree(const F: TWsmFrames; Address: QWord): Boolean;
var
  Index: QWord;
begin
  Result := False;
  if (not F.Initialized) or ((Address and (WSM_FRAME_BYTES - 1)) <> 0) then
    Exit;
  if Address < F.Base then
    Exit;
  Index := (Address - F.Base) div WSM_FRAME_BYTES;
  if Index >= F.FrameCount then
    Exit;
  if not FrameUsable(F, Index) then
    Exit;                            { не придатний кадр ніколи не «вільний» }
  Result := BitIsFree(F, Index);
end;

function WsmFramesStats(const F: TWsmFrames): TWsmFrameStats;
begin
  Result.Base := F.Base;
  Result.SpanBytes := F.FrameCount * WSM_FRAME_BYTES;
  Result.Frames := F.FrameCount;
  Result.UsableFrames := F.UsableFrames;
  Result.FreeFrames := F.FreeFrames;
  Result.AllocatedFrames := F.FrameCount - F.FreeFrames;
end;

end.
