{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program procvar_const_record;

{ const-запис, отриманий параметром, передається далі через процедурну
  змінну. Так читає конфігурацію PCI wsm_virtio_pci. }

{$mode objfpc}{$CODEPAGE UTF8}{$H-}{$J-}

type
  TBdf = record Bus, Device, Func: Byte; end;
  TRead = function(const Bdf: TBdf; out Value: LongInt): Boolean; cdecl;

function ReadBus(const Bdf: TBdf; out Value: LongInt): Boolean; cdecl;
begin
  Value := Bdf.Bus + Bdf.Func;
  ReadBus := True;
end;

function Forwarded(Read: TRead; const Bdf: TBdf): LongInt;
var
  Value: LongInt;
begin
  if not Read(Bdf, Value) then Exit(1);
  Forwarded := Value;
end;

var
  Bdf: TBdf;

begin
  Bdf.Bus := 30;
  Bdf.Device := 0;
  Bdf.Func := 7;
  Halt(Forwarded(@ReadBus, Bdf));
end.
