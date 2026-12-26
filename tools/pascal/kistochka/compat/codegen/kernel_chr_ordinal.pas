{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Chr приймає знакове й беззнакове ціле, як FPC, і бере молодший байт:
  QWord, LongWord, Byte і від'ємний Int64. Стіна була в
  kernel/wsm_hwinfo.pas:74: `Chr(Ord('0') + V mod 10)` з V: QWord давав
  ceTypeMismatch, бо гілка chr приймала лише знакове ціле. }
program kernel_chr_ordinal;

{$mode fpc}{$CODEPAGE UTF8}

var
  Q: QWord;
  W: LongWord;
  B: Byte;
  I: Int64;

begin
  Q := 300;
  W := 7;
  B := 65;
  I := -1;
  if Ord(Chr(Q)) <> 44 then Halt(1);
  if Ord(Chr(W)) <> 7 then Halt(2);
  if Ord(Chr(B)) <> 65 then Halt(3);
  if Ord(Chr(I)) <> 255 then Halt(4);
  WriteLn('ok');
end.
