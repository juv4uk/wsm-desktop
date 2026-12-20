{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ FillChar(X, Count, Value) - вбудована процедура заповнення пам'ят╕.
  Ядро вжива╓ ╖╖ при ╕н╕ц╕ал╕зац╕╖ структур (wsm.kheap, рядок 164).
  rep stosb: rdi - адреса, rcx - л╕чильник, al - значення.
  Кожен крок зв╕ря╓ться з FPC тим самим кодом виходу. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_fillchar;

var
  Buf: array[0..7] of Byte;
  Wide: array[0..31] of Byte;
  Code: LongInt;

begin
  Code := 0;

  { увесь масив }
  Buf[0] := 1;
  Buf[7] := 2;
  FillChar(Buf, 8, 7);
  if Buf[0] <> 7 then Code := Code + 1;
  if Buf[7] <> 7 then Code := Code + 2;
  if Buf[4] <> 7 then Code := Code + 4;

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

  { нуль байт╕в - н╕чого не робить }
  FillChar(Buf, 0, 5);
  if Buf[0] <> 0 then Code := Code + 256;

  Halt(Code);
end.
