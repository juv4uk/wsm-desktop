{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Ширина подання сталих: mov r32, imm32 (5 байт╕в) для 0..2^32-1,
  mov r64, imm32 (7) для в╕д'╓мних, повний mov r64, imm64 (10) для
  решти. Перев╕ря╓мо саме меж╕, бо тут легко з╕псувати знак.
  Кожен крок зв╕ря╓ться з FPC тим самим кодом виходу. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_imm_width;

var
  Wide: Int64;
  Small: LongInt;

begin
  Wide := 0;
  if Wide <> 0 then Halt(1);

  Wide := 1;
  if Wide <> 1 then Halt(2);

  Small := -1;
  if Small <> -1 then Halt(3);

  Wide := 2147483647;
  if Wide <> 2147483647 then Halt(4);

  Wide := 2147483648;
  if Wide <> 2147483648 then Halt(5);

  Wide := 5000000000;
  if Wide <> 5000000000 then Halt(6);

  Small := -2147483648;
  if Small <> -2147483648 then Halt(7);

  Wide := 255;
  if Wide <> 255 then Halt(8);

  Halt(0);
end.
