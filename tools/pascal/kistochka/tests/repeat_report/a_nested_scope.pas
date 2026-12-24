{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перший файл пари для tests/report_repeat.sh. Він лише кладе в таблицю
  підпрограм запис рівня 1: слот 0 - Outer, слот 1 - вкладена Inner.
  Числа навмисні: b_forward_above.pas читає слот 1 раніше, ніж його
  заповнить прохід тіл. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}{$J-}
program a_nested_scope;

procedure Outer(N: LongInt);
  procedure Inner(X: LongInt);
  begin
    if X <> 1 then Halt(1);
  end;
begin
  Inner(N);
end;

begin
  Outer(1);
  Halt(40);
end.
