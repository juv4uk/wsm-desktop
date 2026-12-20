{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Сталий масив, оголошений через іменований тип: `const P: TPattern = (...)`.
  Саме ця форма стояла на заваді розбору ui/src/vy_frame.pas (39,26):
  парсер вважав список елементів лише за inline `array[..] of T`. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_constarray_named;

type
  TPattern = array[0..7] of Byte;

const
  PatA: TPattern = (1, 2, 3, 4, 5, 6, 7, 8);
  PatB: TPattern = (0, 0, 0, 0, 0, 0, 0, 0);

var
  I, Sum: LongInt;
begin
  Sum := 0;
  for I := 0 to 7 do
    Sum := Sum + PatA[I] + PatB[I];
  if Sum <> 36 then Halt(1);
  if PatA[0] <> 1 then Halt(2);
  if PatB[7] <> 0 then Halt(3);
  Halt(36);
end.
