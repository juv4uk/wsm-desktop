{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Write(PChar) пише байти до першого #0 - так само, як FPC. Довжина береться
  з самого рядка, а не з літерала, тож працює й для покажчика, отриманого
  змінною чи параметром. tests/codegen.sh звіряє і код виходу, і вивід. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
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
