{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ UTF-8 bytes encoded explicitly in Pascal literals. This must work with
  ShortString and without cwstring: no runtime code-page conversion is needed. }
{$mode fpc}{$H-}{$CODEPAGE UTF8}
program kernel_utf8_byte_output;

procedure Show(const S: ShortString);
begin
  WriteLn(S);
end;

begin
  WriteLn('direct output: '#$D0#$A3#$D1#$96#$D1#$97);
  Show('ShortString argument: '#$D0#$A3#$D1#$96#$D1#$97);
  Halt(0);
end.
