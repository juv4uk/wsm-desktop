{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ FillChar(X, Count, Value) — вбудована процедура заповнення пам'яті.
  Ядро вживає її при ініціалізації структур (wsm.kheap, рядок 164):
  FillChar(BlockMap^, SizeInt(BlockMapBytes), 0).
  rep stosb: rdi — адреса, rcx — лічильник, al — значення.
  Halt бере молодші 8 бітів, тому код виходу менший за 256.
  Кожен крок звіряється з FPC тим самим кодом виходу. }
{$mode objfpc}{$H-}
program kernel_fillchar;

var
  Buf: array[0..7] of Byte;
  Wide: array[0..31] of Byte;
  Ptr: PByte;
  Code: LongInt;

begin
  Code := 0;

  { увесь масив }
  Buf[0] := 1;
  Buf[7] := 2;
  FillChar(Buf, 8, 7);
  if Buf[0] <> 7 then Code := Code + 1;
  if Buf[4] <> 7 then Code := Code + 2;
  if Buf[7] <> 7 then Code := Code + 4;

  { лише частина }
  FillChar(Buf, 4, 0);
  if Buf[0] <> 0 then Code := Code + 8;
  if Buf[3] <> 0 then Code := Code + 16;
  if Buf[4] <> 7 then Code := Code + 32;

  { великий масив }
  Wide[0] := 1;
  Wide[31] := 2;
  FillChar(Wide, 32, 9);
  if Wide[0] <> 9 then Code := Code + 64;
  if Wide[31] <> 9 then Code := Code + 128;

  { через вказівник — саме так робить ядро }
  Ptr := @Buf[0];
  FillChar(Ptr^, 8, 3);
  if Buf[0] <> 3 then Code := Code + 1;
  if Buf[7] <> 3 then Code := Code + 2;
  if Ptr <> @Buf[0] then Code := Code + 4;

  Halt(Code);
end.
