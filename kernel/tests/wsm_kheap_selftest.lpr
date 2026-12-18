{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Купа ядра на хост╕: вир╕внювання, ц╕л╕сн╕сть вм╕сту п╕д випадковим навантаженням,
  повторне використання, меж╕ вказ╕вник╕в, вичерпання й повторна ╕н╕ц╕ал╕зац╕я. }
program wsm_kheap_selftest;

{$mode objfpc}{$H+}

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
    WriteLn(#$F0#$F2#$EF#$F7#$E1#$EC': ', What);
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
  Check(Good, '20000 '#$D7#$C9#$D0#$C1#$C4#$CB#$CF#$D7#$C9#$C8' '#$CB#$D2#$CF#$CB#$A6#$D7' '#$CE#$C5' '#$D0#$D3#$D5#$C0#$D4#$D8' '#$DE#$D5#$D6#$CF#$C7#$CF' '#$D7#$CD#$A6#$D3#$D4#$D5'');
end;

var
  A, B: Pointer;
  N, M: LongInt;
begin
  Random_;

  KHeapInit(@Arena, SizeOf(Arena));
  A := KGetMem(100);
  Check(KMemSize(A) >= 100, #$D6#$C9#$D7#$C9#$CA' '#$C2#$CC#$CF#$CB' '#$CD#$C1#$A4' '#$D0#$D2#$C1#$D7#$C9#$CC#$D8#$CE#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2'');
  Check(KMemSize(@ForeignByte) = 0, #$DE#$D5#$D6#$C9#$CA' '#$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF' '#$C2#$C5#$DA' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$D0#$C1#$CD''''#$D1#$D4#$A6'');
  Check(KFreeMem(@ForeignByte) = 0, #$DE#$D5#$D6#$C9#$CA' '#$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB' '#$CE#$C5' '#$D0#$CF#$D4#$D2#$C1#$D0#$CC#$D1#$A4' '#$D5' free-list');
  Check(KMemSize(Pointer(1)) = 0, #$CD#$C1#$CC#$C9#$CA' '#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' '#$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'');
  Check(KFreeMem(Pointer(1)) = 0, #$CD#$C1#$CC#$C9#$CA' '#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' '#$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB' '#$CE#$C5' '#$DA#$D7#$A6#$CC#$D8#$CE#$D1#$A4#$D4#$D8#$D3#$D1'');
  Check(KMemSize(Pointer(PtrUInt(A) + 1)) = 0, #$CE#$C5#$D7#$C9#$D2#$A6#$D7#$CE#$D1#$CE#$C9#$CA' '#$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'');
  Check(KFreeMem(Pointer(PtrUInt(A) + 1)) = 0, #$CE#$C5#$D7#$C9#$D2#$A6#$D7#$CE#$D1#$CE#$C9#$CA' '#$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB' '#$CE#$C5' '#$DA#$D7#$A6#$CC#$D8#$CE#$D1#$A4#$D4#$D8#$D3#$D1'');
  Check(KMemSize(Pointer(PtrUInt(A) + 16)) = 0, #$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB' '#$D5#$D3#$C5#$D2#$C5#$C4#$C9#$CE#$D5' '#$C2#$CC#$CF#$CB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'');
  Check(KFreeMem(Pointer(PtrUInt(A) + 16)) = 0, #$D7#$CE#$D5#$D4#$D2#$A6#$DB#$CE#$C0' '#$C1#$C4#$D2#$C5#$D3#$D5' '#$CE#$C5' '#$DA#$D7#$A6#$CC#$D8#$CE#$C5#$CE#$CF'');
  Check(KMemSize(Pointer(PtrUInt(@Arena) + SizeOf(Arena) + 16)) = 0,
    #$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB' '#$DA#$C1' '#$CB#$A6#$CE#$C3#$C5#$CD' '#$C1#$D2#$C5#$CE#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'');
  Check(KFreeMem(A) >= 100, #$DA#$D7#$A6#$CC#$D8#$CE#$C5#$CE#$CE#$D1' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D2#$CF#$DA#$CD#$A6#$D2' '#$C2#$CC#$CF#$CB#$C1'');
  Check(KFreeMem(A) = 0, #$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C5' '#$DA#$D7#$A6#$CC#$D8#$CE#$C5#$CE#$CE#$D1' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'');

  { Невдалий KReAllocMem не ма╓ забирати блок у викликувача.
    Доти P := Fresh записував nil нав╕ть коли купа в╕дмовила - ╕
    н╕ даних, н╕ способу зв╕льнити блок не лишалось. }
  B := KGetMem(64);
  Check(B <> nil, #$C2#$CC#$CF#$CB' '#$C4#$CC#$D1' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$CE#$C5#$D7#$C4#$C1#$CC#$CF#$C7#$CF' realloc '#$CF#$D4#$D2#$C9#$CD#$C1#$CE#$CF'');
  if B <> nil then
  begin
    PByte(B)^ := 42;
    A := KReAllocMem(B, SizeOf(Arena) * 2);   { б╕льше за арену - в╕дмова }
    Check(A = B, #$CE#$C5#$D7#$C4#$C1#$CC#$C9#$CA' realloc '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA' '#$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB'');
    Check(B <> nil, #$D7#$C9#$CB#$CC#$C9#$CB#$D5#$D7#$C1#$DE' '#$CE#$C5' '#$D7#$D4#$D2#$C1#$D4#$C9#$D7' '#$C2#$CC#$CF#$CB' '#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9'');
    Check(PByte(B)^ = 42, #$C4#$C1#$CE#$A6' '#$C2#$CC#$CF#$CB#$C1' '#$D7#$C3#$A6#$CC#$A6#$CC#$C9' '#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9'');
    Check(KFreeMem(B) >= 64, #$C2#$CC#$CF#$CB' '#$D5#$D3#$C5' '#$DD#$C5' '#$DA#$D7#$A6#$CC#$D8#$CE#$D1#$A4#$D4#$D8#$D3#$D1'');
  end;
  B := KGetMem(100);
  Check(B = A, #$DA#$D7#$A6#$CC#$D8#$CE#$C5#$CE#$C9#$CA' '#$C2#$CC#$CF#$CB' '#$D7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CF' '#$DA#$CE#$CF#$D7#$D5'');
  Check(KGetMem(SizeOf(Arena)) = nil, #$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$DA#$C1#$D0#$C9#$D4' '#$C4#$C1#$A4' nil');
  Check(KFreeMem(nil) = 0, #$DA#$D7#$A6#$CC#$D8#$CE#$C5#$CE#$CE#$D1' nil');

  KHeapInit(nil, SizeOf(Arena));
  Check(KGetMem(1) = nil, 'nil-'#$C1#$D2#$C5#$CE#$C1' '#$DA#$C1#$CC#$C9#$DB#$C1#$A4' '#$CB#$D5#$D0#$D5' '#$CE#$C5#$C1#$CB#$D4#$C9#$D7#$CE#$CF#$C0'');
  KHeapInit(@Arena, 0);
  Check(KGetMem(1) = nil, #$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2' '#$C1#$D2#$C5#$CE#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'');
  KHeapInit(@SmallArena, SizeOf(SmallArena));
  Check(KGetMem(1) = nil, #$C1#$D2#$C5#$CE#$C1' '#$CD#$C5#$CE#$DB' '#$D1#$CB' '#$CD#$A6#$CE#$A6#$CD#$C1#$CC#$D8#$CE#$C9#$CA' '#$C2#$CC#$CF#$CB' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$C1'');
  KHeapInit(Pointer(High(PtrUInt) - 7), 64);
  Check(KGetMem(1) = nil, #$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1' '#$C1#$C4#$D2#$C5#$D3#$C9' '#$C1#$D2#$C5#$CE#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'');

  KHeapInit(@Arena, SizeOf(Arena));
  A := KGetMem(100);
  KHeapInit(@Arena, SizeOf(Arena));
  Check(KMemSize(A) = 0, #$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C1' '#$A6#$CE#$A6#$C3#$A6#$C1#$CC#$A6#$DA#$C1#$C3#$A6#$D1' '#$C1#$CE#$D5#$CC#$C0#$A4' '#$D3#$D4#$C1#$D2#$A6' '#$C1#$C4#$D2#$C5#$D3#$C9'');

  KHeapInit(@Arena, SizeOf(Arena));
  N := 0;
  while KGetMem(1000) <> nil do
    Inc(N);
  Check(N > 3000, #$C1#$D2#$C5#$CE#$C1' '#$D7#$C9#$DE#$C5#$D2#$D0#$D5#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$D7#$C9#$C8#$CF#$C4#$D5' '#$DA#$C1' '#$CD#$C5#$D6#$D5'');
  KHeapInit(@Arena, SizeOf(Arena));
  M := 0;
  while KGetMem(1000) <> nil do
    Inc(M);
  Check(M = N, #$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C1' '#$A6#$CE#$A6#$C3#$A6#$C1#$CC#$A6#$DA#$C1#$C3#$A6#$D1' '#$C4#$C1#$A4' '#$DE#$C9#$D3#$D4#$D5' '#$CB#$D5#$D0#$D5'');

  if Failed = 0 then
    WriteLn('wsm_kheap: '#$D5#$D3#$A6' ', Checks, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB' '#$D0#$D2#$CF#$CA#$DB#$CC#$C9'')
  else
    WriteLn('wsm_kheap: '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7' ', Failed);
  Halt(Ord(Failed <> 0));
end.
