{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самотест AHCI (K6) на хості, з моделлю контролера.

  Модель відтворює правила HBA, які драйвер обіцяє дотримуватись: порядок зупинки двигуна,
  вирівнювання списку команд, обов'язкові поля FIS, одну PRDT. Вона записує порушення,
  а не лише відповідає: тест червоніє, якщо драйвер змінив CLB під час роботи двигуна,
  видав команду не з двох дозволених, поставив біт запису чи вийшов за арену.

  Це доводить логіку драйвера й чесність моделі за специфікацією, а не поведінку справжнього PCH.
}
program wsm_ahci_selftest;

{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}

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
    { поведінка пристрою }
    CrStuck, FrStuck, BusyForever, NoComplete: Boolean;
    FailTfes, FailErrTfd, FailSerr, FailBus, ShortPrdbc, AeStuck: Boolean;
    FailAt: LongInt;           { номер доступу, що відмовить; -1 ніколи }
    { облік }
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
  Rd32 := LongWord(P[0]) or (LongWord(P[1]) shl 8) or (LongWord(P[2]) shl 16) or
    (LongWord(P[3]) shl 24);
end;

function InArena(const Mo: TModel; Phys, Len: QWord): Boolean;
begin
  InArena := (Phys >= Mo.MemPhys) and (Phys + Len <= Mo.MemPhys + ArenaBytes);
end;

function PtrOf(const Mo: TModel; Phys: QWord): PByte;
begin
  PtrOf := Mo.Mem + (Phys - Mo.MemPhys);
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
    Violate(Mo, 'команда при зупиненому двигуні');
  Clb := QWord(Pt^.Clb) or (QWord(Pt^.Clbu) shl 32);
  if not InArena(Mo, Clb, 32) then
  begin
    Violate(Mo, 'CLB поза ареною');
    Exit;
  end;
  if (Clb and 1023) <> 0 then
    Violate(Mo, 'CLB не вирівняно на 1К');
  Hdr := PtrOf(Mo, Clb);
  Dw0 := Rd32(Hdr);
  if (Dw0 and $1F) <> 5 then Violate(Mo, 'CFL не 5');
  CtPhys := QWord(Rd32(Hdr + 8)) or (QWord(Rd32(Hdr + 12)) shl 32);
  if not InArena(Mo, CtPhys, 144) then
  begin
    Violate(Mo, 'CTBA поза ареною');
    Exit;
  end;
  if (CtPhys and 127) <> 0 then Violate(Mo, 'CTBA не вирівняно на 128');
  Ct := PtrOf(Mo, CtPhys);
  if Ct[0] <> $27 then Violate(Mo, 'FIS не H2D');
  if (Ct[1] and $80) = 0 then Violate(Mo, 'FIS без біта C');
  Cmd := Ct[2];
  Inc(Mo.CmdsSeen[Cmd]);
  if (Cmd <> $EC) and (Cmd <> $25) and (Cmd <> $35) and (Cmd <> $EA) then
    Inc(Mo.Forbidden);
  { W стоїть лише на записі; FLUSH не має даних. }
  if ((Dw0 and $40) <> 0) <> (Cmd = $35) then Violate(Mo, 'біт запису W не відповідає команді');
  if Cmd = $EA then
  begin
    if (Dw0 shr 16) <> 0 then Violate(Mo, 'FLUSH із PRDT');
    if Mo.NoComplete then
      Exit;
    FillChar(Hdr[4], 4, 0);
    if Mo.FailTfes then Pt^.Isr := Pt^.Isr or LongWord($40000000);
    Pt^.Ci := 0;
    Exit;
  end;
  if (Dw0 shr 16) <> 1 then Violate(Mo, 'PRDTL не 1');
  Dba := QWord(Rd32(Ct + 128)) or (QWord(Rd32(Ct + 132)) shl 32);
  Dbc := Rd32(Ct + 140);
  if (Dbc and $7FFFFFFF) <> 511 then Violate(Mo, 'DBC не 511 або переривання');
  if (Dbc and $80000000) <> 0 then Violate(Mo, 'PRDT просить переривання');
  if (Dba and 1) <> 0 then Violate(Mo, 'DBA непарна');
  if not InArena(Mo, Dba, 512) then
  begin
    Violate(Mo, 'буфер даних поза ареною');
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
    if Ct[7] <> $40 then Violate(Mo, 'READ DMA EXT без режиму LBA');
    if (Ct[12] <> 1) or (Ct[13] <> 0) then Violate(Mo, 'лічильник секторів не 1');
    if Lba >= Mo.Sectors then
      Pt^.Isr := Pt^.Isr or LongWord($40000000)
    else
      Move((Mo.Disk + Lba * 512)^, Dst^, 512);
  end
  else if Cmd = $35 then
  begin
    Lba := QWord(Ct[4]) or (QWord(Ct[5]) shl 8) or (QWord(Ct[6]) shl 16) or
      (QWord(Ct[8]) shl 24) or (QWord(Ct[9]) shl 32) or (QWord(Ct[10]) shl 40);
    if Ct[7] <> $40 then Violate(Mo, 'WRITE DMA EXT без режиму LBA');
    if (Ct[12] <> 1) or (Ct[13] <> 0) then Violate(Mo, 'лічильник секторів не 1');
    if Lba >= Mo.Sectors then
      Pt^.Isr := Pt^.Isr or LongWord($40000000)
    else
      Move(Dst^, (Mo.Disk + Lba * 512)^, 512);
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

function MRead(Context: Pointer; Physical: QWord; Width: Byte; var Value: LongWord): Boolean; cdecl;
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
    begin MRead := False; Exit; end;
  if (Width <> 4) or (Physical < Base) or (Physical >= Base + $1100) then
  begin
    Violate(Mo^, 'читання поза BAR чи не 32 біти');
    MRead := False; Exit;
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
    MRead := True; Exit;
  end;
  Idx := (Off - $100) div $80;
  Reg := (Off - $100) mod $80;
  if (Mo^.Pi shr Idx) and 1 = 0 then
    Violate(Mo^, 'доступ до нереалізованого порту');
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
  MRead := True;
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
    begin MWrite := False; Exit; end;
  if (Width <> 4) or (Physical < Base) or (Physical >= Base + $1100) then
  begin
    Violate(Mo^, 'запис поза BAR чи не 32 біти');
    MWrite := False; Exit;
  end;
  Off := Physical - Base;
  if Off < $100 then
  begin
    if Off = $04 then
    begin
      if (Value and not LongWord($80000000)) <> (Mo^.Ghc and not LongWord($80000000)) then
        Violate(Mo^, 'запис у GHC змінює не лише AE (скидання HBA?)');
      if not Mo^.AeStuck then
        Mo^.Ghc := Value;
    end
    else
      Violate(Mo^, 'запис у регістр HBA, окрім GHC');
    MWrite := True; Exit;
  end;
  Idx := (Off - $100) div $80;
  Reg := (Off - $100) mod $80;
  Pt := @Mo^.P[Idx];
  case Reg of
    $00, $04, $08, $0C:
      begin
        if Pt^.CrBit or Pt^.FrBit then
          Violate(Mo^, 'адреси CLB/FB змінено при працюючому двигуні');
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
    Violate(Mo^, 'запис у несподіваний регістр порту');
  end;
  MWrite := True;
end;

procedure MFence(Context: Pointer);
begin
  Inc(PModel(Context)^.Fences);
end;

function PutIdent(var Mo: TModel; const Model: string; Sectors: QWord; W83, W106, W117: Word;
  Word0: Word): Boolean;
var
  I: LongInt;
  Ch1, Ch2: Byte;
  procedure SetW(N: LongInt; V: Word);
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
  PutIdent := True;
end;

procedure DefaultIdent(var Mo: TModel);
begin
  PutIdent(Mo, 'WSM TEST DISK', Mo.Sectors, $4400, $4000, 0, $0040);
end;

procedure InitModel(var Mo: TModel; Phys: QWord; Sectors: QWord);
var
  I: LongInt;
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
  Mo.P[0].Ssts := $113; Mo.P[0].Sig := WSM_AHCI_SIG_ATA;    { SATA, діє }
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
  Env.Context := @M;
  Env.MmioRead := @MRead;
  Env.MmioWrite := @MWrite;
  Env.Fence := @MFence;
end;

function DiskSum(const Mo: TModel): LongWord;
var
  I: QWord;
begin
  DiskSum := 0;
  for I := 0 to Mo.Sectors * 512 - 1 do
    DiskSum := DiskSum * 31 + Mo.Disk[I];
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
  SameBytes := CompareByte(A^, B[0], 512) = 0;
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
    begin TryOpen := False; Exit; end;
  TryOpen := WsmAhciPortOpen(H, Port, Arena, Phys, Budget, D, Er);
end;

begin
  Checks := 0; Failures := 0;
  TotalForbidden := 0; TotalViolations := 0;
  GetMem(ArenaRaw, ArenaBytes + 4096);
  Arena := PByte((PtrUInt(ArenaRaw) + 4095) and not PtrUInt(4095));

  { ================= огляд ================= }
  NewModel($10000, 64);
  Ok := WsmAhciInventory(H, Env, Base, Er);
  Check('огляд: контролер розпізнано', Ok and (Er = aeNone) and H.Inventoried);
  Check('огляд: огляд нічого не пише в регістри', M.Writes = 0);
  Check('огляд: CAP розібрано (64 біти, 6 портів, 32 слоти)',
    H.Addr64 and (H.PortLimit = 6) and (H.SlotCount = 32));
  Check('огляд: AE видно', H.AhciEnabled);
  Check('огляд: порт 0 SATA', H.Ports[0].Kind = apkSata);
  Check('огляд: порт 1 ATAPI', H.Ports[1].Kind = apkAtapi);
  Check('огляд: порт 2 порожній', H.Ports[2].Kind = apkNone);
  Check('огляд: порт 3 SATA при частковому IPM', (H.Ports[3].Kind = apkSata) and (H.Ports[3].Ipm = 2));
  Check('огляд: нереалізований порт 5 не читався і порожній', not H.Ports[5].Implemented);
  Check('огляд: SATA-дисків два (0 і 3)', H.SataCount = 2);
  Check('огляд: жодних порушень моделі', M.Violations = 0);
  Acc;

  NewModel($10000, 64);
  EnvNoRead := Env;
  EnvNoRead.MmioRead := nil;
  Check('огляд: порожній MmioRead відхилено', (not WsmAhciInventory(H, EnvNoRead, Base, Er)) and
    (Er = aeBadArgument));
  Check('огляд: нульова база', (not WsmAhciInventory(H, Env, 0, Er)) and (Er = aeBadArgument));
  Check('огляд: невирівняна база', (not WsmAhciInventory(H, Env, Base + 2, Er)) and (Er = aeBadArgument));
  Check('огляд: переповнення бази', (not WsmAhciInventory(H, Env, High(QWord) - 16, Er)) and
    (Er = aeBadArgument));
  Acc;

  NewModel($10000, 64); M.Vs := 0;
  Check('огляд: VS=0 це не AHCI', (not WsmAhciInventory(H, Env, Base, Er)) and (Er = aeNotAhci) and
    (not H.Inventoried));
  Acc;
  NewModel($10000, 64); M.Vs := $FFFFFFFF;
  Check('огляд: VS=усі одиниці (знятий пристрій)', (not WsmAhciInventory(H, Env, Base, Er)) and
    (Er = aeNotAhci));
  Acc;
  NewModel($10000, 64); M.Ghc := $FFFFFFFF;
  Check('огляд: GHC=усі одиниці', (not WsmAhciInventory(H, Env, Base, Er)) and (Er = aeNotAhci));
  Acc;
  NewModel($10000, 64); M.Pi := 0;
  Check('огляд: PI=0 нема портів', (not WsmAhciInventory(H, Env, Base, Er)) and (Er = aeNoPorts));
  Acc;
  NewModel($10000, 64); M.Pi := $FF;
  Check('огляд: PI має більше портів, ніж CAP.NP', (not WsmAhciInventory(H, Env, Base, Er)) and
    (Er = aeNotAhci));
  Acc;

  { відмова MMIO на кожному читанні огляду }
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
      Check('огляд: збій MMIO на доступі ' + IntToStr(K) + ' не дає готового огляду', False);
    Acc;
  end;
  Check('огляд: збій на кожному з ' + IntToStr(TotalAccesses) + ' доступів відхилено', True);

  { ================= ввімкнення AHCI ================= }
  NewModel($10000, 64); M.Ghc := 0;
  WsmAhciInventory(H, Env, Base, Er);
  Check('AE: до ввімкнення AE=0', not H.AhciEnabled);
  Check('AE: ввімкнення проходить', WsmAhciEnableAhci(H, Er) and H.AhciEnabled and
    (M.Ghc = LongWord($80000000)));
  Check('AE: модель не бачить інших записів у GHC', M.Violations = 0);
  Acc;
  NewModel($10000, 64); M.Ghc := 0; M.AeStuck := True;
  WsmAhciInventory(H, Env, Base, Er);
  Check('AE: контролер не вмикається, відмова', (not WsmAhciEnableAhci(H, Er)) and (Er = aeNotEnabled));
  Acc;
  FillChar(H, SizeOf(H), 0);
  Check('AE: без огляду відмова', (not WsmAhciEnableAhci(H, Er)) and (Er = aeBadArgument));

  { ================= відкриття, читання ================= }
  NewModel($10000, 64);
  Sum0 := DiskSum(M);
  Ok := TryOpen(0, $10000, 1000);
  Check('відкриття: порт 0 відкрито', Ok and (Er = aeNone) and D.Opened);
  Check('відкриття: ємність з IDENTIFY', D.Sectors = 64);
  Check('відкриття: модель із IDENTIFY, пробіли обрізано', D.Model = 'WSM TEST DISK');
  Check('відкриття: двигун і приймач FIS запущені',
    ((M.P[0].Cmd and $11) = $11) and M.P[0].CrBit and M.P[0].FrBit);
  Check('відкриття: CLB і FB дорівнюють арені', (M.P[0].Clb = $10000) and (M.P[0].Fb = $10000 + 1024) and
    (M.P[0].Clbu = 0) and (M.P[0].Fbu = 0));
  Check('відкриття: переривання порту вимкнено', M.P[0].Ie = 0);
  Check('відкриття: єдина команда була IDENTIFY', (M.CmdsSeen[$EC] = 1) and (M.Issued = 1));
  Check('відкриття: модель не бачить порушень', M.Violations = 0);
  Check('відкриття: бар'#39'єри ставилися', M.Fences >= 2);
  Ok := WsmAhciReadSector(D, 0, Buf, Er);
  Check('читання: сектор 0', Ok and SameBytes(M.Disk, Buf));
  Ok := WsmAhciReadSector(D, 63, Buf, Er);
  Check('читання: останній сектор', Ok and SameBytes(M.Disk + 63 * 512, Buf));
  Ok := WsmAhciReadSector(D, 17, Buf, Er);
  Check('читання: довільний сектор', Ok and SameBytes(M.Disk + 17 * 512, Buf));
  Ok := WsmAhciReadSector(D, 64, Buf, Er);
  Check('читання: LBA за межею відхилено без команди', (not Ok) and (Er = aeOutOfRange) and
    (M.Issued = 4) and (not D.Failed));
  Ok := WsmAhciReadSector(D, QWord($FFFFFFFFFFFF), Buf, Er);
  Check('читання: величезний LBA відхилено', (not Ok) and (Er = aeOutOfRange));
  WsmAhciAsBlockDevice(D, Dev);
  Check('блок: розмір і кількість', (Dev.BlockSize = 512) and (Dev.BlockCount = 64));
  Check('блок: запису й flush немає', (not Assigned(Dev.WriteBlock)) and (not Assigned(Dev.Flush)));
  Check('блок: читання через адаптер', Dev.ReadBlock(Dev.Context, 5, Buf) and SameBytes(M.Disk + 5 * 512, Buf));
  Check('блок: WSMB-читання сектора без кадру дає помилку', not WsmBlockRead(Dev, 1, Payload, PLen, BErr));
  WsmAhciPortClose(D);
  Check('закриття: двигун зупинено', ((M.P[0].Cmd and $11) = 0) and (not M.P[0].CrBit) and (not M.P[0].FrBit));
  Check('закриття: порт не відкритий і читати не дає',
    (not WsmAhciReadSector(D, 0, Buf, Er)) and (Er = aeNotOpen));
  WsmAhciPortClose(D);
  Check('закриття: двічі безпечно', not D.Opened);
  Check('читання лишило диск без змін', DiskSum(M) = Sum0);
  Check('читання: жодних порушень моделі й заборонених команд', (M.Violations = 0) and (M.Forbidden = 0));
  Acc;

  { кадр WSMB на секторі 0 }
  NewModel($10000, 64);
  begin
    FillChar(Buf, SizeOf(Buf), 0);
    Buf[0] := Ord('W'); Buf[1] := Ord('S'); Buf[2] := Ord('M'); Buf[3] := Ord('B'); Buf[4] := 1;
    Buf[8] := 4;
    Buf[16] := Ord('T'); Buf[17] := Ord('E'); Buf[18] := Ord('S'); Buf[19] := Ord('T');
    { FNV-1a("TEST") = 0xAFFD9F56? обчислюємо тим самим кодом, що перевіряє блок }
    PLen := $811C9DC5;
    for I := 16 to 19 do PLen := (PLen xor Buf[I]) * $01000193;
    Buf[12] := Byte(PLen and $FF); Buf[13] := Byte((PLen shr 8) and $FF);
    Buf[14] := Byte((PLen shr 16) and $FF); Buf[15] := Byte(PLen shr 24);
    Move(Buf[0], M.Disk^, 512);
  end;
  Ok := TryOpen(0, $10000, 1000);
  WsmAhciAsBlockDevice(D, Dev);
  Check('кадр WSMB через AHCI читається', Ok and WsmBlockRead(Dev, 0, Payload, PLen, BErr) and
    (PLen = 4) and (Payload[0] = Ord('T')) and (Payload[3] = Ord('T')));
  Acc;

  { 64-бітна арена }
  NewModel(QWord($123456000), 64);
  Ok := TryOpen(0, QWord($123456000), 1000);
  Check('64 біти: арена вище 4 ГіБ працює, коли HBA вміє S64A',
    Ok and (M.P[0].Clb = LongWord($23456000)) and (M.P[0].Clbu = 1) and (M.P[0].Fbu = 1));
  Ok := Ok and WsmAhciReadSector(D, 3, Buf, Er) and SameBytes(M.Disk + 3 * 512, Buf);
  Check('64 біти: читання з високої арени', Ok and (M.Violations = 0));
  Acc;
  NewModel(QWord($123456000), 64);
  M.Cap := M.Cap and not LongWord($80000000);
  Check('без S64A арена вище 4 ГіБ відхиляється до торкання порту',
    (not TryOpen(0, QWord($123456000), 1000)) and (Er = aeNoDma64) and (M.Writes = 0));
  Acc;
  NewModel($FFFFF000, 64);
  M.Cap := M.Cap and not LongWord($80000000);
  Check('без S64A арена, що закінчується на межі 4 ГіБ, прийнята', TryOpen(0, $FFFFF000, 1000));
  Acc;

  { двигун працював до нас (залишок прошивки) }
  NewModel($10000, 64);
  M.P[0].Cmd := $11; M.P[0].CrBit := True; M.P[0].FrBit := True;
  Ok := TryOpen(0, $10000, 1000);
  Check('двигун прошивки зупинено до зміни CLB, порушень нема', Ok and (M.Violations = 0));
  Acc;

  { ================= відмови відкриття ================= }
  NewModel($10000, 64);
  WsmAhciInventory(H, Env, Base, Er);
  Check('порт 5 не реалізований', (not WsmAhciPortOpen(H, 5, Arena, $10000, 100, D, Er)) and (Er = aeBadPort));
  Check('порт 32 поза діапазоном', (not WsmAhciPortOpen(H, 32, Arena, $10000, 100, D, Er)) and (Er = aeBadPort));
  Check('порожній порт 2: нема пристрою', (not WsmAhciPortOpen(H, 2, Arena, $10000, 100, D, Er)) and (Er = aeNoDevice));
  Check('порт 1: ATAPI не диск', (not WsmAhciPortOpen(H, 1, Arena, $10000, 100, D, Er)) and (Er = aePortNotSata));
  Check('порт 3: канал не активний', (not WsmAhciPortOpen(H, 3, Arena, $10000, 100, D, Er)) and (Er = aePhyNotReady));
  Check('порожня арена', (not WsmAhciPortOpen(H, 0, nil, $10000, 100, D, Er)) and (Er = aeBadArena));
  Check('арена з нульовою фізичною адресою', (not WsmAhciPortOpen(H, 0, Arena, 0, 100, D, Er)) and (Er = aeBadArena));
  Check('невирівняна фізична адреса арени', (not WsmAhciPortOpen(H, 0, Arena, $10200, 100, D, Er)) and (Er = aeBadArena));
  Check('нульовий бюджет', (not WsmAhciPortOpen(H, 0, Arena, $10000, 0, D, Er)) and (Er = aeBadArgument));
  Check('відмови до дії не торкаються регістрів', M.Writes = 0);
  FillChar(H, SizeOf(H), 0);
  Check('без огляду відкрити не можна', (not WsmAhciPortOpen(H, 0, Arena, $10000, 100, D, Er)) and (Er = aeBadArgument));
  Acc;

  NewModel($10000, 64); M.Ghc := 0;
  Check('AE вимкнено: відкриття відмовляє', (not TryOpen(0, $10000, 100)) and (Er = aeNotEnabled) and (M.Writes = 0));
  Acc;

  NewModel($10000, 64);
  M.P[0].Cmd := $11; M.P[0].CrBit := True; M.P[0].FrBit := True; M.CrStuck := True;
  Check('CR не зникає: aeEngineStuck і адреси не чіпались', (not TryOpen(0, $10000, 50)) and
    (Er = aeEngineStuck) and (M.P[0].Clb = 0) and (M.Violations = 0));
  Acc;
  NewModel($10000, 64);
  M.P[0].Cmd := $10; M.P[0].FrBit := True; M.FrStuck := True;
  Check('FR не зникає: aeEngineStuck', (not TryOpen(0, $10000, 50)) and (Er = aeEngineStuck) and (M.Violations = 0));
  Acc;

  NewModel($10000, 64); M.BusyForever := True;
  Check('пристрій зайнятий: aeDeviceBusy, без команд, двигун жодного разу не стартував',
    (not TryOpen(0, $10000, 50)) and (Er = aeDeviceBusy) and (M.Issued = 0) and (M.StStarts = 0) and
    ((M.P[0].Cmd and 1) = 0));
  Acc;

  NewModel($10000, 64); M.NoComplete := True;
  Check('команда не завершується: aeCommandTimeout', (not TryOpen(0, $10000, 50)) and (Er = aeCommandTimeout));
  Check('після таймауту двигун зупинено', ((M.P[0].Cmd and $11) = 0) and (not M.P[0].CrBit));
  Check('після таймауту читати не можна', (not WsmAhciReadSector(D, 0, Buf, Er)) and (Er = aeNotOpen));
  Acc;

  NewModel($10000, 64); M.FailTfes := True;
  Check('TFES при IDENTIFY: aeTaskFile', (not TryOpen(0, $10000, 100)) and (Er = aeTaskFile) and
    ((M.P[0].Cmd and 1) = 0));
  Acc;
  NewModel($10000, 64); M.FailErrTfd := True;
  Check('ERR у TFD: aeTaskFile', (not TryOpen(0, $10000, 100)) and (Er = aeTaskFile));
  Acc;
  NewModel($10000, 64); M.FailSerr := True;
  Check('фатальні біти SERR: aeSataError', (not TryOpen(0, $10000, 100)) and (Er = aeSataError));
  Acc;
  NewModel($10000, 64); M.FailBus := True;
  Check('помилка шини в IS: aeSataError', (not TryOpen(0, $10000, 100)) and (Er = aeSataError));
  Acc;
  NewModel($10000, 64); M.ShortPrdbc := True;
  Check('PRDBC не 512: aeShortTransfer', (not TryOpen(0, $10000, 100)) and (Er = aeShortTransfer));
  Acc;

  { збій посеред читання отруює порт }
  NewModel($10000, 64);
  Ok := TryOpen(0, $10000, 100);
  M.FailTfes := True;
  Check('читання з TFES: помилка', Ok and (not WsmAhciReadSector(D, 2, Buf, Er)) and (Er = aeTaskFile));
  M.FailTfes := False;
  Check('після збою читання порт мертвий, нова команда не видається', (not WsmAhciReadSector(D, 2, Buf, Er)) and
    (Er = aeNotOpen) and (M.Issued = 2) and ((M.P[0].Cmd and 1) = 0));
  Acc;

  { ================= IDENTIFY ================= }
  NewModel($10000, 64); FillChar(M.Ident, 512, 0);
  Check('IDENTIFY з нулів', (not TryOpen(0, $10000, 100)) and (Er = aeIdentifyBad));
  Acc;
  NewModel($10000, 64); FillChar(M.Ident, 512, $FF);
  Check('IDENTIFY з одиниць', (not TryOpen(0, $10000, 100)) and (Er = aeIdentifyBad));
  Acc;
  NewModel($10000, 64); PutIdent(M, 'X', 64, $4400, $4000, 0, $8040);
  Check('IDENTIFY: ATAPI-пристрій', (not TryOpen(0, $10000, 100)) and (Er = aeIdentifyBad));
  Acc;
  NewModel($10000, 64); PutIdent(M, 'X', 64, $4000, $4000, 0, $0040);
  Check('IDENTIFY: без LBA48', (not TryOpen(0, $10000, 100)) and (Er = aeNoLba48));
  Acc;
  NewModel($10000, 64); PutIdent(M, 'X', 64, $0400, $4000, 0, $0040);
  Check('IDENTIFY: слово 83 недійсне (біт 14 не стоїть)', (not TryOpen(0, $10000, 100)) and (Er = aeNoLba48));
  Acc;
  NewModel($10000, 64); PutIdent(M, 'X', 0, $4400, $4000, 0, $0040);
  Check('IDENTIFY: ємність нуль', (not TryOpen(0, $10000, 100)) and (Er = aeEmptyDevice));
  Acc;
  NewModel($10000, 64); PutIdent(M, 'X', QWord($FFFFFFFFFFFFFFFF), $4400, $4000, 0, $0040);
  Check('IDENTIFY: ємність поза 48 бітами', (not TryOpen(0, $10000, 100)) and (Er = aeIdentifyBad));
  Acc;
  NewModel($10000, 64); PutIdent(M, 'X', 64, $4400, $5000, 2048, $0040);
  Check('IDENTIFY: логічний сектор 4096 (4Kn) відхилено', (not TryOpen(0, $10000, 100)) and (Er = aeSectorSize));
  Acc;
  NewModel($10000, 64); PutIdent(M, 'X', 64, $4400, $5000, 256, $0040);
  Check('IDENTIFY: явно оголошений сектор 512 прийнято', TryOpen(0, $10000, 100));
  Acc;
  NewModel($10000, 64); PutIdent(M, 'X', 64, $4400, $D000, 2048, $0040);
  Check('IDENTIFY: слово 106 із бітом 15 недійсне й ігнорується', TryOpen(0, $10000, 100));
  Acc;
  NewModel($10000, 64); PutIdent(M, 'A'#1'B'#127'C   ', 64, $4400, $4000, 0, $0040);
  Check('IDENTIFY: небезпечні символи моделі замінено на ?', TryOpen(0, $10000, 100) and (D.Model = 'A?B?C'));
  Acc;

  { ================= відмова MMIO на кожному доступі відкриття+читання ================= }
  { Кожен доступ щасливого шляху перевіряється драйвером, тож збій будь-якого з них мусить
    зупинити відкриття або читання й лишити двигун вимкненим. }
  NewModel($10000, 64);
  WsmAhciInventory(H, Env, Base, Er);
  InvAccesses := M.Accesses;
  Ok := WsmAhciPortOpen(H, 0, Arena, $10000, 100, D, Er);
  Ok := Ok and WsmAhciReadSector(D, 1, Buf, Er);
  TotalAccesses := M.Accesses - InvAccesses;
  Acc;
  Check('MMIO: щасливий шлях робить багато доступів', Ok and (TotalAccesses > 20));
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
  Check('MMIO: збій на жодному з ' + IntToStr(TotalAccesses) + ' доступів не пройшов непомічено',
    Swallowed = 0);
  Check('MMIO: після жодного збою двигун не лишився запущеним', Running = 0);
  Check('MMIO: кожен збій дав код помилки', NoCode = 0);

  { ================= запис ================= }
  NewModel($10000, 64);
  Ok := TryOpen(0, $10000, 1000);
  Sum0 := DiskSum(M);
  for I := 0 to 511 do
    Buf[I] := Byte(I * 7 + 3);
  Check('запис: без дозволу відмова без команди', Ok and (not WsmAhciWriteSector(D, 9, Buf, Er)) and
    (Er = aeReadOnly) and (M.Issued = 1) and (not D.Failed));
  Check('запис: без дозволу й FLUSH відмовляє', (not WsmAhciFlush(D, Er)) and (Er = aeReadOnly));
  Check('запис: відмови лишили диск без змін', DiskSum(M) = Sum0);
  WsmAhciAllowWrite(D);
  Check('запис: сектор 9 ліг на диск', WsmAhciWriteSector(D, 9, Buf, Er) and SameBytes(M.Disk + 9 * 512, Buf));
  FillChar(Buf, SizeOf(Buf), 0);
  Check('запис: читається назад', WsmAhciReadSector(D, 9, Buf, Er) and SameBytes(M.Disk + 9 * 512, Buf) and
    (Buf[1] = 10));
  Check('запис: FLUSH проходить', WsmAhciFlush(D, Er) and (M.CmdsSeen[$EA] = 1));
  Check('запис: LBA за межею відхилено без команди', (not WsmAhciWriteSector(D, 64, Buf, Er)) and
    (Er = aeOutOfRange) and (M.CmdsSeen[$35] = 1));
  WsmAhciAsBlockDevice(D, Dev);
  Check('запис: блоковий пристрій дістав запис і flush', Assigned(Dev.WriteBlock) and Assigned(Dev.Flush) and
    Dev.WriteBlock(Dev.Context, 10, Buf) and Dev.Flush(Dev.Context) and SameBytes(M.Disk + 10 * 512, Buf));
  M.FailTfes := True;
  Check('запис: помилка диска зупиняє порт', (not WsmAhciWriteSector(D, 11, Buf, Er)) and
    (Er = aeTaskFile) and D.Failed and ((M.P[0].Cmd and $11) = 0));
  Check('запис: після збою більше не пише', (not WsmAhciWriteSector(D, 11, Buf, Er)) and (Er = aeNotOpen));
  Check('запис: жодних порушень моделі', (M.Violations = 0) and (M.Forbidden = 0));
  Acc;

  { ================= заборонені команди ================= }
  Check('жодна модель не бачила заборонених команд (лише EC, 25, 35 і EA)', TotalForbidden = 0);
  Check('жодна модель не бачила порушень', TotalViolations = 0);

  FreeMem(ArenaRaw);
  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures = 0 then
    WriteLn('WSM_AHCI_SELFTEST_OK')
  else
    Halt(1);
end.
