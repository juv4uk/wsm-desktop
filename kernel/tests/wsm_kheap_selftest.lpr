{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Купа ядра на хості: вирівнювання, цілісність вмісту під випадковим навантаженням,
  повторне використання, межі вказівників, вичерпання й повторна ініціалізація. }
program wsm_kheap_selftest;

{$mode objfpc}{$H+}

uses
  wsm.kheap;

var
  Arena: array[0..4 * 1024 * 1024 - 1] of Byte;
  SmallArena: array[0..30] of Byte;
  ReallocArena: array[0..255] of Byte;
  ForeignByte: Byte;
  Checks, Failed: LongInt;

procedure Check(Ok: Boolean; const What: string);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Failed);
    WriteLn('ПРОВАЛ: ', What);
  end;
end;

function Intact(P: PByte; Size: PtrUInt; Tag: Byte): Boolean;
var
  I: PtrUInt;
begin
  Result := True;
  for I := 1 to Size do
    if P[I - 1] <> Tag then
      Exit(False);
end;

procedure Random_;
const
  Slots = 200;
var
  P: array[0..Slots - 1] of Pointer;
  Size: array[0..Slots - 1] of PtrUInt;
  Step, I: LongInt;
  NewSize: PtrUInt;
  Good: Boolean;
begin
  KHeapInit(@Arena, SizeOf(Arena));
  RandSeed := 1;
  for I := 0 to Slots - 1 do
  begin
    P[I] := nil;
    Size[I] := 0;
  end;
  Good := True;
  for Step := 1 to 20000 do
  begin
    I := Random(Slots);
    if P[I] <> nil then
      Good := Good and Intact(P[I], Size[I], Byte(I));
    NewSize := Random(600);
    case Random(3) of
      0: begin
           KFreeMem(P[I]);
           P[I] := KGetMem(NewSize);
         end;
      1: begin
           KFreeMem(P[I]);
           P[I] := nil;
           NewSize := 0;
         end;
    else
      begin
        KReAllocMem(P[I], NewSize);
        if (P[I] <> nil) and (Size[I] > 0) then
          if Size[I] < NewSize then
            Good := Good and Intact(P[I], Size[I], Byte(I))
          else
            Good := Good and Intact(P[I], NewSize, Byte(I));
      end;
    end;
    Size[I] := NewSize;
    if P[I] <> nil then
    begin
      Good := Good and ((PtrUInt(P[I]) and 15) = 0) and (KMemSize(P[I]) >= NewSize);
      FillChar(P[I]^, NewSize, Byte(I));
    end;
  end;
  Check(Good, '20000 випадкових кроків не псують чужого вмісту');
end;

{ Невдале збільшення не має втрачати старий живий блок. }
procedure TestFailedRealloc;
var
  P, Original, Returned: Pointer;
begin
  KHeapInit(@ReallocArena, SizeOf(ReallocArena));
  P := KGetMem(100);
  Check(P <> nil, 'realloc: початковий блок виділено');
  if P = nil then
    Exit;

  PByte(P)^ := $A5;
  Original := P;
  Returned := KReAllocMem(P, 200);

  Check(Returned = Original, 'realloc: при відмові повертається старий вказівник');
  Check(P = Original, 'realloc: змінна викликувача лишається незмінною');
  Check(KMemSize(P) >= 100, 'realloc: старий блок лишається живим');
  Check(PByte(P)^ = $A5, 'realloc: дані старого блока збережено');
  Check(KFreeMem(P) >= 100, 'realloc: старий блок можна звільнити');
end;

var
  A, B: Pointer;
  N, M: LongInt;
begin
  Random_;
  TestFailedRealloc;

  KHeapInit(@Arena, SizeOf(Arena));
  A := KGetMem(100);
  Check(KMemSize(A) >= 100, 'живий блок має правильний розмір');
  Check(KMemSize(@ForeignByte) = 0, 'чужий вказівник відхилено без читання пам’яті');
  Check(KFreeMem(@ForeignByte) = 0, 'чужий вказівник не потрапляє у free-list');
  Check(KMemSize(Pointer(1)) = 0, 'малий некоректний вказівник відхилено');
  Check(KFreeMem(Pointer(1)) = 0, 'малий некоректний вказівник не звільняється');
  Check(KMemSize(Pointer(PtrUInt(A) + 1)) = 0, 'невирівняний вказівник відхилено');
  Check(KFreeMem(Pointer(PtrUInt(A) + 1)) = 0, 'невирівняний вказівник не звільняється');
  Check(KMemSize(Pointer(PtrUInt(A) + 16)) = 0, 'вказівник усередину блока відхилено');
  Check(KFreeMem(Pointer(PtrUInt(A) + 16)) = 0, 'внутрішню адресу не звільнено');
  Check(KMemSize(Pointer(PtrUInt(@Arena) + SizeOf(Arena) + 16)) = 0,
    'вказівник за кінцем арени відхилено');
  Check(KFreeMem(A) >= 100, 'звільнення повертає розмір блока');
  Check(KFreeMem(A) = 0, 'подвійне звільнення відхилено');
  B := KGetMem(100);
  Check(B = A, 'звільнений блок використано знову');
  Check(KGetMem(SizeOf(Arena)) = nil, 'завеликий запит дає nil');
  Check(KFreeMem(nil) = 0, 'звільнення nil');

  KHeapInit(nil, SizeOf(Arena));
  Check(KGetMem(1) = nil, 'nil-арена залишає купу неактивною');
  KHeapInit(@Arena, 0);
  Check(KGetMem(1) = nil, 'нульовий розмір арени відхилено');
  KHeapInit(@SmallArena, SizeOf(SmallArena));
  Check(KGetMem(1) = nil, 'арена менш як мінімальний блок відхилена');
  KHeapInit(Pointer(High(PtrUInt) - 7), 64);
  Check(KGetMem(1) = nil, 'переповнення адреси арени відхилено');

  KHeapInit(@Arena, SizeOf(Arena));
  A := KGetMem(100);
  KHeapInit(@Arena, SizeOf(Arena));
  Check(KMemSize(A) = 0, 'повторна ініціалізація анулює старі адреси');

  KHeapInit(@Arena, SizeOf(Arena));
  N := 0;
  while KGetMem(1000) <> nil do
    Inc(N);
  Check(N > 3000, 'арена вичерпується без виходу за межу');
  KHeapInit(@Arena, SizeOf(Arena));
  M := 0;
  while KGetMem(1000) <> nil do
    Inc(M);
  Check(M = N, 'повторна ініціалізація дає чисту купу');

  if Failed = 0 then
    WriteLn('wsm_kheap: усі ', Checks, ' перевірок пройшли')
  else
    WriteLn('wsm_kheap: провалів ', Failed);
  Halt(Ord(Failed <> 0));
end.
