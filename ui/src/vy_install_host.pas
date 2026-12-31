{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Host bridge for live hardware inventory.

  This unit is deliberately outside the kernel-facing UI dependency graph.
  The host owns the provider lifetime and passes it through THwProvider;
  vy_install_app knows only that abstract interface.
}
unit vy_install_host;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

{ Install the host's live /sys-backed inventory provider in the installer app. }
procedure InstallerHostBindHardware;

implementation

uses
  vy_hw_sysfs, vy_install_app, vy_install_hw;

var
  Provider: THwProvider;

procedure InstallerHostBindHardware;
begin
  if Provider.ReadSnapshot = nil then
    HwProviderInitHost(Provider, '');
  InstallerAppSetHardwareProvider(Provider);
end;

finalization
  Provider.ReadSnapshot := nil;
  InstallerAppSetHardwareProvider(Provider);

end.
