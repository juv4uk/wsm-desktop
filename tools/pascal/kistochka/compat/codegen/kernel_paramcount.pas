{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ParamCount - це argc - 1, як у FPC: ╕м'я само╖ програми не раху╓ться.
  tests/codegen.sh запуска╓ обидв╕ програми без аргумент╕в, тож число
  мусить бути 0, а г╕лки "╓ аргументи" лишаються, щоб ф╕кстура не
  залежала в╕д того, хто ╕ як ╖╖ запуска╓. }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}{$H-}
program kernel_paramcount;

var
  Count, Delta: LongInt;

begin
  Count := ParamCount;
  if Count < 0 then
    WriteLn('negative')
  else if Count = 0 then
    WriteLn('no arguments')
  else
    WriteLn('has arguments');
  Delta := Count - ParamCount;
  WriteLn('count=', Count, ' delta=', Delta);
end.
