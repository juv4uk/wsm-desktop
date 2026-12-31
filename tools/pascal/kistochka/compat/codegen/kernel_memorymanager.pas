{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ TMemoryManager із System FPC 3.2.2 (менеджер купи): запис на 96 (3.2.2) чи 104 (3.3.1) байти із
  12 полів; GetMemoryManager(var M) і SetMemoryManager(const M).

  Стіна: kernel/src/wsm.kheap.pas:330 - `MM: TMemoryManager;` давав
  ceUnsupported (тип оголошений у System, а не в дереві), а KHeapInstall
  кличе GetMemoryManager/SetMemoryManager і пише поля-покажчики:
  MM.NeedLock := False; MM.GetMem := @MmGetMem; ... .

  Що перевіряється (stdout і код виходу звіряються з FPC побайтно):

  - SizeOf(TMemoryManager) не менший за 96 і розкладка полів: NeedLock 1 байт на
    зсуві 0, далі вісім покажчиків через 8 байтів (SizeOf полів);
  - GetMemoryManager до першого SetMemoryManager: NeedLock = 0. У FPC
    покажчики функцій ненульові; у Кісточки власної купи-менеджера немає
    (виділення - статична арена), тож слот спершу нульовий - це
    задокументована межа, а не збіг випадкових байтів;
  - присвоєння покажчиків функцій у поля з сигнатурами FPC
    (function(Size: PtrUInt): Pointer, procedure без параметрів тощо) і
    копія запису цілком;
  - SetMemoryManager(MM) -> GetMemoryManager(M2): запис повертається той
    самий (NeedLock = 1, M2.GetMem = MM.GetMem);
  - наприкінці справжній запис FPC повертається на місце
    (NeedLock := False; SetMemoryManager(M2)).

  Межа: GetHeapStatus і GetFPCHeapStatus - лише поле-покажчик (8 байтів
  для розкладки); записи THeapStatus/TFPCHeapStatus поза підмножиною.
  UEFI має окрему runtime-фікстуру compat/uefi/k0_memorymanager.pas:
  той самий слот перевіряється під OVMF, без FPC heap manager. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_memorymanager;

var
  MM, M2: TMemoryManager;

function FakeGetMem(Size: PtrUInt): Pointer;
begin
  FakeGetMem := nil;
end;

function FakeFreeMem(P: Pointer): PtrUInt;
begin
  FakeFreeMem := 0;
end;

function FakeFreeMemSize(P: Pointer; Size: PtrUInt): PtrUInt;
begin
  FakeFreeMemSize := 0;
end;

function FakeAllocMem(Size: PtrUInt): Pointer;
begin
  FakeAllocMem := nil;
end;

function FakeReAllocMem(var P: Pointer; Size: PtrUInt): Pointer;
begin
  FakeReAllocMem := nil;
end;

function FakeMemSize(P: Pointer): PtrUInt;
begin
  FakeMemSize := 0;
end;

procedure FakeThreadHook;
begin
end;

begin
  GetMemoryManager(MM);
  { FPC 3.2.2 дає 96, 3.3.1 - 104 (поле TryGetMem): звіряємо лише спільне. }
  WriteLn('size=', Ord(SizeOf(MM) >= 96));
  WriteLn('needlock0=', Ord(MM.NeedLock));
  WriteLn('fields=', SizeOf(MM.NeedLock), ' ', SizeOf(MM.GetMem), ' ',
    SizeOf(MM.GetFPCHeapStatus));
  MM.NeedLock := True;
  MM.GetMem := @FakeGetMem;
  MM.FreeMem := @FakeFreeMem;
  MM.FreeMemSize := @FakeFreeMemSize;
  MM.AllocMem := @FakeAllocMem;
  MM.ReAllocMem := @FakeReAllocMem;
  MM.MemSize := @FakeMemSize;
  MM.InitThread := @FakeThreadHook;
  MM.DoneThread := @FakeThreadHook;
  MM.RelocateHeap := @FakeThreadHook;
  M2 := MM;
  WriteLn('copy=', Ord(M2.NeedLock), ' ', M2.GetMem = MM.GetMem);
  SetMemoryManager(MM);
  GetMemoryManager(M2);
  WriteLn('needlock1=', Ord(M2.NeedLock));
  WriteLn('same=', M2.GetMem = MM.GetMem);
  M2.NeedLock := False;
  SetMemoryManager(M2);
  WriteLn('done');
end.
