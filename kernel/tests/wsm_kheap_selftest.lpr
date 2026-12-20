{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Купа ядра на хост╕: вир╕внювання, ц╕л╕сн╕сть вм╕сту п╕д випадковим навантаженням,
  повторне використання, меж╕ вказ╕вник╕в, вичерпання й повторна ╕н╕ц╕ал╕зац╕я. }
program wsm_kheap_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  wsm.kheap;

var
  Arena: array[0..4 * 1024 * 1024 - 1] of Byte;
  SmallArena: array[0..30] of Byte;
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
  Check(Good, '20000 випадкових крок╕в не псують чужого вм╕сту');
end;

var
  A, B: Pointer;
  N, M: LongInt;
begin
  Random_;

  KHeapInit(@Arena, SizeOf(Arena));
  A := KGetMem(100);
  Check(KMemSize(A) >= 100, 'живий блок ма╓ правильний розм╕р');
  Check(KMemSize(@ForeignByte) = 0, 'чужий вказ╕вник в╕дхилено без читання пам''ят╕');
  Check(KFreeMem(@ForeignByte) = 0, 'чужий вказ╕вник не потрапля╓ у free-list');
  Check(KMemSize(Pointer(1)) = 0, 'малий некоректний вказ╕вник в╕дхилено');
  Check(KFreeMem(Pointer(1)) = 0, 'малий некоректний вказ╕вник не зв╕льня╓ться');
  Check(KMemSize(Pointer(PtrUInt(A) + 1)) = 0, 'невир╕вняний вказ╕вник в╕дхилено');
  Check(KFreeMem(Pointer(PtrUInt(A) + 1)) = 0, 'невир╕вняний вказ╕вник не зв╕льня╓ться');
  Check(KMemSize(Pointer(PtrUInt(A) + 16)) = 0, 'вказ╕вник усередину блока в╕дхилено');
  Check(KFreeMem(Pointer(PtrUInt(A) + 16)) = 0, 'внутр╕шню адресу не зв╕льнено');
  Check(KMemSize(Pointer(PtrUInt(@Arena) + SizeOf(Arena) + 16)) = 0,
    'вказ╕вник за к╕нцем арени в╕дхилено');
  Check(KFreeMem(A) >= 100, 'зв╕льнення поверта╓ розм╕р блока');
  Check(KFreeMem(A) = 0, 'подв╕йне зв╕льнення в╕дхилено');

  { Невдалий KReAllocMem не ма╓ забирати блок у викликувача.
    Доти P := Fresh записував nil нав╕ть коли купа в╕дмовила - ╕
    н╕ даних, н╕ способу зв╕льнити блок не лишалось. }
  B := KGetMem(64);
  Check(B <> nil, 'блок для перев╕рки невдалого realloc отримано');
  if B <> nil then
  begin
    PByte(B)^ := 42;
    A := KReAllocMem(B, SizeOf(Arena) * 2);   { б╕льше за арену - в╕дмова }
    Check(A = B, 'невдалий realloc поверта╓ той самий вказ╕вник');
    Check(B <> nil, 'викликувач не втратив блок п╕сля в╕дмови');
    Check(PByte(B)^ = 42, 'дан╕ блока вц╕л╕ли п╕сля в╕дмови');
    Check(KFreeMem(B) >= 64, 'блок усе ще зв╕льня╓ться');
  end;
  B := KGetMem(100);
  Check(B = A, 'зв╕льнений блок використано знову');
  Check(KGetMem(SizeOf(Arena)) = nil, 'завеликий запит да╓ nil');
  Check(KFreeMem(nil) = 0, 'зв╕льнення nil');

  KHeapInit(nil, SizeOf(Arena));
  Check(KGetMem(1) = nil, 'nil-арена залиша╓ купу неактивною');
  KHeapInit(@Arena, 0);
  Check(KGetMem(1) = nil, 'нульовий розм╕р арени в╕дхилено');
  KHeapInit(@SmallArena, SizeOf(SmallArena));
  Check(KGetMem(1) = nil, 'арена менш як м╕н╕мальний блок в╕дхилена');
  KHeapInit(Pointer(High(PtrUInt) - 7), 64);
  Check(KGetMem(1) = nil, 'переповнення адреси арени в╕дхилено');

  KHeapInit(@Arena, SizeOf(Arena));
  A := KGetMem(100);
  KHeapInit(@Arena, SizeOf(Arena));
  Check(KMemSize(A) = 0, 'повторна ╕н╕ц╕ал╕зац╕я анулю╓ стар╕ адреси');

  KHeapInit(@Arena, SizeOf(Arena));
  N := 0;
  while KGetMem(1000) <> nil do
    Inc(N);
  Check(N > 3000, 'арена вичерпу╓ться без виходу за межу');
  KHeapInit(@Arena, SizeOf(Arena));
  M := 0;
  while KGetMem(1000) <> nil do
    Inc(M);
  Check(M = N, 'повторна ╕н╕ц╕ал╕зац╕я да╓ чисту купу');

  if Failed = 0 then
    WriteLn('wsm_kheap: ус╕ ', Checks, ' перев╕рок пройшли')
  else
    WriteLn('wsm_kheap: провал╕в ', Failed);
  Halt(Ord(Failed <> 0));
end.
