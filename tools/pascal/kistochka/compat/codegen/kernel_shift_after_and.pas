{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Зсув після побітового and: (Bus and $FF) shl 16, як у wsm.pci. Лівий
  операнд - вузол and без власного TypeId, тож Кісточка бере розрядність
  і знаковість із класу виразу, як FPC бере їх із типу операнда. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_shift_after_and;
var
  Bus, Dev, Address, Low, High: LongWord;
  Mask, Small: Byte;
  Word16: Word;
begin
  Bus := $1FF;
  Dev := 5;
  Address := ((Bus and $FF) shl 16) or ((Dev and $1F) shl 11);
  if Address <> $FF2800 then Halt(1);
  Low := (Address and $FFFF) shr 8;
  if Low <> $28 then Halt(2);
  High := (Address and $FF0000) shr 16;
  if High <> $FF then Halt(3);
  Mask := $F0;
  Small := (Mask and $F0) shl 1;
  if Small <> $E0 then Halt(4);
  Word16 := $1234;
  Word16 := (Word16 and $FF00) shr 8;
  if Word16 <> $12 then Halt(5);
  Halt(40);
end.
