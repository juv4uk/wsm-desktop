{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.frames: розподільник фізичних кадрів на синтетичній карті пам'яті.
  Будує карту в пам'яті, диска й мережі не торкається. Перевіряє межі, дірки в
  карті, вичерпання, подвійне звільнення й те, що бітмап усередині проміжку не
  видається як кадр. }
program wsm_frames_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, wsm.frames, wsm.memmap;

const
  RegionBytes = 24;
  { Синтетична карта лежить високо (4 GiB), щоб статичні дані програми не
    потрапили в проміжок бітмапу випадково. }
  RamBase = QWord($100000000);
  MiB = QWord(1024) * 1024;

var
  Failures: LongInt;
  Map: array[0..RegionBytes * 6 - 1] of Byte;
  Bits: array[0..4095] of Byte;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

procedure PutU32(Buf: PByte; Offset: PtrUInt; V: LongWord);
begin
  Move(V, (Buf + Offset)^, 4);
end;

procedure PutU64(Buf: PByte; Offset: PtrUInt; V: QWord);
begin
  Move(V, (Buf + Offset)^, 8);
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

{ Карта: 1 MiB завантажувача, 3 MiB вільних, 1 MiB невідомих, 4 MiB вільних. }
procedure BuildMap(Buf: PByte);
begin
  SetRegion(Buf, 0, RamBase, RamBase + MiB, 1);
  SetRegion(Buf, 1, RamBase + MiB, RamBase + 4 * MiB, 0);
  SetRegion(Buf, 2, RamBase + 4 * MiB, RamBase + 5 * MiB, 2);
  SetRegion(Buf, 3, RamBase + 5 * MiB, RamBase + 9 * MiB, 0);
end;

const
  MapRegions = 4;
  UsableFrames = 768 + 1024;
  SpanFrames = 2048;

var
  F: TWsmFrames;
  S: TWsmFrameStats;
  R: Boolean;
  Need: PtrUInt;
  I, Count, First, Second, Run, Next: QWord;
  Phys, Virt: QWord;
  InHole: Boolean;
  Freed: Boolean;

begin
  Failures := 0;
  BuildMap(@Map[0]);

  { 1. Нічого не передано або карта неправдоподібна — явна відмова. }
  Check(not WsmFramesInit(F, nil, MapRegions, @Bits[0], SizeOf(Bits),
    RamBase, High(QWord)), 'nil карта -> False');
  Check(not WsmFramesInit(F, @Map[0], MapRegions, nil, SizeOf(Bits),
    RamBase, High(QWord)), 'nil бітмап -> False');
  Check(not WsmFramesInit(F, @Map[0], 0, @Bits[0], SizeOf(Bits),
    RamBase, High(QWord)), 'нуль областей -> False');
  Check(not WsmFramesInit(F, @Map[0], WSM_MEMMAP_MAX_REGIONS + 1, @Bits[0],
    SizeOf(Bits), RamBase, High(QWord)), 'забагато областей -> False');
  Check(not F.Initialized, 'після відмови розподільник недійсний');
  Check(WsmFramesAlloc(F) = 0, 'недійсний розподільник не видає кадр');

  { 2. Бітмап замалий — відмова, а не мовчазне обрізання. }
  Need := WsmFramesBitmapBytes(SpanFrames * WSM_FRAME_BYTES);
  Check(Need = SpanFrames div 8, 'бітмап на 2048 кадрів = 256 байтів');
  Check(not WsmFramesInit(F, @Map[0], MapRegions, @Bits[0], Need - 1,
    RamBase, High(QWord)), 'замалий бітмап -> False');

  { 3. Нормальна карта: проміжок, придатні кадри, лічильники. }
  R := WsmFramesInit(F, @Map[0], MapRegions, @Bits[0], SizeOf(Bits),
    RamBase, High(QWord));
  Check(R, 'карта приймається');
  S := WsmFramesStats(F);
  Check(S.Base = RamBase + MiB, 'база = перший придатний кадр');
  Check(S.Frames = SpanFrames, 'кадрів у проміжку 2048');
  Check(S.UsableFrames = UsableFrames, 'придатних кадрів 1792');
  Check(S.FreeFrames = UsableFrames, 'вільних 1792');
  Check(S.AllocatedFrames = SpanFrames - UsableFrames, 'зайнятих 256 (дірки)');
  Check(S.SpanBytes = SpanFrames * WSM_FRAME_BYTES, 'проміжок 8 MiB');

  { 4. Перший кадр — рівно база, далі по 4096. }
  First := WsmFramesAlloc(F);
  Second := WsmFramesAlloc(F);
  Check(First = RamBase + MiB, 'перший кадр = база');
  Check(Second = First + WSM_FRAME_BYTES, 'другий кадр = база + 4096');
  Check(not WsmFramesIsFree(F, First), 'виданий кадр зайнятий');
  Check(WsmFramesStats(F).FreeFrames = UsableFrames - 2, 'вільних стало на два менше');

  { 5. Звільнення повертає кадр, повторне звільнення не проходить мовчки. }
  Check(WsmFramesRelease(F, First, 1), 'звільнення виданого кадру');
  Check(WsmFramesIsFree(F, First), 'кадр знову вільний');
  Check(WsmFramesStats(F).FreeFrames = UsableFrames - 1, 'лічильник після звільнення');
  Check(not WsmFramesRelease(F, First, 1), 'подвійне звільнення -> False');
  Check(WsmFramesStats(F).FreeFrames = UsableFrames - 1, 'подвійне звільнення не змінює лічильник');

  { 6. Некоректні аргументи звільнення — відмова без змін. }
  Check(not WsmFramesRelease(F, First + 1, 1), 'невирівняна адреса -> False');
  Check(not WsmFramesRelease(F, 0, 1), 'адреса нижче бази -> False');
  Check(not WsmFramesRelease(F, RamBase + 9 * MiB, 1), 'адреса за проміжком -> False');
  Check(not WsmFramesRelease(F, Second, 0), 'нульова кількість -> False');
  Check(not WsmFramesRelease(F, Second, SpanFrames + 1), 'більше за проміжок -> False');
  Check(not WsmFramesIsFree(F, Second + 1), 'IsFree на невирівняній адресі -> False');
  Check(not WsmFramesRelease(F, RamBase + 4 * MiB, 1), 'кадр із дірки не звільняється');
  Check(not WsmFramesIsFree(F, RamBase + 4 * MiB), 'кадр із дірки не вважається вільним');
  Check(not WsmFramesIsFree(F, RamBase), 'кадр завантажувача не вважається вільним');
  Check(not WsmFramesRelease(F, RamBase + 4 * MiB - WSM_FRAME_BYTES, 2),
    'серія, що перетинає дірку, не звільняється');
  Check(not WsmFramesRelease(F, RamBase + MiB, UsableFrames),
    'серія за межу придатного проміжку не звільняється');

  { 7. Серія в одному проміжку. }
  Run := WsmFramesAllocRun(F, 3);
  Check(Run <> 0, 'серія з трьох кадрів виділена');
  Check(WsmFramesIsFree(F, Run) = False, 'перший кадр серії зайнятий');
  Check(WsmFramesIsFree(F, Run + 2 * WSM_FRAME_BYTES) = False, 'третій кадр серії зайнятий');
  Check(WsmFramesIsFree(F, Run + 3 * WSM_FRAME_BYTES), 'четвертий кадр серії вільний');
  Check(WsmFramesRelease(F, Run, 3), 'серія звільняється цілою');
  Check(not WsmFramesRelease(F, Run, 3), 'повторне звільнення серії -> False');

  { 8. Серія більша за вільне — відмова, і нічого не виділено. }
  Count := WsmFramesStats(F).FreeFrames;
  Check(WsmFramesAllocRun(F, Count + 1) = 0, 'серія більша за вільне -> 0');
  Check(WsmFramesStats(F).FreeFrames = Count, 'відмова серії не змінює лічильник');

  { 9. Повне вичерпання: рівно 1792 кадрів, жодного в дірці, далі 0. }
  Count := 0;
  InHole := False;
  while True do
  begin
    Next := WsmFramesAlloc(F);
    if Next = 0 then
      Break;
    Inc(Count);
    if (Next >= RamBase + 4 * MiB) and (Next < RamBase + 5 * MiB) then
      InHole := True;
    if Count > SpanFrames then
      Break;
  end;
  Check(Count = UsableFrames - 1, 'вичерпання дало рівно вільні 1791 кадрів');
  Check(not InHole, 'жоден кадр не видано з дірки в карті');
  Check(WsmFramesStats(F).FreeFrames = 0, 'вільних не лишилось');
  Check(WsmFramesAlloc(F) = 0, 'після вичерпання — явний 0');
  Check(WsmFramesAlloc(F) = 0, 'вичерпання стабільне');
  Check(WsmFramesAllocRun(F, 1) = 0, 'серія з одного кадру теж 0');

  { 10. Повернути все — проміжок знову придатний. }
  I := 0;
  Count := 0;
  while I < SpanFrames do
  begin
    Freed := WsmFramesRelease(F, RamBase + MiB + I * WSM_FRAME_BYTES, 1);
    if Freed then
      Inc(Count);
    Inc(I);
  end;
  Check(Count = UsableFrames, 'звільнено рівно всі придатні 1792 кадри');
  Check(WsmFramesStats(F).FreeFrames = UsableFrames, 'лічильник після повернення');
  Check(WsmFramesIsFree(F, RamBase + 5 * MiB), 'кадр другої області вільний');
  Check(not WsmFramesIsFree(F, RamBase + 4 * MiB), 'дірка лишається зайнятою');

  { 11. Стеля адрес відтинає верхню область. }
  R := WsmFramesInit(F, @Map[0], MapRegions, @Bits[0], SizeOf(Bits),
    RamBase, RamBase + 6 * MiB);
  Check(R, 'карта зі стелею приймається');
  Check(WsmFramesStats(F).UsableFrames = 768 + 256, 'стеля лишила 1024 придатних кадрів');

  { 12. Межа знизу вище за всі придатні області — відмова. }
  Check(not WsmFramesInit(F, @Map[0], MapRegions, @Bits[0], SizeOf(Bits),
    RamBase + 9 * MiB, High(QWord)), 'усе нижче межі -> False');
  Check(WsmFramesAlloc(F) = 0, 'після такої відмови кадрів немає');

  { 13. Неправдоподібна область (кінець перед початком) — відмова. }
  SetRegion(@Map[0], 5, RamBase + 10 * MiB, RamBase + 9 * MiB, 0);
  Check(not WsmFramesInit(F, @Map[0], 6, @Bits[0], SizeOf(Bits),
    RamBase, High(QWord)), 'кінець перед початком -> False');

  { 14. Бітмап усередині проміжку не видається як кадр. }
  { Проміжок накриває статичні дані програми, де лежить сам бітмап. }
  SetRegion(@Map[0], 0, QWord($400000), QWord($1000000), 0);
  R := WsmFramesInit(F, @Map[0], 1, @Bits[0], SizeOf(Bits), 0, High(QWord));
  Check(R, 'карта з бітмапом усередині проміжку приймається');
  S := WsmFramesStats(F);
  Check(S.UsableFrames < S.Frames, 'бітмап забрав кадри з проміжку');
  Count := 0;
  InHole := False;
  while True do
  begin
    Next := WsmFramesAlloc(F);
    if Next = 0 then
      Break;
    Inc(Count);
    if (Next >= (QWord(@Bits[0]) and not QWord(4095))) and
       (Next < QWord(@Bits[0]) + SizeOf(Bits)) then
      InHole := True;
  end;
  Check(Count > 0, 'кадри з проміжку видаються');
  Check(not InHole, 'жоден кадр не перекриває бітмап');
  { Серія, що перетинає кадри бітмапу, не звільняється: межа проходить по бітмапу. }
  Next := (QWord(PtrUInt(@Bits[0])) and not QWord(4095)) - WSM_FRAME_BYTES;
  Check(Next >= S.Base, 'кадр перед бітмапом лежить у проміжку');
  Check(not WsmFramesRelease(F, Next, 2),
    'серія через кадри бітмапу не звільняється');

  { 15. Пара адрес для іншої смуги: фізична, вказівник, стеля нижче 4 GiB. }
  SetRegion(@Map[0], 0, QWord($100000000), QWord($100400000), 0);  { 4 MiB під стелею }
  SetRegion(@Map[0], 1, QWord($100400000), QWord($100800000), 0);  { 4 MiB над стелею }
  R := WsmFramesInit(F, @Map[0], 2, @Bits[0], SizeOf(Bits), 0, High(QWord));
  Check(R, 'карта з низькою й високою пам''яттю приймається');

  Check(WsmFramesAllocSpan(F, 2, QWord($100400000), 0, Phys, Virt),
    'серія під стелею');
  Check(Phys = QWord($100000000), 'серія починається з пам''яті під стелею');
  Check(Virt = Phys, 'тотожне відображення: вказівник = фізична');
  Check(WsmFramesRelease(F, Phys, 2), 'серія звільняється');

  Check(WsmFramesAllocSpan(F, 2, QWord($100400000), QWord($1000000), Phys, Virt),
    'серія зі зсувом прямого відображення');
  Check(Virt = Phys + QWord($1000000), 'вказівник = фізична + зсув');
  Check(WsmFramesRelease(F, Phys, 2), 'серія зі зсувом звільняється');

  Check(not WsmFramesAllocSpan(F, 1, QWord($1000), 0, Phys, Virt),
    'стеля нижче бази -> False');
  Check(Phys = 0, 'після відмови фізична адреса 0');
  Check(Virt = 0, 'після відмови вказівник 0');
  Check(not WsmFramesAllocSpan(F, 1025, QWord($100400000), 0, Phys, Virt),
    'серія більша за те, що є під стелею -> False');
  Check(not WsmFramesAllocSpan(F, 0, 0, 0, Phys, Virt), 'нульова серія -> False');

  { Серія не переходить у сусідню область: її не можна було б звільнити одним
    викликом, тож межа області діє як межа серії. }
  Check(not WsmFramesAllocSpan(F, 1025, 0, 0, Phys, Virt),
    'серія через межу області -> False, хоч адреси й суміжні');
  Check(WsmFramesAllocSpan(F, 1024, 0, 0, Phys, Virt),
    'серія рівно в межах однієї області');
  Check(Phys = QWord($100000000), 'серія починається з першої області');
  Check(WsmFramesRelease(F, Phys, 1024), 'ціла серія звільняється одним викликом');
  Check(WsmFramesAllocSpan(F, 1, QWord($100401000), 0, Phys, Virt),
    'кадр під стелею в другій області видається');
  Check(Phys < QWord($100401000), 'виданий кадр лежить під стелею');
  Check(WsmFramesRelease(F, Phys, 1), 'кадр другої області звільняється');

  if Failures = 0 then
  begin
    WriteLn('WSM-K2 FRAMES SELFTEST PASS');
    Halt(0);
  end;
  WriteLn('WSM-K2 FRAMES SELFTEST FAIL count=', Failures);
  Halt(1);
end.
