{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Move збер╕га╓ memmove-семантику: перекривн╕ д╕лянки коп╕юються в
  безпечному напрямку. Зсув л╕воруч (приймач вище джерела) вперед з╕псував
  би ще не прочитан╕ байти, тож оч╕куваний код виходу в╕др╕зня╓ правильну
  реал╕зац╕ю в╕д на╖вно╖. }
program kernel_move_overlap;

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

var
  Buf: array[0..7] of Byte;
  I, Sum: LongInt;

begin
  for I := 0 to 7 do
    Buf[I] := Byte(I + 1);

  { Зсув л╕воруч на один: джерело [0..5], приймач [1..6], д╕лянки
    перекриваються, приймач вище джерела. }
  Move(Buf[0], Buf[1], 6);

  Sum := 0;
  for I := 0 to 7 do
    Sum := Sum + Buf[I];
  { Правильно: 1,1,2,3,4,5,6,8 -> 30. На╖вне коп╕ювання вперед дало б 15. }
  if Sum <> 30 then
    Halt(1);

  { Зсув праворуч на один: приймач нижче джерела, безпечний ╕ вперед. }
  Move(Buf[1], Buf[0], 7);
  Sum := 0;
  for I := 0 to 7 do
    Sum := Sum + Buf[I];
  { П╕сля попереднього кроку 1,1,2,3,4,5,6,8; зсув да╓ 1,2,3,4,5,6,8,8 -> 37. }
  if Sum <> 37 then
    Halt(2);

  Halt(0)
end.
