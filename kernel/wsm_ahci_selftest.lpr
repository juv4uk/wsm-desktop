{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самотест AHCI (K6) на хост╕, з моделлю контролера.

  Модель в╕дтворю╓ правила HBA, як╕ драйвер об╕ця╓ дотримуватись: порядок зупинки двигуна,
  вир╕внювання списку команд, обов'язков╕ поля FIS, одну PRDT. Вона запису╓ порушення,
  а не лише в╕дпов╕да╓: тест червон╕╓, якщо драйвер зм╕нив CLB п╕д час роботи двигуна,
  видав команду не з двох дозволених, поставив б╕т запису чи вийшов за арену.

  Це доводить лог╕ку драйвера й чесн╕сть модел╕ за специф╕кац╕╓ю, а не повед╕нку справжнього PCH.
}
program wsm_ahci_selftest;

{$mode objfpc}{$H+}{$Q-}{$R-}

uses
  SysUtils, wsm_block, wsm_ahci;

const
  Base = QWord($FEBF1000);
  ArenaBytes = 4096;

type
  TPortM = record
    Clb, Clbu, Fb, Fbu, Isr, Ie, Cmd, Tfd, Sig, Ssts, Serr, Ci: LongWord;
    CrBit, FrBit: Boolean;
  end;

  TModel = record
    Cap, Ghc, Pi, Vs: LongWord;
    P: array[0..31] of TPortM;
    Mem: PByte;
    MemPhys: QWord;
    Disk: PByte;
    Sectors: QWord;
    Ident: array[0..511] of Byte;
    { повед╕нка пристрою }
    CrStuck, FrStuck, BusyForever, NoComplete: Boolean;
    FailTfes, FailErrTfd, FailSerr, FailBus, ShortPrdbc, AeStuck: Boolean;
    FailAt: LongInt;           { номер доступу, що в╕дмовить; -1 н╕коли }
    { обл╕к }
    Accesses, Writes, Fences: LongInt;
    Violations, Forbidden: LongInt;
    Issued: LongInt;
    StStarts: LongInt;
    CmdsSeen: array[0..255] of LongInt;
    LastViolation: string;
  end;
  PModel = ^TModel;

var
  Checks, Failures: LongInt;
  M: TModel;
  Arena: PByte;
  ArenaRaw: Pointer;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

procedure Violate(var Mo: TModel; const S: string);
begin
  Inc(Mo.Violations);
  Mo.LastViolation := S;
end;

function Rd32(P: PByte): LongWord;
begin
  Result := LongWord(P[0]) or (LongWord(P[1]) shl 8) or (LongWord(P[2]) shl 16) or
    (LongWord(P[3]) shl 24);
end;

function InArena(const Mo: TModel; Phys, Len: QWord): Boolean;
begin
  Result := (Phys >= Mo.MemPhys) and (Phys + Len <= Mo.MemPhys + ArenaBytes);
end;

function PtrOf(const Mo: TModel; Phys: QWord): PByte;
begin
  Result := Mo.Mem + (Phys - Mo.MemPhys);
end;

procedure Execute(var Mo: TModel; Idx: LongInt);
var
  Pt: ^TPortM;
  Clb, CtPhys, Dba, Lba: QWord;
  Hdr, Ct, Dst: PByte;
  Dw0, Dbc: LongWord;
  Cmd: Byte;
begin
  Pt := @Mo.P[Idx];
  Inc(Mo.Issued);
  if ((Pt^.Cmd and $01) = 0) or ((Pt^.Cmd and $10) = 0) then
    Violate(Mo, #$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$D0#$D2#$C9' '#$DA#$D5#$D0#$C9#$CE#$C5#$CE#$CF#$CD#$D5' '#$C4#$D7#$C9#$C7#$D5#$CE#$A6'');
  Clb := QWord(Pt^.Clb) or (QWord(Pt^.Clbu) shl 32);
  if not InArena(Mo, Clb, 32) then
  begin
    Violate(Mo, 'CLB '#$D0#$CF#$DA#$C1' '#$C1#$D2#$C5#$CE#$CF#$C0'');
    Exit;
  end;
  if (Clb and 1023) <> 0 then
    Violate(Mo, 'CLB '#$CE#$C5' '#$D7#$C9#$D2#$A6#$D7#$CE#$D1#$CE#$CF' '#$CE#$C1' 1'#$EB'');
  Hdr := PtrOf(Mo, Clb);
  Dw0 := Rd32(Hdr);
  if (Dw0 and $1F) <> 5 then Violate(Mo, 'CFL '#$CE#$C5' 5');
  if (Dw0 and $40) <> 0 then Violate(Mo, #$C2#$A6#$D4' '#$DA#$C1#$D0#$C9#$D3#$D5' W '#$D5' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$D5'');
  if (Dw0 shr 16) <> 1 then Violate(Mo, 'PRDTL '#$CE#$C5' 1');
  CtPhys := QWord(Rd32(Hdr + 8)) or (QWord(Rd32(Hdr + 12)) shl 32);
  if not InArena(Mo, CtPhys, 144) then
  begin
    Violate(Mo, 'CTBA '#$D0#$CF#$DA#$C1' '#$C1#$D2#$C5#$CE#$CF#$C0'');
    Exit;
  end;
  if (CtPhys and 127) <> 0 then Violate(Mo, 'CTBA '#$CE#$C5' '#$D7#$C9#$D2#$A6#$D7#$CE#$D1#$CE#$CF' '#$CE#$C1' 128');
  Ct := PtrOf(Mo, CtPhys);
  if Ct[0] <> $27 then Violate(Mo, 'FIS '#$CE#$C5' H2D');
  if (Ct[1] and $80) = 0 then Violate(Mo, 'FIS '#$C2#$C5#$DA' '#$C2#$A6#$D4#$C1' C');
  Cmd := Ct[2];
  Inc(Mo.CmdsSeen[Cmd]);
  if (Cmd <> $EC) and (Cmd <> $25) then
    Inc(Mo.Forbidden);
  Dba := QWord(Rd32(Ct + 128)) or (QWord(Rd32(Ct + 132)) shl 32);
  Dbc := Rd32(Ct + 140);
  if (Dbc and $7FFFFFFF) <> 511 then Violate(Mo, 'DBC '#$CE#$C5' 511 '#$C1#$C2#$CF' '#$D0#$C5#$D2#$C5#$D2#$C9#$D7#$C1#$CE#$CE#$D1'');
  if (Dbc and $80000000) <> 0 then Violate(Mo, 'PRDT '#$D0#$D2#$CF#$D3#$C9#$D4#$D8' '#$D0#$C5#$D2#$C5#$D2#$C9#$D7#$C1#$CE#$CE#$D1'');
  if (Dba and 1) <> 0 then Violate(Mo, 'DBA '#$CE#$C5#$D0#$C1#$D2#$CE#$C1'');
  if not InArena(Mo, Dba, 512) then
  begin
    Violate(Mo, #$C2#$D5#$C6#$C5#$D2' '#$C4#$C1#$CE#$C9#$C8' '#$D0#$CF#$DA#$C1' '#$C1#$D2#$C5#$CE#$CF#$C0'');
    Exit;
  end;
  if Mo.NoComplete then
    Exit;
  Dst := PtrOf(Mo, Dba);
  if Cmd = $EC then
    Move(Mo.Ident[0], Dst^, 512)
  else if Cmd = $25 then
  begin
    Lba := QWord(Ct[4]) or (QWord(Ct[5]) shl 8) or (QWord(Ct[6]) shl 16) or
      (QWord(Ct[8]) shl 24) or (QWord(Ct[9]) shl 32) or (QWord(Ct[10]) shl 40);
    if Ct[7] <> $40 then Violate(Mo, 'READ DMA EXT '#$C2#$C5#$DA' '#$D2#$C5#$D6#$C9#$CD#$D5' LBA');
    if (Ct[12] <> 1) or (Ct[13] <> 0) then Violate(Mo, #$CC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB' '#$D3#$C5#$CB#$D4#$CF#$D2#$A6#$D7' '#$CE#$C5' 1');
    if Lba >= Mo.Sectors then
      Pt^.Isr := Pt^.Isr or LongWord($40000000)
    else
      Move((Mo.Disk + Lba * 512)^, Dst^, 512);
  end;
  if Mo.ShortPrdbc then
    Hdr[4] := 0
  else
  begin
    Hdr[4] := $00; Hdr[5] := $02; Hdr[6] := 0; Hdr[7] := 0;
  end;
  if Mo.FailTfes then Pt^.Isr := Pt^.Isr or LongWord($40000000);
  if Mo.FailBus then Pt^.Isr := Pt^.Isr or LongWord($08000000);
  if Mo.FailErrTfd then Pt^.Tfd := Pt^.Tfd or 1;
  if Mo.FailSerr then Pt^.Serr := Pt^.Serr or $100;
  Pt^.Ci := 0;
end;

function MRead(Context: Pointer; Physical: QWord; Width: Byte; out Value: LongWord): Boolean; cdecl;
var
  Mo: PModel;
  Off: QWord;
  Idx, Reg: LongWord;
  Pt: ^TPortM;
begin
  Mo := PModel(Context);
  Value := 0;
  Inc(Mo^.Accesses);
  if Mo^.Accesses - 1 = Mo^.FailAt then
    Exit(False);
  if (Width <> 4) or (Physical < Base) or (Physical >= Base + $1100) then
  begin
    Violate(Mo^, #$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$D0#$CF#$DA#$C1' BAR '#$DE#$C9' '#$CE#$C5' 32 '#$C2#$A6#$D4#$C9'');
    Exit(False);
  end;
  Off := Physical - Base;
  if Off < $100 then
  begin
    case Off of
      $00: Value := Mo^.Cap;
      $04: Value := Mo^.Ghc;
      $08: Value := 0;
      $0C: Value := Mo^.Pi;
      $10: Value := Mo^.Vs;
    end;
    Exit(True);
  end;
  Idx := (Off - $100) div $80;
  Reg := (Off - $100) mod $80;
  if (Mo^.Pi shr Idx) and 1 = 0 then
    Violate(Mo^, #$C4#$CF#$D3#$D4#$D5#$D0' '#$C4#$CF' '#$CE#$C5#$D2#$C5#$C1#$CC#$A6#$DA#$CF#$D7#$C1#$CE#$CF#$C7#$CF' '#$D0#$CF#$D2#$D4#$D5'');
  Pt := @Mo^.P[Idx];
  case Reg of
    $00: Value := Pt^.Clb;
    $04: Value := Pt^.Clbu;
    $08: Value := Pt^.Fb;
    $0C: Value := Pt^.Fbu;
    $10: Value := Pt^.Isr;
    $14: Value := Pt^.Ie;
    $18:
      begin
        Value := Pt^.Cmd and not LongWord($C000);
        if Pt^.CrBit then Value := Value or $8000;
        if Pt^.FrBit then Value := Value or $4000;
      end;
    $20:
      if Mo^.BusyForever then Value := $80 else Value := Pt^.Tfd;
    $24: Value := Pt^.Sig;
    $28: Value := Pt^.Ssts;
    $30: Value := Pt^.Serr;
    $38: Value := Pt^.Ci;
  end;
  Result := True;
end;

function MWrite(Context: Pointer; Physical: QWord; Width: Byte; Value: LongWord): Boolean; cdecl;
var
  Mo: PModel;
  Off: QWord;
  Idx, Reg: LongWord;
  Pt: ^TPortM;
begin
  Mo := PModel(Context);
  Inc(Mo^.Accesses);
  Inc(Mo^.Writes);
  if Mo^.Accesses - 1 = Mo^.FailAt then
    Exit(False);
  if (Width <> 4) or (Physical < Base) or (Physical >= Base + $1100) then
  begin
    Violate(Mo^, #$DA#$C1#$D0#$C9#$D3' '#$D0#$CF#$DA#$C1' BAR '#$DE#$C9' '#$CE#$C5' 32 '#$C2#$A6#$D4#$C9'');
    Exit(False);
  end;
  Off := Physical - Base;
  if Off < $100 then
  begin
    if Off = $04 then
    begin
      if (Value and not LongWord($80000000)) <> (Mo^.Ghc and not LongWord($80000000)) then
        Violate(Mo^, #$DA#$C1#$D0#$C9#$D3' '#$D5' GHC '#$DA#$CD#$A6#$CE#$C0#$A4' '#$CE#$C5' '#$CC#$C9#$DB#$C5' AE ('#$D3#$CB#$C9#$C4#$C1#$CE#$CE#$D1' HBA?)');
      if not Mo^.AeStuck then
        Mo^.Ghc := Value;
    end
    else
      Violate(Mo^, #$DA#$C1#$D0#$C9#$D3' '#$D5' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2' HBA, '#$CF#$CB#$D2#$A6#$CD' GHC');
    Exit(True);
  end;
  Idx := (Off - $100) div $80;
  Reg := (Off - $100) mod $80;
  Pt := @Mo^.P[Idx];
  case Reg of
    $00, $04, $08, $0C:
      begin
        if Pt^.CrBit or Pt^.FrBit then
          Violate(Mo^, #$C1#$C4#$D2#$C5#$D3#$C9' CLB/FB '#$DA#$CD#$A6#$CE#$C5#$CE#$CF' '#$D0#$D2#$C9' '#$D0#$D2#$C1#$C3#$C0#$C0#$DE#$CF#$CD#$D5' '#$C4#$D7#$C9#$C7#$D5#$CE#$A6'');
        case Reg of
          $00: Pt^.Clb := Value;
          $04: Pt^.Clbu := Value;
          $08: Pt^.Fb := Value;
          $0C: Pt^.Fbu := Value;
        end;
      end;
    $10: Pt^.Isr := Pt^.Isr and not Value;
    $14: Pt^.Ie := Value;
    $18:
      begin
        if ((Value and 1) <> 0) and ((Pt^.Cmd and 1) = 0) then Inc(Mo^.StStarts);
        Pt^.Cmd := Value and $11;
        if (Value and 1) <> 0 then Pt^.CrBit := True
        else if not Mo^.CrStuck then Pt^.CrBit := False;
        if (Value and $10) <> 0 then Pt^.FrBit := True
        else if not Mo^.FrStuck then Pt^.FrBit := False;
      end;
    $30: Pt^.Serr := Pt^.Serr and not Value;
    $38:
      begin
        if (Value and 1) <> 0 then
        begin
          Pt^.Ci := 1;
          Execute(Mo^, Idx);
        end;
      end;
  else
    Violate(Mo^, #$DA#$C1#$D0#$C9#$D3' '#$D5' '#$CE#$C5#$D3#$D0#$CF#$C4#$A6#$D7#$C1#$CE#$C9#$CA' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2' '#$D0#$CF#$D2#$D4#$D5'');
  end;
  Result := True;
end;

procedure MFence(Context: Pointer);
begin
  Inc(PModel(Context)^.Fences);
end;

function PutIdent(var Mo: TModel; const Model: string; Sectors: QWord; W83, W106, W117: Word;
  Word0: Word): Boolean;
var
  I: Integer;
  Ch1, Ch2: Byte;
  procedure SetW(N: Integer; V: Word);
  begin
    Mo.Ident[N * 2] := Byte(V and $FF);
    Mo.Ident[N * 2 + 1] := Byte(V shr 8);
  end;
begin
  FillChar(Mo.Ident, SizeOf(Mo.Ident), 0);
  SetW(0, Word0);
  for I := 0 to 19 do
  begin
    if 2 * I + 1 <= Length(Model) then Ch1 := Ord(Model[2 * I + 1]) else Ch1 := 32;
    if 2 * I + 2 <= Length(Model) then Ch2 := Ord(Model[2 * I + 2]) else Ch2 := 32;
    SetW(27 + I, Word(Ch1) shl 8 or Ch2);
  end;
  SetW(49, $0200);
  SetW(83, W83);
  SetW(100, Word(Sectors and $FFFF));
  SetW(101, Word((Sectors shr 16) and $FFFF));
  SetW(102, Word((Sectors shr 32) and $FFFF));
  SetW(103, Word((Sectors shr 48) and $FFFF));
  SetW(106, W106);
  SetW(117, W117);
  Result := True;
end;

procedure DefaultIdent(var Mo: TModel);
begin
  PutIdent(Mo, 'WSM TEST DISK', Mo.Sectors, $4400, $4000, 0, $0040);
end;

procedure InitModel(var Mo: TModel; Phys: QWord; Sectors: QWord);
var
  I: Integer;
begin
  FillChar(Mo, SizeOf(Mo), 0);
  Mo.Cap := LongWord($80000000) or (31 shl 8) or 5;    { S64A, NCS=32, NP=6 }
  Mo.Ghc := LongWord($80000000);
  Mo.Pi := $0F;
  Mo.Vs := $00010301;
  Mo.Mem := Arena;
  Mo.MemPhys := Phys;
  Mo.FailAt := -1;
  Mo.Sectors := Sectors;
  GetMem(Mo.Disk, Sectors * 512);
  for I := 0 to Sectors * 512 - 1 do
    Mo.Disk[I] := Byte((I * 7 + I div 512) and $FF);
  Mo.P[0].Ssts := $113; Mo.P[0].Sig := WSM_AHCI_SIG_ATA;    { SATA, д╕╓ }
  Mo.P[1].Ssts := $113; Mo.P[1].Sig := WSM_AHCI_SIG_ATAPI; { ATAPI }
  Mo.P[2].Ssts := $000; Mo.P[2].Sig := $FFFFFFFF;           { порожньо }
  Mo.P[3].Ssts := $213; Mo.P[3].Sig := WSM_AHCI_SIG_ATA;    { SATA, частковий IPM }
  for I := 0 to 3 do
    Mo.P[I].Tfd := $50;
  DefaultIdent(Mo);
end;

procedure FreeModel(var Mo: TModel);
begin
  if Mo.Disk <> nil then
    FreeMem(Mo.Disk);
  Mo.Disk := nil;
end;

function Env: TAhciEnv;
begin
  Result.Context := @M;
  Result.MmioRead := @MRead;
  Result.MmioWrite := @MWrite;
  Result.Fence := @MFence;
end;

function DiskSum(const Mo: TModel): LongWord;
var
  I: QWord;
begin
  Result := 0;
  for I := 0 to Mo.Sectors * 512 - 1 do
    Result := Result * 31 + Mo.Disk[I];
end;

var
  H: TAhciHba;
  D: TAhciDisk;
  Er: TAhciError;
  Buf: TBlockBuffer;
  Dev: TBlockDevice;
  Sum0: LongWord;
  K, I: LongInt;
  Ok: Boolean;
  TotalAccesses: LongInt;
  TotalForbidden, TotalViolations: LongInt;
  Payload: TBlockPayload;
  PLen: LongWord;
  BErr: TBlockError;
  EnvNoRead: TAhciEnv;
  InvAccesses, Swallowed, Running, NoCode: LongInt;

function SameBytes(A: PByte; const B: TBlockBuffer): Boolean;
begin
  Result := CompareByte(A^, B[0], 512) = 0;
end;

procedure NewModel(Phys: QWord; Sectors: QWord);
begin
  FillChar(Arena^, ArenaBytes, $A5);
  InitModel(M, Phys, Sectors);
end;

procedure Acc;
begin
  Inc(TotalForbidden, M.Forbidden);
  Inc(TotalViolations, M.Violations);
  FreeModel(M);
end;

function TryOpen(Port: LongWord; Phys: QWord; Budget: LongWord): Boolean;
begin
  if not WsmAhciInventory(H, Env, Base, Er) then
    Exit(False);
  Result := WsmAhciPortOpen(H, Port, Arena, Phys, Budget, D, Er);
end;

begin
  Checks := 0; Failures := 0;
  TotalForbidden := 0; TotalViolations := 0;
  GetMem(ArenaRaw, ArenaBytes + 4096);
  Arena := PByte((PtrUInt(ArenaRaw) + 4095) and not PtrUInt(4095));

  { ================= огляд ================= }
  NewModel($10000, 64);
  Ok := WsmAhciInventory(H, Env, Base, Er);
  Check(#$CF#$C7#$CC#$D1#$C4': '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2' '#$D2#$CF#$DA#$D0#$A6#$DA#$CE#$C1#$CE#$CF'', Ok and (Er = aeNone) and H.Inventoried);
  Check(#$CF#$C7#$CC#$D1#$C4': '#$CF#$C7#$CC#$D1#$C4' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D0#$C9#$DB#$C5' '#$D7' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$C9'', M.Writes = 0);
  Check(#$CF#$C7#$CC#$D1#$C4': CAP '#$D2#$CF#$DA#$A6#$C2#$D2#$C1#$CE#$CF' (64 '#$C2#$A6#$D4#$C9', 6 '#$D0#$CF#$D2#$D4#$A6#$D7', 32 '#$D3#$CC#$CF#$D4#$C9')',
    H.Addr64 and (H.PortLimit = 6) and (H.SlotCount = 32));
  Check(#$CF#$C7#$CC#$D1#$C4': AE '#$D7#$C9#$C4#$CE#$CF'', H.AhciEnabled);
  Check(#$CF#$C7#$CC#$D1#$C4': '#$D0#$CF#$D2#$D4' 0 SATA', H.Ports[0].Kind = apkSata);
  Check(#$CF#$C7#$CC#$D1#$C4': '#$D0#$CF#$D2#$D4' 1 ATAPI', H.Ports[1].Kind = apkAtapi);
  Check(#$CF#$C7#$CC#$D1#$C4': '#$D0#$CF#$D2#$D4' 2 '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'', H.Ports[2].Kind = apkNone);
  Check(#$CF#$C7#$CC#$D1#$C4': '#$D0#$CF#$D2#$D4' 3 SATA '#$D0#$D2#$C9' '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$CF#$CD#$D5' IPM', (H.Ports[3].Kind = apkSata) and (H.Ports[3].Ipm = 2));
  Check(#$CF#$C7#$CC#$D1#$C4': '#$CE#$C5#$D2#$C5#$C1#$CC#$A6#$DA#$CF#$D7#$C1#$CE#$C9#$CA' '#$D0#$CF#$D2#$D4' 5 '#$CE#$C5' '#$DE#$C9#$D4#$C1#$D7#$D3#$D1' '#$A6' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'', not H.Ports[5].Implemented);
  Check(#$CF#$C7#$CC#$D1#$C4': SATA-'#$C4#$C9#$D3#$CB#$A6#$D7' '#$C4#$D7#$C1' (0 '#$A6' 3)', H.SataCount = 2);
  Check(#$CF#$C7#$CC#$D1#$C4': '#$D6#$CF#$C4#$CE#$C9#$C8' '#$D0#$CF#$D2#$D5#$DB#$C5#$CE#$D8' '#$CD#$CF#$C4#$C5#$CC#$A6'', M.Violations = 0);
  Acc;

  NewModel($10000, 64);
  EnvNoRead := Env;
  EnvNoRead.MmioRead := nil;
  Check(#$CF#$C7#$CC#$D1#$C4': '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' MmioRead '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', (not WsmAhciInventory(H, EnvNoRead, Base, Er)) and
    (Er = aeBadArgument));
  Check(#$CF#$C7#$CC#$D1#$C4': '#$CE#$D5#$CC#$D8#$CF#$D7#$C1' '#$C2#$C1#$DA#$C1'', (not WsmAhciInventory(H, Env, 0, Er)) and (Er = aeBadArgument));
  Check(#$CF#$C7#$CC#$D1#$C4': '#$CE#$C5#$D7#$C9#$D2#$A6#$D7#$CE#$D1#$CE#$C1' '#$C2#$C1#$DA#$C1'', (not WsmAhciInventory(H, Env, Base + 2, Er)) and (Er = aeBadArgument));
  Check(#$CF#$C7#$CC#$D1#$C4': '#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1' '#$C2#$C1#$DA#$C9'', (not WsmAhciInventory(H, Env, High(QWord) - 16, Er)) and
    (Er = aeBadArgument));
  Acc;

  NewModel($10000, 64); M.Vs := 0;
  Check(#$CF#$C7#$CC#$D1#$C4': VS=0 '#$C3#$C5' '#$CE#$C5' AHCI', (not WsmAhciInventory(H, Env, Base, Er)) and (Er = aeNotAhci) and
    (not H.Inventoried));
  Acc;
  NewModel($10000, 64); M.Vs := $FFFFFFFF;
  Check(#$CF#$C7#$CC#$D1#$C4': VS='#$D5#$D3#$A6' '#$CF#$C4#$C9#$CE#$C9#$C3#$A6' ('#$DA#$CE#$D1#$D4#$C9#$CA' '#$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA')', (not WsmAhciInventory(H, Env, Base, Er)) and
    (Er = aeNotAhci));
  Acc;
  NewModel($10000, 64); M.Ghc := $FFFFFFFF;
  Check(#$CF#$C7#$CC#$D1#$C4': GHC='#$D5#$D3#$A6' '#$CF#$C4#$C9#$CE#$C9#$C3#$A6'', (not WsmAhciInventory(H, Env, Base, Er)) and (Er = aeNotAhci));
  Acc;
  NewModel($10000, 64); M.Pi := 0;
  Check(#$CF#$C7#$CC#$D1#$C4': PI=0 '#$CE#$C5#$CD#$C1' '#$D0#$CF#$D2#$D4#$A6#$D7'', (not WsmAhciInventory(H, Env, Base, Er)) and (Er = aeNoPorts));
  Acc;
  NewModel($10000, 64); M.Pi := $FF;
  Check(#$CF#$C7#$CC#$D1#$C4': PI '#$CD#$C1#$A4' '#$C2#$A6#$CC#$D8#$DB#$C5' '#$D0#$CF#$D2#$D4#$A6#$D7', '#$CE#$A6#$D6' CAP.NP', (not WsmAhciInventory(H, Env, Base, Er)) and
    (Er = aeNotAhci));
  Acc;

  { в╕дмова MMIO на кожному читанн╕ огляду }
  NewModel($10000, 64);
  Ok := WsmAhciInventory(H, Env, Base, Er);
  TotalAccesses := M.Accesses;
  Acc;
  for K := 0 to TotalAccesses - 1 do
  begin
    NewModel($10000, 64);
    M.FailAt := K;
    Ok := WsmAhciInventory(H, Env, Base, Er);
    if Ok or H.Inventoried or (Er <> aeMmio) then
      Check(#$CF#$C7#$CC#$D1#$C4': '#$DA#$C2#$A6#$CA' MMIO '#$CE#$C1' '#$C4#$CF#$D3#$D4#$D5#$D0#$A6' ' + IntToStr(K) + ' '#$CE#$C5' '#$C4#$C1#$A4' '#$C7#$CF#$D4#$CF#$D7#$CF#$C7#$CF' '#$CF#$C7#$CC#$D1#$C4#$D5'', False);
    Acc;
  end;
  Check(#$CF#$C7#$CC#$D1#$C4': '#$DA#$C2#$A6#$CA' '#$CE#$C1' '#$CB#$CF#$D6#$CE#$CF#$CD#$D5' '#$DA' ' + IntToStr(TotalAccesses) + ' '#$C4#$CF#$D3#$D4#$D5#$D0#$A6#$D7' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', True);

  { ================= вв╕мкнення AHCI ================= }
  NewModel($10000, 64); M.Ghc := 0;
  WsmAhciInventory(H, Env, Base, Er);
  Check('AE: '#$C4#$CF' '#$D7#$D7#$A6#$CD#$CB#$CE#$C5#$CE#$CE#$D1' AE=0', not H.AhciEnabled);
  Check('AE: '#$D7#$D7#$A6#$CD#$CB#$CE#$C5#$CE#$CE#$D1' '#$D0#$D2#$CF#$C8#$CF#$C4#$C9#$D4#$D8'', WsmAhciEnableAhci(H, Er) and H.AhciEnabled and
    (M.Ghc = LongWord($80000000)));
  Check('AE: '#$CD#$CF#$C4#$C5#$CC#$D8' '#$CE#$C5' '#$C2#$C1#$DE#$C9#$D4#$D8' '#$A6#$CE#$DB#$C9#$C8' '#$DA#$C1#$D0#$C9#$D3#$A6#$D7' '#$D5' GHC', M.Violations = 0);
  Acc;
  NewModel($10000, 64); M.Ghc := 0; M.AeStuck := True;
  WsmAhciInventory(H, Env, Base, Er);
  Check('AE: '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2' '#$CE#$C5' '#$D7#$CD#$C9#$CB#$C1#$A4#$D4#$D8#$D3#$D1', '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', (not WsmAhciEnableAhci(H, Er)) and (Er = aeNotEnabled));
  Acc;
  FillChar(H, SizeOf(H), 0);
  Check('AE: '#$C2#$C5#$DA' '#$CF#$C7#$CC#$D1#$C4#$D5' '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', (not WsmAhciEnableAhci(H, Er)) and (Er = aeBadArgument));

  { ================= в╕дкриття, читання ================= }
  NewModel($10000, 64);
  Sum0 := DiskSum(M);
  Ok := TryOpen(0, $10000, 1000);
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': '#$D0#$CF#$D2#$D4' 0 '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF'', Ok and (Er = aeNone) and D.Opened);
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': '#$A4#$CD#$CE#$A6#$D3#$D4#$D8' '#$DA' IDENTIFY', D.Sectors = 64);
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': '#$CD#$CF#$C4#$C5#$CC#$D8' '#$A6#$DA' IDENTIFY, '#$D0#$D2#$CF#$C2#$A6#$CC#$C9' '#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CF'', D.Model = 'WSM TEST DISK');
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': '#$C4#$D7#$C9#$C7#$D5#$CE' '#$A6' '#$D0#$D2#$C9#$CA#$CD#$C1#$DE' FIS '#$DA#$C1#$D0#$D5#$DD#$C5#$CE#$A6'',
    ((M.P[0].Cmd and $11) = $11) and M.P[0].CrBit and M.P[0].FrBit);
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': CLB '#$A6' FB '#$C4#$CF#$D2#$A6#$D7#$CE#$C0#$C0#$D4#$D8' '#$C1#$D2#$C5#$CE#$A6'', (M.P[0].Clb = $10000) and (M.P[0].Fb = $10000 + 1024) and
    (M.P[0].Clbu = 0) and (M.P[0].Fbu = 0));
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': '#$D0#$C5#$D2#$C5#$D2#$C9#$D7#$C1#$CE#$CE#$D1' '#$D0#$CF#$D2#$D4#$D5' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF'', M.P[0].Ie = 0);
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': '#$A4#$C4#$C9#$CE#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$C2#$D5#$CC#$C1' IDENTIFY', (M.CmdsSeen[$EC] = 1) and (M.Issued = 1));
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': '#$CD#$CF#$C4#$C5#$CC#$D8' '#$CE#$C5' '#$C2#$C1#$DE#$C9#$D4#$D8' '#$D0#$CF#$D2#$D5#$DB#$C5#$CE#$D8'', M.Violations = 0);
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': '#$C2#$C1#$D2''#39#$A4#$D2#$C9' '#$D3#$D4#$C1#$D7#$C9#$CC#$C9#$D3#$D1'', M.Fences >= 2);
  Ok := WsmAhciReadSector(D, 0, Buf, Er);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': '#$D3#$C5#$CB#$D4#$CF#$D2' 0', Ok and SameBytes(M.Disk, Buf));
  Ok := WsmAhciReadSector(D, 63, Buf, Er);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': '#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2'', Ok and SameBytes(M.Disk + 63 * 512, Buf));
  Ok := WsmAhciReadSector(D, 17, Buf, Er);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': '#$C4#$CF#$D7#$A6#$CC#$D8#$CE#$C9#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2'', Ok and SameBytes(M.Disk + 17 * 512, Buf));
  Ok := WsmAhciReadSector(D, 64, Buf, Er);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': LBA '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF' '#$C2#$C5#$DA' '#$CB#$CF#$CD#$C1#$CE#$C4#$C9'', (not Ok) and (Er = aeOutOfRange) and
    (M.Issued = 4) and (not D.Failed));
  Ok := WsmAhciReadSector(D, QWord($FFFFFFFFFFFF), Buf, Er);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': '#$D7#$C5#$CC#$C9#$DE#$C5#$DA#$CE#$C9#$CA' LBA '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', (not Ok) and (Er = aeOutOfRange));
  WsmAhciAsBlockDevice(D, Dev);
  Check(#$C2#$CC#$CF#$CB': '#$D2#$CF#$DA#$CD#$A6#$D2' '#$A6' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8'', (Dev.BlockSize = 512) and (Dev.BlockCount = 64));
  Check(#$C2#$CC#$CF#$CB': '#$DA#$C1#$D0#$C9#$D3#$D5' '#$CA' flush '#$CE#$C5#$CD#$C1#$A4'', (not Assigned(Dev.WriteBlock)) and (not Assigned(Dev.Flush)));
  Check(#$C2#$CC#$CF#$CB': '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$DE#$C5#$D2#$C5#$DA' '#$C1#$C4#$C1#$D0#$D4#$C5#$D2'', Dev.ReadBlock(Dev.Context, 5, Buf) and SameBytes(M.Disk + 5 * 512, Buf));
  Check(#$C2#$CC#$CF#$CB': WSMB-'#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$D3#$C5#$CB#$D4#$CF#$D2#$C1' '#$C2#$C5#$DA' '#$CB#$C1#$C4#$D2#$D5' '#$C4#$C1#$A4' '#$D0#$CF#$CD#$C9#$CC#$CB#$D5'', not WsmBlockRead(Dev, 1, Payload, PLen, BErr));
  WsmAhciPortClose(D);
  Check(#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1': '#$C4#$D7#$C9#$C7#$D5#$CE' '#$DA#$D5#$D0#$C9#$CE#$C5#$CE#$CF'', ((M.P[0].Cmd and $11) = 0) and (not M.P[0].CrBit) and (not M.P[0].FrBit));
  Check(#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1': '#$D0#$CF#$D2#$D4' '#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9#$CA' '#$A6' '#$DE#$C9#$D4#$C1#$D4#$C9' '#$CE#$C5' '#$C4#$C1#$A4'',
    (not WsmAhciReadSector(D, 0, Buf, Er)) and (Er = aeNotOpen));
  WsmAhciPortClose(D);
  Check(#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1': '#$C4#$D7#$A6#$DE#$A6' '#$C2#$C5#$DA#$D0#$C5#$DE#$CE#$CF'', not D.Opened);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$CC#$C9#$DB#$C9#$CC#$CF' '#$C4#$C9#$D3#$CB' '#$C2#$C5#$DA' '#$DA#$CD#$A6#$CE'', DiskSum(M) = Sum0);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': '#$D6#$CF#$C4#$CE#$C9#$C8' '#$D0#$CF#$D2#$D5#$DB#$C5#$CE#$D8' '#$CD#$CF#$C4#$C5#$CC#$A6' '#$CA' '#$DA#$C1#$C2#$CF#$D2#$CF#$CE#$C5#$CE#$C9#$C8' '#$CB#$CF#$CD#$C1#$CE#$C4'', (M.Violations = 0) and (M.Forbidden = 0));
  Acc;

  { кадр WSMB на сектор╕ 0 }
  NewModel($10000, 64);
  begin
    FillChar(Buf, SizeOf(Buf), 0);
    Buf[0] := Ord('W'); Buf[1] := Ord('S'); Buf[2] := Ord('M'); Buf[3] := Ord('B'); Buf[4] := 1;
    Buf[8] := 4;
    Buf[16] := Ord('T'); Buf[17] := Ord('E'); Buf[18] := Ord('S'); Buf[19] := Ord('T');
    { FNV-1a("TEST") = 0xAFFD9F56? обчислю╓мо тим самим кодом, що перев╕ря╓ блок }
    PLen := $811C9DC5;
    for I := 16 to 19 do PLen := (PLen xor Buf[I]) * $01000193;
    Buf[12] := Byte(PLen and $FF); Buf[13] := Byte((PLen shr 8) and $FF);
    Buf[14] := Byte((PLen shr 16) and $FF); Buf[15] := Byte(PLen shr 24);
    Move(Buf[0], M.Disk^, 512);
  end;
  Ok := TryOpen(0, $10000, 1000);
  WsmAhciAsBlockDevice(D, Dev);
  Check(#$CB#$C1#$C4#$D2' WSMB '#$DE#$C5#$D2#$C5#$DA' AHCI '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'', Ok and WsmBlockRead(Dev, 0, Payload, PLen, BErr) and
    (PLen = 4) and (Payload[0] = Ord('T')) and (Payload[3] = Ord('T')));
  Acc;

  { 64-б╕тна арена }
  NewModel(QWord($123456000), 64);
  Ok := TryOpen(0, QWord($123456000), 1000);
  Check('64 '#$C2#$A6#$D4#$C9': '#$C1#$D2#$C5#$CE#$C1' '#$D7#$C9#$DD#$C5' 4 '#$E7#$A6#$E2' '#$D0#$D2#$C1#$C3#$C0#$A4', '#$CB#$CF#$CC#$C9' HBA '#$D7#$CD#$A6#$A4' S64A',
    Ok and (M.P[0].Clb = LongWord($23456000)) and (M.P[0].Clbu = 1) and (M.P[0].Fbu = 1));
  Ok := Ok and WsmAhciReadSector(D, 3, Buf, Er) and SameBytes(M.Disk + 3 * 512, Buf);
  Check('64 '#$C2#$A6#$D4#$C9': '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$DA' '#$D7#$C9#$D3#$CF#$CB#$CF#$A7' '#$C1#$D2#$C5#$CE#$C9'', Ok and (M.Violations = 0));
  Acc;
  NewModel(QWord($123456000), 64);
  M.Cap := M.Cap and not LongWord($80000000);
  Check(#$C2#$C5#$DA' S64A '#$C1#$D2#$C5#$CE#$C1' '#$D7#$C9#$DD#$C5' 4 '#$E7#$A6#$E2' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF' '#$D4#$CF#$D2#$CB#$C1#$CE#$CE#$D1' '#$D0#$CF#$D2#$D4#$D5'',
    (not TryOpen(0, QWord($123456000), 1000)) and (Er = aeNoDma64) and (M.Writes = 0));
  Acc;
  NewModel($FFFFF000, 64);
  M.Cap := M.Cap and not LongWord($80000000);
  Check(#$C2#$C5#$DA' S64A '#$C1#$D2#$C5#$CE#$C1', '#$DD#$CF' '#$DA#$C1#$CB#$A6#$CE#$DE#$D5#$A4#$D4#$D8#$D3#$D1' '#$CE#$C1' '#$CD#$C5#$D6#$A6' 4 '#$E7#$A6#$E2', '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$C1'', TryOpen(0, $FFFFF000, 1000));
  Acc;

  { двигун працював до нас (залишок прошивки) }
  NewModel($10000, 64);
  M.P[0].Cmd := $11; M.P[0].CrBit := True; M.P[0].FrBit := True;
  Ok := TryOpen(0, $10000, 1000);
  Check(#$C4#$D7#$C9#$C7#$D5#$CE' '#$D0#$D2#$CF#$DB#$C9#$D7#$CB#$C9' '#$DA#$D5#$D0#$C9#$CE#$C5#$CE#$CF' '#$C4#$CF' '#$DA#$CD#$A6#$CE#$C9' CLB, '#$D0#$CF#$D2#$D5#$DB#$C5#$CE#$D8' '#$CE#$C5#$CD#$C1'', Ok and (M.Violations = 0));
  Acc;

  { ================= в╕дмови в╕дкриття ================= }
  NewModel($10000, 64);
  WsmAhciInventory(H, Env, Base, Er);
  Check(#$D0#$CF#$D2#$D4' 5 '#$CE#$C5' '#$D2#$C5#$C1#$CC#$A6#$DA#$CF#$D7#$C1#$CE#$C9#$CA'', (not WsmAhciPortOpen(H, 5, Arena, $10000, 100, D, Er)) and (Er = aeBadPort));
  Check(#$D0#$CF#$D2#$D4' 32 '#$D0#$CF#$DA#$C1' '#$C4#$A6#$C1#$D0#$C1#$DA#$CF#$CE#$CF#$CD'', (not WsmAhciPortOpen(H, 32, Arena, $10000, 100, D, Er)) and (Er = aeBadPort));
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D0#$CF#$D2#$D4' 2: '#$CE#$C5#$CD#$C1' '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$C0'', (not WsmAhciPortOpen(H, 2, Arena, $10000, 100, D, Er)) and (Er = aeNoDevice));
  Check(#$D0#$CF#$D2#$D4' 1: ATAPI '#$CE#$C5' '#$C4#$C9#$D3#$CB'', (not WsmAhciPortOpen(H, 1, Arena, $10000, 100, D, Er)) and (Er = aePortNotSata));
  Check(#$D0#$CF#$D2#$D4' 3: '#$CB#$C1#$CE#$C1#$CC' '#$CE#$C5' '#$C1#$CB#$D4#$C9#$D7#$CE#$C9#$CA'', (not WsmAhciPortOpen(H, 3, Arena, $10000, 100, D, Er)) and (Er = aePhyNotReady));
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$C1#$D2#$C5#$CE#$C1'', (not WsmAhciPortOpen(H, 0, nil, $10000, 100, D, Er)) and (Er = aeBadArena));
  Check(#$C1#$D2#$C5#$CE#$C1' '#$DA' '#$CE#$D5#$CC#$D8#$CF#$D7#$CF#$C0' '#$C6#$A6#$DA#$C9#$DE#$CE#$CF#$C0' '#$C1#$C4#$D2#$C5#$D3#$CF#$C0'', (not WsmAhciPortOpen(H, 0, Arena, 0, 100, D, Er)) and (Er = aeBadArena));
  Check(#$CE#$C5#$D7#$C9#$D2#$A6#$D7#$CE#$D1#$CE#$C1' '#$C6#$A6#$DA#$C9#$DE#$CE#$C1' '#$C1#$C4#$D2#$C5#$D3#$C1' '#$C1#$D2#$C5#$CE#$C9'', (not WsmAhciPortOpen(H, 0, Arena, $10200, 100, D, Er)) and (Er = aeBadArena));
  Check(#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' '#$C2#$C0#$C4#$D6#$C5#$D4'', (not WsmAhciPortOpen(H, 0, Arena, $10000, 0, D, Er)) and (Er = aeBadArgument));
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C9' '#$C4#$CF' '#$C4#$A6#$A7' '#$CE#$C5' '#$D4#$CF#$D2#$CB#$C1#$C0#$D4#$D8#$D3#$D1' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$A6#$D7'', M.Writes = 0);
  FillChar(H, SizeOf(H), 0);
  Check(#$C2#$C5#$DA' '#$CF#$C7#$CC#$D1#$C4#$D5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9' '#$CE#$C5' '#$CD#$CF#$D6#$CE#$C1'', (not WsmAhciPortOpen(H, 0, Arena, $10000, 100, D, Er)) and (Er = aeBadArgument));
  Acc;

  NewModel($10000, 64); M.Ghc := 0;
  Check('AE '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF': '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$CC#$D1#$A4'', (not TryOpen(0, $10000, 100)) and (Er = aeNotEnabled) and (M.Writes = 0));
  Acc;

  NewModel($10000, 64);
  M.P[0].Cmd := $11; M.P[0].CrBit := True; M.P[0].FrBit := True; M.CrStuck := True;
  Check('CR '#$CE#$C5' '#$DA#$CE#$C9#$CB#$C1#$A4': aeEngineStuck '#$A6' '#$C1#$C4#$D2#$C5#$D3#$C9' '#$CE#$C5' '#$DE#$A6#$D0#$C1#$CC#$C9#$D3#$D8'', (not TryOpen(0, $10000, 50)) and
    (Er = aeEngineStuck) and (M.P[0].Clb = 0) and (M.Violations = 0));
  Acc;
  NewModel($10000, 64);
  M.P[0].Cmd := $10; M.P[0].FrBit := True; M.FrStuck := True;
  Check('FR '#$CE#$C5' '#$DA#$CE#$C9#$CB#$C1#$A4': aeEngineStuck', (not TryOpen(0, $10000, 50)) and (Er = aeEngineStuck) and (M.Violations = 0));
  Acc;

  NewModel($10000, 64); M.BusyForever := True;
  Check(#$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA' '#$DA#$C1#$CA#$CE#$D1#$D4#$C9#$CA': aeDeviceBusy, '#$C2#$C5#$DA' '#$CB#$CF#$CD#$C1#$CE#$C4', '#$C4#$D7#$C9#$C7#$D5#$CE' '#$D6#$CF#$C4#$CE#$CF#$C7#$CF' '#$D2#$C1#$DA#$D5' '#$CE#$C5' '#$D3#$D4#$C1#$D2#$D4#$D5#$D7#$C1#$D7'',
    (not TryOpen(0, $10000, 50)) and (Er = aeDeviceBusy) and (M.Issued = 0) and (M.StStarts = 0) and
    ((M.P[0].Cmd and 1) = 0));
  Acc;

  NewModel($10000, 64); M.NoComplete := True;
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$CE#$C5' '#$DA#$C1#$D7#$C5#$D2#$DB#$D5#$A4#$D4#$D8#$D3#$D1': aeCommandTimeout', (not TryOpen(0, $10000, 50)) and (Er = aeCommandTimeout));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D4#$C1#$CA#$CD#$C1#$D5#$D4#$D5' '#$C4#$D7#$C9#$C7#$D5#$CE' '#$DA#$D5#$D0#$C9#$CE#$C5#$CE#$CF'', ((M.P[0].Cmd and $11) = 0) and (not M.P[0].CrBit));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D4#$C1#$CA#$CD#$C1#$D5#$D4#$D5' '#$DE#$C9#$D4#$C1#$D4#$C9' '#$CE#$C5' '#$CD#$CF#$D6#$CE#$C1'', (not WsmAhciReadSector(D, 0, Buf, Er)) and (Er = aeNotOpen));
  Acc;

  NewModel($10000, 64); M.FailTfes := True;
  Check('TFES '#$D0#$D2#$C9' IDENTIFY: aeTaskFile', (not TryOpen(0, $10000, 100)) and (Er = aeTaskFile) and
    ((M.P[0].Cmd and 1) = 0));
  Acc;
  NewModel($10000, 64); M.FailErrTfd := True;
  Check('ERR '#$D5' TFD: aeTaskFile', (not TryOpen(0, $10000, 100)) and (Er = aeTaskFile));
  Acc;
  NewModel($10000, 64); M.FailSerr := True;
  Check(#$C6#$C1#$D4#$C1#$CC#$D8#$CE#$A6' '#$C2#$A6#$D4#$C9' SERR: aeSataError', (not TryOpen(0, $10000, 100)) and (Er = aeSataError));
  Acc;
  NewModel($10000, 64); M.FailBus := True;
  Check(#$D0#$CF#$CD#$C9#$CC#$CB#$C1' '#$DB#$C9#$CE#$C9' '#$D7' IS: aeSataError', (not TryOpen(0, $10000, 100)) and (Er = aeSataError));
  Acc;
  NewModel($10000, 64); M.ShortPrdbc := True;
  Check('PRDBC '#$CE#$C5' 512: aeShortTransfer', (not TryOpen(0, $10000, 100)) and (Er = aeShortTransfer));
  Acc;

  { зб╕й посеред читання отрую╓ порт }
  NewModel($10000, 64);
  Ok := TryOpen(0, $10000, 100);
  M.FailTfes := True;
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$DA' TFES: '#$D0#$CF#$CD#$C9#$CC#$CB#$C1'', Ok and (not WsmAhciReadSector(D, 2, Buf, Er)) and (Er = aeTaskFile));
  M.FailTfes := False;
  Check(#$D0#$A6#$D3#$CC#$D1' '#$DA#$C2#$CF#$C0' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$D0#$CF#$D2#$D4' '#$CD#$C5#$D2#$D4#$D7#$C9#$CA', '#$CE#$CF#$D7#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$CE#$C5' '#$D7#$C9#$C4#$C1#$A4#$D4#$D8#$D3#$D1'', (not WsmAhciReadSector(D, 2, Buf, Er)) and
    (Er = aeNotOpen) and (M.Issued = 2) and ((M.P[0].Cmd and 1) = 0));
  Acc;

  { ================= IDENTIFY ================= }
  NewModel($10000, 64); FillChar(M.Ident, 512, 0);
  Check('IDENTIFY '#$DA' '#$CE#$D5#$CC#$A6#$D7'', (not TryOpen(0, $10000, 100)) and (Er = aeIdentifyBad));
  Acc;
  NewModel($10000, 64); FillChar(M.Ident, 512, $FF);
  Check('IDENTIFY '#$DA' '#$CF#$C4#$C9#$CE#$C9#$C3#$D8'', (not TryOpen(0, $10000, 100)) and (Er = aeIdentifyBad));
  Acc;
  NewModel($10000, 64); PutIdent(M, 'X', 64, $4400, $4000, 0, $8040);
  Check('IDENTIFY: ATAPI-'#$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA'', (not TryOpen(0, $10000, 100)) and (Er = aeIdentifyBad));
  Acc;
  NewModel($10000, 64); PutIdent(M, 'X', 64, $4000, $4000, 0, $0040);
  Check('IDENTIFY: '#$C2#$C5#$DA' LBA48', (not TryOpen(0, $10000, 100)) and (Er = aeNoLba48));
  Acc;
  NewModel($10000, 64); PutIdent(M, 'X', 64, $0400, $4000, 0, $0040);
  Check('IDENTIFY: '#$D3#$CC#$CF#$D7#$CF' 83 '#$CE#$C5#$C4#$A6#$CA#$D3#$CE#$C5' ('#$C2#$A6#$D4' 14 '#$CE#$C5' '#$D3#$D4#$CF#$A7#$D4#$D8')', (not TryOpen(0, $10000, 100)) and (Er = aeNoLba48));
  Acc;
  NewModel($10000, 64); PutIdent(M, 'X', 0, $4400, $4000, 0, $0040);
  Check('IDENTIFY: '#$A4#$CD#$CE#$A6#$D3#$D4#$D8' '#$CE#$D5#$CC#$D8'', (not TryOpen(0, $10000, 100)) and (Er = aeEmptyDevice));
  Acc;
  NewModel($10000, 64); PutIdent(M, 'X', QWord($FFFFFFFFFFFFFFFF), $4400, $4000, 0, $0040);
  Check('IDENTIFY: '#$A4#$CD#$CE#$A6#$D3#$D4#$D8' '#$D0#$CF#$DA#$C1' 48 '#$C2#$A6#$D4#$C1#$CD#$C9'', (not TryOpen(0, $10000, 100)) and (Er = aeIdentifyBad));
  Acc;
  NewModel($10000, 64); PutIdent(M, 'X', 64, $4400, $5000, 2048, $0040);
  Check('IDENTIFY: '#$CC#$CF#$C7#$A6#$DE#$CE#$C9#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2' 4096 (4Kn) '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', (not TryOpen(0, $10000, 100)) and (Er = aeSectorSize));
  Acc;
  NewModel($10000, 64); PutIdent(M, 'X', 64, $4400, $5000, 256, $0040);
  Check('IDENTIFY: '#$D1#$D7#$CE#$CF' '#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$C9#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2' 512 '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'', TryOpen(0, $10000, 100));
  Acc;
  NewModel($10000, 64); PutIdent(M, 'X', 64, $4400, $D000, 2048, $0040);
  Check('IDENTIFY: '#$D3#$CC#$CF#$D7#$CF' 106 '#$A6#$DA' '#$C2#$A6#$D4#$CF#$CD' 15 '#$CE#$C5#$C4#$A6#$CA#$D3#$CE#$C5' '#$CA' '#$A6#$C7#$CE#$CF#$D2#$D5#$A4#$D4#$D8#$D3#$D1'', TryOpen(0, $10000, 100));
  Acc;
  NewModel($10000, 64); PutIdent(M, 'A'#1'B'#127'C   ', 64, $4400, $4000, 0, $0040);
  Check('IDENTIFY: '#$CE#$C5#$C2#$C5#$DA#$D0#$C5#$DE#$CE#$A6' '#$D3#$C9#$CD#$D7#$CF#$CC#$C9' '#$CD#$CF#$C4#$C5#$CC#$A6' '#$DA#$C1#$CD#$A6#$CE#$C5#$CE#$CF' '#$CE#$C1' ?', TryOpen(0, $10000, 100) and (D.Model = 'A?B?C'));
  Acc;

  { ================= в╕дмова MMIO на кожному доступ╕ в╕дкриття+читання ================= }
  { Кожен доступ щасливого шляху перев╕ря╓ться драйвером, тож зб╕й будь-якого з них мусить
    зупинити в╕дкриття або читання й лишити двигун вимкненим. }
  NewModel($10000, 64);
  WsmAhciInventory(H, Env, Base, Er);
  InvAccesses := M.Accesses;
  Ok := WsmAhciPortOpen(H, 0, Arena, $10000, 100, D, Er);
  Ok := Ok and WsmAhciReadSector(D, 1, Buf, Er);
  TotalAccesses := M.Accesses - InvAccesses;
  Acc;
  Check('MMIO: '#$DD#$C1#$D3#$CC#$C9#$D7#$C9#$CA' '#$DB#$CC#$D1#$C8' '#$D2#$CF#$C2#$C9#$D4#$D8' '#$C2#$C1#$C7#$C1#$D4#$CF' '#$C4#$CF#$D3#$D4#$D5#$D0#$A6#$D7'', Ok and (TotalAccesses > 20));
  Swallowed := 0;
  Running := 0;
  NoCode := 0;
  for K := 0 to TotalAccesses - 1 do
  begin
    NewModel($10000, 64);
    WsmAhciInventory(H, Env, Base, Er);
    M.FailAt := M.Accesses + K;
    Ok := WsmAhciPortOpen(H, 0, Arena, $10000, 100, D, Er);
    if Ok then
      Ok := WsmAhciReadSector(D, 1, Buf, Er);
    if Ok then Inc(Swallowed);
    if (not Ok) and (((M.P[0].Cmd and $11) <> 0) or M.P[0].CrBit or M.P[0].FrBit) then Inc(Running);
    if (not Ok) and (Er = aeNone) then Inc(NoCode);
    Acc;
  end;
  Check('MMIO: '#$DA#$C2#$A6#$CA' '#$CE#$C1' '#$D6#$CF#$C4#$CE#$CF#$CD#$D5' '#$DA' ' + IntToStr(TotalAccesses) + ' '#$C4#$CF#$D3#$D4#$D5#$D0#$A6#$D7' '#$CE#$C5' '#$D0#$D2#$CF#$CA#$DB#$CF#$D7' '#$CE#$C5#$D0#$CF#$CD#$A6#$DE#$C5#$CE#$CF'',
    Swallowed = 0);
  Check('MMIO: '#$D0#$A6#$D3#$CC#$D1' '#$D6#$CF#$C4#$CE#$CF#$C7#$CF' '#$DA#$C2#$CF#$C0' '#$C4#$D7#$C9#$C7#$D5#$CE' '#$CE#$C5' '#$CC#$C9#$DB#$C9#$D7#$D3#$D1' '#$DA#$C1#$D0#$D5#$DD#$C5#$CE#$C9#$CD'', Running = 0);
  Check('MMIO: '#$CB#$CF#$D6#$C5#$CE' '#$DA#$C2#$A6#$CA' '#$C4#$C1#$D7' '#$CB#$CF#$C4' '#$D0#$CF#$CD#$C9#$CC#$CB#$C9'', NoCode = 0);

  { ================= читання не зм╕ню╓ диск ================= }
  Check(#$D6#$CF#$C4#$CE#$C1' '#$CD#$CF#$C4#$C5#$CC#$D8' '#$CE#$C5' '#$C2#$C1#$DE#$C9#$CC#$C1' '#$DA#$C1#$C2#$CF#$D2#$CF#$CE#$C5#$CE#$C9#$C8' '#$CB#$CF#$CD#$C1#$CE#$C4' ('#$CC#$C9#$DB#$C5' EC '#$A6' 25)', TotalForbidden = 0);
  Check(#$D6#$CF#$C4#$CE#$C1' '#$CD#$CF#$C4#$C5#$CC#$D8' '#$CE#$C5' '#$C2#$C1#$DE#$C9#$CC#$C1' '#$D0#$CF#$D2#$D5#$DB#$C5#$CE#$D8'', TotalViolations = 0);

  FreeMem(ArenaRaw);
  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures = 0 then
    WriteLn('WSM_AHCI_SELFTEST_OK')
  else
    Halt(1);
end.
