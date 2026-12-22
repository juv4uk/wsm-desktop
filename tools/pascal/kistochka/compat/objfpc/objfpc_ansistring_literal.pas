{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ AnsiString у режимі ObjFPC: керований рядок більше не поза підмножинною.
  Ім'я `AnsiString` тут означає той самий тип, що `string` під директивою H+
  у FPC mode, тож фікстура тримає саме objfpc-бік: присвоєння літерала,
  Length, WriteLn, читання байта й порівняння. Розкладку сталої (заголовок
  із довжиною) звіряє FPC: програма мусить дати той самий stdout і код
  виходу під обома компіляторами. }
{$mode objfpc}{$H-}{$CODEPAGE UTF8}
program objfpc_ansistring_literal;
var
  TextValue: AnsiString;
begin
  TextValue := 'managed';
  WriteLn('[', TextValue, ']', Length(TextValue));
  WriteLn(TextValue[1], TextValue[7]);
  if TextValue = 'managed' then WriteLn('eq');
  Halt(Ord(Length(TextValue) = 7));
end.
