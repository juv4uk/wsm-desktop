{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Write(PChar) пише байти до першого #0 - так само, як FPC. Довжина береться
  з самого рядка, а не з л╕терала, тож працю╓ й для покажчика, отриманого
  зм╕нною чи параметром. tests/codegen.sh зв╕ря╓ ╕ код виходу, ╕ вив╕д. }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}{$H-}
program kernel_writeln_pchar;

var
  Name: PChar;
  Empty: PChar;

begin
  Name := 'kistochka';
  WriteLn('tag=', Name);
  Write('name: ');
  Write(Name);
  WriteLn;
  Empty := '';
  WriteLn('[', Empty, ']');
end.
