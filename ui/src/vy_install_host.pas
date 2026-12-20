{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Host bridge for live hardware inventory.

  This unit is deliberately outside the kernel-facing UI dependency graph.
  The host owns the provider lifetime and passes it through THwProvider;
  vy_install_app knows only that abstract interface.
}
unit vy_install_host;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

{ Install the host's live /sys-backed inventory provider in the installer app. }
procedure InstallerHostBindHardware;

implementation

uses
  vy_hw_sysfs, vy_install_app;

var
  Provider: THostHwProvider = nil;

procedure InstallerHostBindHardware;
begin
  if Provider = nil then
    Provider := THostHwProvider.Create;
  InstallerAppSetHardwareProvider(Provider);
end;

finalization
  InstallerAppSetHardwareProvider(nil);
  Provider.Free;

end.
