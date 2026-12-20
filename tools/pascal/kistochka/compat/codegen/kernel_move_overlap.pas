{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Move зберігає memmove-семантику: перекривні ділянки копіюються в
  безпечному напрямку. Зсув ліворуч (приймач вище джерела) вперед зіпсував
  би ще не прочитані байти, тож очікуваний код виходу відрізняє правильну
  реалізацію від наївної. }
program kernel_move_overlap;

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

var
  Buf: array[0..7] of Byte;
  I, Sum: LongInt;

begin
  for I := 0 to 7 do
    Buf[I] := Byte(I + 1);

  { Зсув ліворуч на один: джерело [0..5], приймач [1..6], ділянки
    перекриваються, приймач вище джерела. }
  Move(Buf[0], Buf[1], 6);

  Sum := 0;
  for I := 0 to 7 do
    Sum := Sum + Buf[I];
  { Правильно: 1,1,2,3,4,5,6,8 -> 30. Наївне копіювання вперед дало б 15. }
  if Sum <> 30 then
    Halt(1);

  { Зсув праворуч на один: приймач нижче джерела, безпечний і вперед. }
  Move(Buf[1], Buf[0], 7);
  Sum := 0;
  for I := 0 to 7 do
    Sum := Sum + Buf[I];
  { Після попереднього кроку 1,1,2,3,4,5,6,8; зсув дає 1,2,3,4,5,6,8,8 -> 37. }
  if Sum <> 37 then
    Halt(2);

  Halt(0)
end.
