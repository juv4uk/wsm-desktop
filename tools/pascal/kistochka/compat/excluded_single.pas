{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Valid ObjFPC, intentionally outside the Kistochka subset: дійсні числа.
  Кісточка розбирає джерело, а генератор коду відмовляє - так само, як раніше
  з AnsiString, поки той не став підмножиною (див. kernel_ansistring_literal).
  Дійсні числа лишаються поза нею: у підмножині немає ні регістрів SSE, ні
  формату IEEE. }
program excluded_single;

{$mode fpc}{$CODEPAGE UTF8}

var
  Ratio: Single;

begin
  Ratio := 0;
end.
