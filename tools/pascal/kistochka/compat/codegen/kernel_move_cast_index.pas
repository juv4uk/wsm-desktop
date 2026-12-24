{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Приведення як основа індексу: PChar(S)[I] і PByte(@Buf[0])[I]. Доти це був
  десигнатор-відмова: Designator умів лише ім'я, поле, індекс змінної й
  розіменування, а akCallExpression приведення не приймав - саме на цьому
  падав kistochka_kernel_report.pas рядок 170:
  `Move(Buf[0], PChar(Result)[Total], Got)`.

  Приведення дає вже значення вказівника (не адресу слота), тож перший
  індекс рахується від нього, а не через повторне читання вказівника з
  пам'яті. Перевіряємо читання, запис, приймач і джерело Move, накопичений
  зсув (як у звіті), PByte від адреси елемента й індекс із змінної.
  PByte(Buf) без @ лишається стіною: приведення масиву до вказівника -
  це окрема межа PointerCast (ecA не приймається). }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_move_cast_index;
var
  S: AnsiString;
  Buf: array[0..7] of Byte;
  Total, Got, I: LongInt;
begin
  S := 'abcdef';
  SetLength(S, 10);
  PChar(S)[6] := 'g';
  PChar(S)[7] := 'h';
  PChar(S)[8] := 'i';
  PChar(S)[9] := 'j';
  WriteLn(S);
  WriteLn(PChar(S)[1], PChar(S)[6], PChar(S)[9]);

  PChar(S)[3] := 'X';
  PChar(S)[0] := 'A';
  WriteLn(S);

  for I := 0 to 7 do
    Buf[I] := Ord('a') + I;
  Total := 0;
  Got := 2;
  Move(Buf[0], PChar(S)[Total], Got);
  Inc(Total, Got);
  Move(Buf[2], PChar(S)[Total], Got);
  Inc(Total, Got);
  WriteLn(S, ' ', Total);

  Move(PChar(S)[1], Buf[0], 3);
  WriteLn(Chr(Buf[0]), Chr(Buf[1]), Chr(Buf[2]));

  PByte(@Buf[0])[1] := Ord('Z');
  WriteLn(Buf[1], ' ', Chr(Buf[1]));
  WriteLn(PByte(@Buf[0])[0], ' ', PByte(@Buf[0])[1], ' ', PByte(@Buf[0])[2]);

  I := 4;
  PChar(S)[I] := 'Q';
  WriteLn(S);
  WriteLn(PChar(S)[I]);
end.
