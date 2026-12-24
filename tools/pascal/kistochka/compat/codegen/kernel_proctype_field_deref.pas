{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виклик процедурного поля через вказівник: `P^.F(...)`.

  Ядро кличе колбеки запису саме так: `C^.WritePort32(...)`,
  `C^.EnterCritical(...)` у wsm_pci_mech1, `D.Platform.Fence(...)` у
  wsm_virtio_blk. Основа поля - десигнатор (тут `P^`), а не голе ім'я:
  раніше такі виклики падали ceUnknownName. Код виходу 20 - 21*2. }
program kernel_proctype_field_deref;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

type
  TNotify = function(Context: Pointer; Value: LongInt): LongInt; cdecl;
  TRec = record
    F: TNotify;
  end;

var
  R: TRec;
  P: ^TRec;
  N: LongInt;

function Twice(Context: Pointer; Value: LongInt): LongInt; cdecl;
begin
  Twice := Value * 2;
end;

begin
  R.F := @Twice;
  P := @R;
  N := P^.F(nil, 21);
  if N = 42 then
    Halt(20)
  else
    Halt(21);
end.
