{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вбудован╕ Write ╕ WriteLn пишуть у stdout той самий текст, що FPC:
  рядок - сво╖ми байтами, ShortString - довжиною з байта [0], ц╕ле -
  десятковим з╕ знаком, Char - одним байтом. tests/codegen.sh зв╕ря╓ ╕
  код виходу, ╕ сам вив╕д. }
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
