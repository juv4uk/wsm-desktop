{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Differential fixture: packed arrays and records accepted by ObjFPC. }
program packed_types;

{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}{$J-}

type
  TRegisters = packed array[0..3] of LongWord;
  TGate = packed record
    Selector: Word;
    Offset: QWord;
  end;

var
  Registers: TRegisters;
  Gate: TGate;

begin
  Registers[0] := $11223344;
  Registers[3] := $55667788;
  Gate.Selector := $28;
  Gate.Offset := $123456789ABCDEF0;

  if (Registers[0] <> $11223344) or (Registers[3] <> $55667788) then
    Halt(1);
  if (Gate.Selector <> $28) or (Gate.Offset <> $123456789ABCDEF0) then
    Halt(2);
end.
