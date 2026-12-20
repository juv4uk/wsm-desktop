{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ FillChar(P^, Count, Value) - заповнення пам'ят╕ через вказ╕вник.
  Ядро вжива╓ саме цю форму: FillChar(Block^, SizeOf(Block^), 0)
  (wsm.kheap, рядок 164). Байт мусить п╕ти в Ц╤ЛЬ, на яку вказу╓
  вказ╕вник, а не в саму зм╕нну-вказ╕вник: ╕накше FillChar затира╓
  вказ╕вник ╕ не заповню╓ н╕чого.
  Ptr оголошено ОСТАНН╤М навмисно: на зламаному кодогенератор╕
  FillChar пише в саму зм╕нну Ptr, ╕ 8 байт╕в не зач╕пають сус╕д╕в,
  тож перша ж перев╕рка да╓ чистий код виходу 1.
  Кожен крок зв╕ря╓ться з FPC тим самим кодом виходу. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_fillchar_through_ptr;

var
  Buf: array[0..15] of Byte;
  Start: PtrUInt;
  Ptr: PByte;

begin
  { увесь буфер через вказ╕вник }
  Buf[0] := 1;
  Buf[7] := 2;
  Buf[12] := 4;
  Start := PtrUInt(@Buf[0]);
  Ptr := PByte(Start);
  FillChar(Ptr^, 8, 3);
  { Вказ╕вник мусить лишитися собою: якщо байт п╕шов у зм╕нну Ptr,
    це видно вже тут, а буфер лиша╓ться незм╕неним. }
  if PtrUInt(Ptr) <> Start then
    Halt(1);
  if Buf[0] <> 3 then
    Halt(2);
  if Buf[7] <> 3 then
    Halt(3);

  { вказ╕вник з╕ зсувом: пише з середини, сус╕дн╕ байти не ч╕па╓ }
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

  { нуль байт╕в через вказ╕вник - н╕чого не робить }
  FillChar(Ptr^, 0, 5);
  if PtrUInt(Ptr) <> Start + 8 then
    Halt(9);
  if Buf[8] <> 9 then
    Halt(10);
end.
