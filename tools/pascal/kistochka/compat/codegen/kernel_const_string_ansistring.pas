{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Нетипізована стала-рядок у режимі H+ - це AnsiString, як у FPC:
  `const Greeting = 'hello'` можна присвоїти в AnsiString, порівняти з нею й
  дописати. Доти Кісточка оголошувала таку сталу ShortString-ом і відмовляла
  ceTypeMismatch на `S := Greeting`. У режимі без H+ вона лишається
  ShortString-ом, як і була. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_const_string_ansistring;
const
  Greeting = 'hello';
  Empty = '';
var
  S: AnsiString;
begin
  S := Greeting;
  WriteLn('[', S, '] ', Length(S));
  WriteLn(Greeting);
  if S = Greeting then
    WriteLn('same');
  S := S + Greeting;
  WriteLn('[', S, '] ', Length(S));
  WriteLn(Length(Greeting), ' ', Length(Empty));
  S := Empty;
  WriteLn('[', S, '] ', Length(S));
end.
