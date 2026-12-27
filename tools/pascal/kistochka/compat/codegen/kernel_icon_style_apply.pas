{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$H-}{$CODEPAGE UTF8}
program kernel_icon_style_apply;

const
  IconStyleCount = 2;

var
  IconStyle: LongInt;

function IconStyleApply(Style: LongInt): Boolean;
begin
  IconStyleApply := (Style >= 0) and (Style < IconStyleCount);
  if IconStyleApply then
    IconStyle := Style;
end;

begin
  IconStyle := 0;
  if not IconStyleApply(1) then Halt(1);
  if IconStyle <> 1 then Halt(2);
  if IconStyleApply(-1) then Halt(3);
  if IconStyleApply(2) then Halt(4);
  if IconStyle <> 1 then Halt(5);
  WriteLn('IconStyleApply: PASS');
end.
