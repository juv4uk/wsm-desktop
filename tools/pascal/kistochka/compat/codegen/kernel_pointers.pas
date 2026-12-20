{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}
program kernel_pointers;
type
  PQ = ^QWord;
var
  Mark: Pointer; export name '_stack_top';
  Cell: QWord;
  Raw: Pointer = nil;

procedure Two(var A: LongInt; var B: QWord);
begin
  A := 6;
  B := 14;
end;

function Addr(P: Pointer): Pointer;
begin
  Addr := P;
end;

var
  X: LongInt;
  Y: QWord;
  Q: PQ;
begin
  Two(X, Y);
  if (X <> 6) or (Y <> 14) then Halt(1);
  Cell := 9;
  Mark := @Cell;
  Q := PQ(Mark);
  if Q^ <> 9 then Halt(2);
  if Raw <> nil then Halt(3);
  Raw := Addr(@Cell);
  if PQ(Raw)^ <> 9 then Halt(4);
  Q := Raw;
  Raw := Q;
  if Raw = nil then Halt(5);
  Halt(40);
end.
