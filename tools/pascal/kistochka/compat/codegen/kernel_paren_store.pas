{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$CODEPAGE UTF8}
program kernel_paren_store;
{ (P + O)^ := V, як у драйверах ядра. }
var
  B: array[0..7] of Byte;
  P: PByte;
  O: LongWord;
begin
  P := @B[0];
  O := 3;
  (P + O)^ := 30;
  (P + O + 1)^ := Byte((P + O)^ + 5);
  (P)^ := 2;
  Halt(B[3] + B[4] + B[0]);
end.
