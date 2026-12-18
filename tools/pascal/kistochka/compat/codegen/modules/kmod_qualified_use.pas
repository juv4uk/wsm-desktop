{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{$mode objfpc}{$H-}
{ Програма бачить глобальну змінну модуля, яку той сам змінює через
  кваліфіковане ім'я `unit.Var`, і дає той самий код виходу, що FPC: 42. }
program kmod_qualified_use;

uses kmod_qualified_global;

begin
  Total := 40;
  Bump(2);
  if Total <> 42 then
    Halt(1);
  Halt(42);
end.
