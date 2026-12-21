{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ParamCount = argc - 1. The codegen harness invokes both executables
  with "alpha beta", so ParamCount must be 2. A second call checks that
  the count is stable across repeated calls. }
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
