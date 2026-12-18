{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  "Диски": в╕кно, з якого читають сектори диск╕в, що ╖х знайшло ядро (K6). Лише читання.
  Лог╕ка в vy_disk_view; тут д╕╖ меню, клав╕ш╕ й малювання. Диск╕в без ядра нема (хост,
  ф╕зична машина в режим╕ огляду): в╕кно тод╕ каже про це, а не показу╓ вигадан╕ байти.
}
unit vy_diski;

{$mode objfpc}{$H+}

interface

{ Ре╓стру╓ програму; повторний виклик н╕чого не робить. Поверта╓ ╖╖ номер. }
function DiskiRegister: LongInt;

implementation

uses
  vy_cells, vy_events, vy_app, vy_actions, vy_disk_view;

const
  DiskDeviceSourceId = 'block.disks';
  DiskDeviceActionReload = 'disk.reload';

var
  Me: LongInt = -1;
  DiskSource: TActionSource;

{ Draw виклика╓ Sync, оголошену нижче. }
procedure Sync; forward;

function ExecuteDiskAction(OwnerContext, ActionIndex: LongInt): Boolean;
var
  Action: TActionSpec;
begin
  Result := False;
  if (OwnerContext <> Me) or
     not AppKronaReadAction(ActionIndex, Action) then
    Exit;
  if not ActionSourceEqual(Action.Source, DiskSource) or
     (Action.Identifier <> DiskDeviceActionReload) then
    Exit;
  DiskViewReload;
  Sync;
  Result := True;
end;

function RegisterDiskSource: Boolean;
var
  Spec: TActionSpec;
  Error: TActionError;
begin
  Result := False;
  if not ActionSourceCreate(askDevice, DiskDeviceSourceId,
    DiskSource, Error) then
    Exit;
  Spec := Default(TActionSpec);
  Spec.Identifier := DiskDeviceActionReload;
  Spec.Caption := #$F0#$D2#$CF#$DE#$C9#$D4#$C1#$D4#$C9' '#$D3#$C5#$CB#$D4#$CF#$D2' '#$DA#$CE#$CF#$D7#$D5'';
  Spec.Availability := aaDisabled;
  Spec.DisabledReason := #$C4#$C9#$D3#$CB#$A6#$D7' '#$CE#$C5#$CD#$C1'';
  Spec.Group := 'device';
  Spec.Order := 10;
  Spec.Contexts := [acWindow];
  if not AppKronaConnectSource(DiskSource, [Spec], Me,
    @ExecuteDiskAction, Error) then
    Exit;
  if not AppAddSource(Me, DiskSource) then
    Exit;
  Result := AppActionBind(Me, DiskDeviceActionReload, #$E4#$C9#$D3#$CB'', nil);
end;

procedure Draw(var G: TCellGrid);
var
  Row: LongInt;
begin
  DiskViewRefresh;
  Sync;
  { Рядок помилки ╕нверсний; байти звичайн╕. }
  for Row := 0 to DiskViewRows - 1 do
    GridText(G, 0, Row, DiskViewLine(Row), 0);
  if (DiskViewStatus <> 0) and DiskViewHasDisk then
    GridText(G, 0, 3, DiskViewLine(3), AttrInverse);
end;

{ Д╕я без зм╕сту вимкнена й поясню╓ чому. }
procedure Sync;
var
  Has: Boolean;
begin
  Has := DiskViewHasDisk;
  AppEnable(Me, 'disk.next', Has, #$C4#$C9#$D3#$CB#$A6#$D7' '#$CE#$C5#$CD#$C1'');
  AppEnable(Me, 'disk.reload', Has, #$C4#$C9#$D3#$CB#$A6#$D7' '#$CE#$C5#$CD#$C1'');
  AppEnable(Me, 'sector.prev', Has and (DiskViewSectorNumber > 0), #$C3#$C5' '#$D0#$C5#$D2#$DB#$C9#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2'');
  AppEnable(Me, 'sector.next', Has and not DiskViewIsLast, #$C3#$C5' '#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2'');
  AppEnable(Me, 'sector.first', Has and not DiskViewIsFirst, #$D5#$D6#$C5' '#$D3#$C5#$CB#$D4#$CF#$D2' 0');
  AppEnable(Me, 'sector.last', Has, #$C4#$C9#$D3#$CB#$A6#$D7' '#$CE#$C5#$CD#$C1'');
  AppEnable(Me, 'sector.half', Has, #$C4#$C9#$D3#$CB#$A6#$D7' '#$CE#$C5#$CD#$C1'');
end;

procedure NextDisk;
begin
  DiskViewNextDisk;
  Sync;
end;

procedure PrevSector;
begin
  DiskViewMoveSector(-1);
  Sync;
end;

procedure NextSector;
begin
  DiskViewMoveSector(1);
  Sync;
end;

procedure FirstSector;
begin
  DiskViewFirst;
  Sync;
end;

procedure LastSector;
begin
  DiskViewLast;
  Sync;
end;

procedure Half;
begin
  DiskViewToggleHalf;
  Sync;
end;

function Keys(Key, Mods: LongInt): Boolean;
begin
  Result := False;
  if Mods <> 0 then
    Exit;
  Result := True;
  if (Key >= Ord('0')) and (Key <= Ord('9')) then
    DiskViewDigit(Key - Ord('0'))
  else
    case Key of
      kBackspace: DiskViewBackspace;
      kEsc: DiskViewClearInput;
      kEnter: DiskViewEnter;
      kTab: DiskViewNextDisk;
      kLeft: DiskViewMoveSector(-1);
      kRight: DiskViewMoveSector(1);
      kPgUp: DiskViewMoveSector(-16);
      kPgDn: DiskViewMoveSector(16);
      kHome: DiskViewFirst;
      kEnd: DiskViewLast;
      kUp: DiskViewStepUp;
      kDown: DiskViewStepDown;
    else
      Result := False;
    end;
  if Result then
    Sync;
end;

function DiskiRegister: LongInt;
begin
  if Me >= 0 then
    Exit(Me);
  Me := AppDefine(#$E4#$C9#$D3#$CB#$C9'', DiskViewCols, DiskViewRows, @Draw);
  if Me < 0 then
    Exit(Me);
  AppAction(Me, 'disk.next', #$E4#$C9#$D3#$CB'', #$EE#$C1#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$C4#$C9#$D3#$CB'', '', @NextDisk);
  AppAction(Me, 'sector.prev', #$F3#$C5#$CB#$D4#$CF#$D2'', #$F0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$A6#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2'', '', @PrevSector);
  AppAction(Me, 'sector.next', #$F3#$C5#$CB#$D4#$CF#$D2'', #$EE#$C1#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2'', '', @NextSector);
  AppAction(Me, 'sector.first', #$F3#$C5#$CB#$D4#$CF#$D2'', #$F3#$C5#$CB#$D4#$CF#$D2' 0', '', @FirstSector);
  AppAction(Me, 'sector.last', #$F3#$C5#$CB#$D4#$CF#$D2'', #$EF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2'', '', @LastSector);
  AppAction(Me, 'sector.half', #$F3#$C5#$CB#$D4#$CF#$D2'', #$E4#$D2#$D5#$C7#$C1' '#$C1#$C2#$CF' '#$D0#$C5#$D2#$DB#$C1' '#$D0#$CF#$CC#$CF#$D7#$C9#$CE#$C1'', '', @Half);
  if not RegisterDiskSource then
    Exit(-1);
  AppOnKey(Me, @Keys);
  DiskViewReset;
  Sync;
  Result := Me;
end;

end.
