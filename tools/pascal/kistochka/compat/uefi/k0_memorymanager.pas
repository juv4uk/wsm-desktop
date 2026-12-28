{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  UEFI acceptance for Kistochka's TMemoryManager global slot.
  Run under OVMF: GetMemoryManager reads the zeroed slot, SetMemoryManager
  writes all 104 bytes, and a second GetMemoryManager must read the same
  NeedLock flag and GetMem pointer back. The slot is stack-backed through r15.
}
{$mode fpc}{$CODEPAGE UTF8}{$H-}
{$asmmode intel}
program k0_memorymanager;

var
  MM, M2: TMemoryManager;

procedure Put(Value: Byte);
begin
  asm
    mov al, Value
    mov dx, 233
    out dx, al
  end;
end;

procedure Say(const S: ShortString);
var
  K: LongInt;
begin
  for K := 1 to Length(S) do
    Put(Ord(S[K]));
  Put(10);
end;

function FakeGetMem(Size: PtrUInt): Pointer;
begin
  FakeGetMem := nil;
end;

procedure Finish(Code: Byte);
begin
  asm
    mov al, Code
    out 244, al
  @stop:
    hlt
    jmp @stop
  end;
end;

begin
  if SizeOf(MM) <> 104 then
  begin
    Say('KISTOCHKA UEFI MEMORY MANAGER FAIL size');
    Finish(35);
  end;

  GetMemoryManager(MM);
  if MM.NeedLock or (MM.GetMem <> nil) or (MM.TryGetMem <> nil) then
  begin
    Say('KISTOCHKA UEFI MEMORY MANAGER FAIL initial');
    Finish(35);
  end;

  MM.NeedLock := True;
  MM.GetMem := @FakeGetMem;
  MM.TryGetMem := @FakeGetMem;
  SetMemoryManager(MM);

  GetMemoryManager(M2);
  if not M2.NeedLock or (M2.GetMem <> MM.GetMem) or
     (M2.TryGetMem <> MM.TryGetMem) then
  begin
    Say('KISTOCHKA UEFI MEMORY MANAGER FAIL roundtrip');
    Finish(35);
  end;

  M2.NeedLock := False;
  SetMemoryManager(M2);
  GetMemoryManager(MM);
  if MM.NeedLock then
  begin
    Say('KISTOCHKA UEFI MEMORY MANAGER FAIL reset');
    Finish(35);
  end;

  Say('KISTOCHKA UEFI MEMORY MANAGER PASS');
  Finish(33);
end.
