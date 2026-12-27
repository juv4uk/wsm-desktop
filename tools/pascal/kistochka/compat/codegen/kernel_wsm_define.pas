{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Один source для перевірки FPC/Kistochka -dWSM_KERNEL без зміни синтаксису. }
{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}
program kernel_wsm_define;
begin
{$ifdef WSM_KERNEL}
  WriteLn('KERNEL');
{$else}
  WriteLn('HOST');
{$endif}
end.
