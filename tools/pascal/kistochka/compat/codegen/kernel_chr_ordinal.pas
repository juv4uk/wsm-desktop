{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Chr приймає будь-який порядковий аргумент, як FPC, і бере молодший
  байт: QWord, LongWord, Boolean, Char і від'ємний Int64. Стіна була в
  kernel/wsm_hwinfo.pas:74: `Chr(Ord('0') + V mod 10)` з V: QWord давав
  ceTypeMismatch, бо гілка chr приймала лише знакове ціле. }
program kernel_chr_ordinal;

{$mode fpc}{$CODEPAGE UTF8}

var
  Q: QWord;
  W: LongWord;
  B: Boolean;
  C: Char;
  I: Int64;

begin
  Q := 300;
  W := 7;
  B := True;
  C := 'a';
  I := -1;
  if Ord(Chr(Q)) <> 44 then Halt(1);
  if Ord(Chr(W)) <> 7 then Halt(2);
  if Ord(Chr(B)) <> 1 then Halt(3);
  if Ord(Chr(C)) <> 97 then Halt(4);
  if Ord(Chr(I)) <> 255 then Halt(5);
  WriteLn('ok');
end.
