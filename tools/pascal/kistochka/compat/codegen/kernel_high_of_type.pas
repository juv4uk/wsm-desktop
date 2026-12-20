{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_high_of_type;

{ High(T) і Low(T) для ТИПУ, а не масиву. Ядро так перевіряє
  переповнення: if Size > High(QWord) - Summary.OtherBytes then
  (wsm.memmap, рядок 101). }

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

var
  C: LongInt;
begin
  C := 0;
  if High(Byte) = 255 then
    C := C + 1;
  if Low(Byte) = 0 then
    C := C + 2;
  if High(LongInt) = 2147483647 then
    C := C + 4;
  if Low(LongInt) = -2147483648 then
    C := C + 8;
  { High(QWord) беззнакове: воно більше за нуль. }
  if High(QWord) > 0 then
    C := C + 16;
  if High(Word) = 65535 then
    C := C + 32;

  { Розмірні типи: SizeInt = Int64. Саме так ядро перевіряє межі
    (wsm.kheap: PtrUInt(High(SizeInt))). }
  if High(SizeInt) = High(Int64) then
    C := C + 64;

  Halt(C);
end.
