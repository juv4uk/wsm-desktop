{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Індекс від приведення-вказівника: `PChar(S)[I]`, `PByte(PChar(S))[I]`,
  `PByte(@B[0])[I]`. Приведення дає значення вказівника, а не адресу слота
  змінної, тож Кісточка кладе його в тимчасовий слот і далі індексує як
  звичайний вказівник: нижня межа 0, крок - розмір цілі. Перевіряємо
  читання, запис і приймач `Move` - саме так `kistochka_kernel_report.pas`
  пише в `PChar(Result)[Total]`. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_pchar_cast_index;
var
  S: AnsiString;
  B: array[0..7] of Byte;
  I: LongInt;
begin
  S := '';
  SetLength(S, 8);
  for I := 0 to 7 do
    B[I] := Ord('a') + I;
  Move(B[0], PChar(S)[0], 8);
  WriteLn(S);
  WriteLn(PChar(S)[1], PChar(S)[7]);
  PChar(S)[0] := 'Z';
  PByte(PChar(S))[7] := Ord('!');
  WriteLn(S);
  WriteLn(Ord(PByte(PChar(S))[2]));
  PChar(S)[0] := 'Q';
  WriteLn(S);
  PByte(@B[0])[0] := Ord('M');
  WriteLn(Chr(B[0]));
end.
