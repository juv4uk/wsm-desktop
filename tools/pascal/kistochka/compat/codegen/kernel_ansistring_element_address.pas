{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Адреса елемента AnsiString: `@Name[1]` для `const Name: AnsiString` і
  `@S[1]` для змінної.

  Стіна: `kernel/src/wsm.kernel_komora.pas:433` передає в `KmPutFile` ім'я
  файла як `@Name[1]` (`Name` - `const`-параметр AnsiString). Кісточка
  відмовляла `ceTypeMismatch`, бо `@` вимагав права запису, а елемент
  AnsiString його не має (запис у байти рядка лишається відмовою -
  refuse_ansistring_index_write). Через це не кодогенерувалися
  `wsm.kernel_komora.pas` і `wsm.kernel_virtio.pas`.

  Чому це справжня адреса й для `const`-параметра: AnsiString FPC передає
  покажчиком на дані, а не копією значення (на відміну від `const`-скаляра
  з refuse_write_const_param_elem), тож `@Name[1]` указує на ті самі байти
  викликача. Перевіряється:

  - читання через `@Name[1]` для `const`-параметра дає ті самі байти, що в FPC;
  - адреса рахується від елемента: `@Name[2]` і `@S[2]` зсунуті на один байт;
  - те саме для локальної змінної AnsiString.

  Межі, що лишилися відмовою: запис у байт AnsiString (`S[1] := 'x'`) і
  `@` const-скаляра. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_ansistring_element_address;

function FirstByte(Data: PByte): Byte;
begin
  FirstByte := Data[0];
end;

function SumBytes(Data: PByte; Count: LongInt): LongWord;
var
  I: LongInt;
begin
  SumBytes := 0;
  for I := 0 to Count - 1 do
    SumBytes := SumBytes + Data[I];
end;

procedure ShowConst(const Name: AnsiString);
var
  P: PByte;
begin
  P := @Name[1];
  WriteLn('first=', P[0]);
  P := @Name[2];
  WriteLn('second=', P[0]);
  WriteLn('sum=', SumBytes(@Name[1], Length(Name)));
  WriteLn('third=', FirstByte(@Name[3]));
end;

var
  S: AnsiString;
  Q: PByte;
begin
  ShowConst('ABCD');
  S := 'wxyz';
  Q := @S[1];
  WriteLn('local=', Q[0], ' ', Q[3]);
  Q := @S[2];
  WriteLn('offset=', Q[0]);
  WriteLn('sum=', SumBytes(@S[1], Length(S)));
end.
