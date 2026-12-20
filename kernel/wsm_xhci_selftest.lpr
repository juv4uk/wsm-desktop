{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самотест xHCI capability inventory.
  Модель MMIO не ма╓ операц╕й запису: перев╕ря╓мо лише читання CAP space.
}
{$mode objfpc}{$H-}{$J-}{$Q-}{$R-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
program wsm_xhci_selftest;

uses
  wsm_xhci;

const
  Base = QWord($FEC00000);
  MapBytes = QWord($1000);

type
  PModel = ^TModel;
  TModel = record
    Regs: array[0..6] of LongWord;
    Reads: LongInt;
    Fences: LongInt;
    FailAt: LongInt;
    BadWidth: Boolean;
  end;

var
  M: TModel;
  Checks: LongInt;
  Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

function MmioRead(Context: Pointer; Physical: QWord; Width: Byte;
  out Value: LongWord): Boolean; cdecl;
var
  Model: ^TModel;
  Offset, Index: QWord;
begin
  Model := Context;
  Value := 0;
  Result := False;
  if Width <> 4 then
  begin
    Model^.BadWidth := True;
    Exit;
  end;
  if (Physical < Base) or (Physical >= Base + MapBytes) then
    Exit;
  Offset := Physical - Base;
  if (Offset and 3) <> 0 then
    Exit;
  Index := Offset div 4;
  if Index > High(Model^.Regs) then
    Exit;
  if Model^.Reads = Model^.FailAt then
    Exit;
  Value := Model^.Regs[Index];
  Inc(Model^.Reads);
  Result := True;
end;

procedure Fence(Context: Pointer);
begin
  Inc(PModel(Context)^.Fences);
end;

function MakeEnv: TXhciEnv;
begin
  Result.Context := @M;
  Result.MmioRead := @MmioRead;
  Result.Fence := @Fence;
end;

procedure NewModel;
begin
  FillChar(M, SizeOf(M), 0);
  M.FailAt := -1;
  M.Regs[0] := ($0100 shl 16) or $20; { xHCI 1.0, CAPLENGTH=0x20 }
  M.Regs[1] := (4 shl 24) or (8 shl 8) or 8; { 4 ports, 8 intrs, 8 slots }
  M.Regs[2] := $00000200;
  M.Regs[3] := $00000010;
  M.Regs[4] := $00000005; { 64-bit addressing and 64-byte contexts }
  M.Regs[5] := $00002000;
  M.Regs[6] := $00001000;
end;

procedure ValidInventory;
var
  Env: TXhciEnv;
  C: TXhciController;
  E: TXhciError;
  Ok: Boolean;
begin
  NewModel;
  Env := MakeEnv;
  Ok := WsmXhciInventory(C, Env, Base, MapBytes, E);
  Check('вал╕дний xHCI capability block прийнято', Ok and (E = xeNone));
  Check('верс╕я та довжина CAP прочитан╕', (C.Version = $0100) and
    (C.CapLength = $20));
  Check('ресурси декодовано без втрати пол╕в', (C.MaxSlots = 8) and
    (C.MaxInterrupters = 8) and (C.MaxPorts = 4));
  Check('64-bit address ╕ context size декодовано', C.Address64 and C.ContextSize64);
  Check('doorbell/runtime offsets збережено', (C.Dboff = $2000) and
    (C.Rtsoff = $1000));
  Check('р╕вно с╕м MMIO читань ╕ один fence', (M.Reads = 7) and (M.Fences = 1));
  Check('MMIO чита╓ться лише 32-б╕тними словами', not M.BadWidth);
  Check('результат позначено inventoried', C.Inventoried);
end;

procedure InvalidArguments;
var
  Env: TXhciEnv;
  Empty: TXhciEnv;
  C: TXhciController;
  E: TXhciError;
  Ok: Boolean;
begin
  NewModel;
  Env := MakeEnv;
  Ok := WsmXhciInventory(C, Env, 0, MapBytes, E);
  Check('нульова BAR база в╕дхиля╓ться', (not Ok) and (E = xeBadArgument) and
    (M.Reads = 0));

  NewModel;
  Env := MakeEnv;
  Ok := WsmXhciInventory(C, Env, Base + 2, MapBytes, E);
  Check('невир╕вняна BAR база в╕дхиля╓ться', (not Ok) and (E = xeBadArgument) and
    (M.Reads = 0));

  NewModel;
  Env := MakeEnv;
  Ok := WsmXhciInventory(C, Env, Base, WSM_XHCI_CAP_BYTES - 1, E);
  Check('обр╕зане MMIO-в╕кно в╕дхиля╓ться', (not Ok) and (E = xeBadArgument) and
    (M.Reads = 0));

  FillChar(Empty, SizeOf(Empty), 0);
  Ok := WsmXhciInventory(C, Empty, Base, MapBytes, E);
  Check('в╕дсутн╕й MMIO callback в╕дхиля╓ться', (not Ok) and (E = xeBadArgument));
end;

procedure InvalidRegisters;
var
  Env: TXhciEnv;
  C: TXhciController;
  E: TXhciError;
  Ok: Boolean;
begin
  NewModel;
  M.Regs[0] := 0;
  Env := MakeEnv;
  Ok := WsmXhciInventory(C, Env, Base, MapBytes, E);
  Check('нульовий capability register означа╓ не-контролер',
    (not Ok) and (E = xeNotController));

  NewModel;
  M.Regs[0] := $01000010;
  Env := MakeEnv;
  Ok := WsmXhciInventory(C, Env, Base, MapBytes, E);
  Check('CAPLENGTH менший за capability block в╕дхиля╓ться',
    (not Ok) and (E = xeBadCapabilityLength));

  NewModel;
  M.Regs[0] := $01000022;
  Env := MakeEnv;
  Ok := WsmXhciInventory(C, Env, Base, MapBytes, E);
  Check('невир╕вняний CAPLENGTH в╕дхиля╓ться',
    (not Ok) and (E = xeBadCapabilityLength));

  NewModel;
  M.Regs[0] := $00000020;
  Env := MakeEnv;
  Ok := WsmXhciInventory(C, Env, Base, MapBytes, E);
  Check('нульова верс╕я xHCI в╕дхиля╓ться', (not Ok) and (E = xeBadVersion));

  NewModel;
  M.Regs[1] := 0;
  Env := MakeEnv;
  Ok := WsmXhciInventory(C, Env, Base, MapBytes, E);
  Check('контролер без слот╕в/переривань/порт╕в в╕дхиля╓ться',
    (not Ok) and (E = xeNoResources));

  NewModel;
  M.Regs[5] := $00002001;
  Env := MakeEnv;
  Ok := WsmXhciInventory(C, Env, Base, MapBytes, E);
  Check('невир╕вняний DBOFF в╕дхиля╓ться', (not Ok) and
    (E = xeBadDoorbellOffset));

  NewModel;
  M.Regs[6] := $00001001;
  Env := MakeEnv;
  Ok := WsmXhciInventory(C, Env, Base, MapBytes, E);
  Check('невир╕вняний RTSOFF в╕дхиля╓ться', (not Ok) and
    (E = xeBadRuntimeOffset));

  NewModel;
  M.FailAt := 3;
  Env := MakeEnv;
  Ok := WsmXhciInventory(C, Env, Base, MapBytes, E);
  Check('помилка MMIO читання не маску╓ться', (not Ok) and (E = xeMmio));
end;

begin
  Checks := 0;
  Failures := 0;
  ValidInventory;
  InvalidArguments;
  InvalidRegisters;
  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('WSM_XHCI_SELFTEST_OK');
end.
