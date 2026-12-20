{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ FillChar(P^, Count, Value) - заповнення пам'яті через вказівник.
  Ядро вживає саме цю форму: FillChar(Block^, SizeOf(Block^), 0)
  (wsm.kheap, рядок 164). Байт мусить піти в ЦІЛЬ, на яку вказує
  вказівник, а не в саму змінну-вказівник: інакше FillChar затирає
  вказівник і не заповнює нічого.
  Ptr оголошено ОСТАННІМ навмисно: на зламаному кодогенераторі
  FillChar пише в саму змінну Ptr, і 8 байтів не зачіпають сусідів,
  тож перша ж перевірка дає чистий код виходу 1.
  Кожен крок звіряється з FPC тим самим кодом виходу. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_fillchar_through_ptr;

var
  Buf: array[0..15] of Byte;
  Start: PtrUInt;
  Ptr: PByte;

begin
  { увесь буфер через вказівник }
  Buf[0] := 1;
  Buf[7] := 2;
  Buf[12] := 4;
  Start := PtrUInt(@Buf[0]);
  Ptr := PByte(Start);
  FillChar(Ptr^, 8, 3);
  { Вказівник мусить лишитися собою: якщо байт пішов у змінну Ptr,
    це видно вже тут, а буфер лишається незміненим. }
  if PtrUInt(Ptr) <> Start then
    Halt(1);
  if Buf[0] <> 3 then
    Halt(2);
  if Buf[7] <> 3 then
    Halt(3);

  { вказівник зі зсувом: пише з середини, сусідні байти не чіпає }
  Ptr := PByte(Start + 8);
  FillChar(Ptr^, 4, 9);
  if PtrUInt(Ptr) <> Start + 8 then
    Halt(4);
  if Buf[8] <> 9 then
    Halt(5);
  if Buf[11] <> 9 then
    Halt(6);
  if Buf[7] <> 3 then
    Halt(7);
  if Buf[12] <> 4 then
    Halt(8);

  { нуль байтів через вказівник - нічого не робить }
  FillChar(Ptr^, 0, 5);
  if PtrUInt(Ptr) <> Start + 8 then
    Halt(9);
  if Buf[8] <> 9 then
    Halt(10);
end.
