{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вбудовані Write і WriteLn пишуть у stdout той самий текст, що FPC:
  рядок - своїми байтами, ShortString - довжиною з байта [0], ціле -
  десятковим зі знаком, Char - одним байтом. tests/codegen.sh звіряє і
  код виходу, і сам вивід. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_write_stdout;

var
  Name: ShortString;
  Count, Index, Step: LongInt;
  Letter: Char;

begin
  Name := 'kistochka';
  Count := -42;
  Step := 7;
  Letter := 'Z';
  Write('name=', Name, ' count=', Count, ' letter=', Letter);
  WriteLn;
  Write('empty=[');
  Name := '';
  Write(Name);
  WriteLn(']');
  Write('series:');
  for Index := 0 to 3 do
  begin
    Write(' ', Index * Step);
  end;
  WriteLn;
end.
