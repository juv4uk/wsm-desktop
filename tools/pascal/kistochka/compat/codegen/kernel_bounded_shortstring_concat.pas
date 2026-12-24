{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Дописування в обмежений ShortString у циклі: `ErrorText: string[95]`,
  96 ітерацій `ErrorText := ErrorText + 'x'` - довжина спиняється на 95, як у
  FPC. Доти це був frontend-only fixture (parse_bounded_shortstring): backend
  відмовляв на `+`, бо конкатенації в підмножині не було. Тепер вона є, тож
  фікстура перевіряє вже образ, а не відмову. }
program kernel_bounded_shortstring_concat;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

type
  TErrorText = string[95];

var
  ErrorText: TErrorText;
  I: LongInt;

begin
  ErrorText := '';
  for I := 1 to 96 do
    ErrorText := ErrorText + 'x';
  if Length(ErrorText) <> 95 then Halt(1);
end.