{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Вікно "Мережа" (ADR 0019): мережеві пристрої й адреси, лише показ.

  Винесено з vy_wm_settings: у ядрі мережі немає, тож там WmNetworkOpen
  порожня заглушка, а vy_net у збірку ядра не тягнеться. }
unit vy_wm_network;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_region, vy_wm_windows, vy_wm_core;

procedure WmNetworkOpen(var Wm: TWm; var Damage: TRegion);
procedure WmNetworkTake(var Wm: TWm; var Damage: TRegion);

implementation

uses
  vy_ctrl{$IFNDEF WSM_KERNEL}, vy_net{$ENDIF};

{$IFDEF WSM_KERNEL}
{ У ядрі немає ні мережі, ні служб: WmNetworkOpen там нічого не показує.
  Заглушка чесніша за процедуру, яка тягне vy_net і vy_shepherd
  у збірку ядра. }
procedure WmNetworkOpen(var Wm: TWm; var Damage: TRegion);
begin
end;
{$ELSE}
procedure WmNetworkOpen(var Wm: TWm; var Damage: TRegion);
var
  Info: TNetInfo;
  L, K, H: LongInt;
  S: string;
begin
  if RaiseIfOpen(Wm, Wm.NetId, Damage) then
    Exit;
  NetRead(Info, NetSysDir, NetFibFile);
  DlgInit(Wm.NetDlg);
  Wm.NetDlg.CancelCmd := 2;
  DlgLabel(Wm.NetDlg, 8, 6, 'Мережеві пристрої');
  H := 4 + 10 * 3;
  L := DlgList(Wm.NetDlg, 8, 16, 240, H);
  if Info.Count = 0 then
    DlgListAdd(Wm.NetDlg, L, '(пристроїв не знайдено)')
  else
    for K := 0 to Info.Count - 1 do
      DlgListAdd(Wm.NetDlg, L, NetIfaceLine(Info.Iface[K]));
  S := 'Адреса: ';
  if Info.AddrCount = 0 then
    S := S + 'немає'
  else
    for K := 0 to Info.AddrCount - 1 do
    begin
      if K > 0 then
        S := S + ', ';
      S := S + string(Info.Addr[K]);
    end;
  DlgLabel(Wm.NetDlg, 8, 16 + H + 6, S);
  DlgButton(Wm.NetDlg, 8, 16 + H + 20, 72, 'Оновити', 1, True);
  DlgButton(Wm.NetDlg, 86, 16 + H + 20, 72, 'Закрити', 2, False);
  OpenDlgWindow(Wm, 264, 16 + H + 44, @Wm.NetDlg, 'Мережа', Wm.NetId, Damage);
end;
{$ENDIF}

procedure WmNetworkTake(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.NetId);
  if I < 0 then
  begin
    Wm.NetId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.NetDlg) of
    1:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.NetId := 0;
        WmNetworkOpen(Wm, Damage);       { перечитати стан }
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.NetId := 0;
      end;
  end;
end;

end.
