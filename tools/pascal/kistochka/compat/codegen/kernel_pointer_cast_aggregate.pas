{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Приведення масиву до вказівника: PByte(Buf)^, PChar(Arr)^. Скалярного
  значення в масиву немає, тож Expression відмовляв «типи не збігаються», хоч
  FPC це приведення приймає: у rax лягає адреса змінної - те саме, що
  PByte(@Buf[0]). Перевіряємо читання, запис, приймач і джерело Move та
  PChar над масивом символів.

  Запис сюди не входить навмисно: у FPC PByte(Rec) перечитує байти запису як
  значення вказівника (перевірено - падає з runtime error 216), а не дає
  адресу, тож Кісточка на ньому відмовляє. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_pointer_cast_aggregate;
var
  Buf, Dst: array[0..7] of Byte;
  Chars: array[0..3] of Char;
  I: LongInt;
begin
  for I := 0 to 7 do
  begin
    Buf[I] := Ord('a') + I;
    Dst[I] := 0;
  end;
  PByte(Buf)^ := Ord('Z');
  WriteLn(Buf[0], ' ', Chr(Buf[0]));
  WriteLn(PByte(Buf)^, ' ', Buf[7]);

  Move(PByte(Buf)^, PByte(Dst)^, 3);
  WriteLn(Chr(Dst[0]), Chr(Dst[1]), Chr(Dst[2]), ' ', Dst[3]);

  Chars[0] := 'w';
  Chars[1] := 'x';
  Chars[2] := 'y';
  Chars[3] := 'z';
  PChar(Chars)^ := 'Q';
  WriteLn(Chars[0], ' ', Chars[1], ' ', PChar(Chars)^);

  PByte(Dst)^ := 65;
  WriteLn(Dst[0], ' ', Dst[1]);
end.
