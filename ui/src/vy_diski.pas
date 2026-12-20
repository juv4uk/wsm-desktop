{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  "Диски": в╕кно, з якого читають сектори диск╕в, що ╖х знайшло ядро (K6). Лише читання.
  Лог╕ка в vy_disk_view; тут д╕╖ меню, клав╕ш╕ й малювання. Диск╕в без ядра нема (хост,
  ф╕зична машина в режим╕ огляду): в╕кно тод╕ каже про це, а не показу╓ вигадан╕ байти.
}
unit vy_diski;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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
  Spec.Caption := 'Прочитати сектор знову';
  Spec.Availability := aaDisabled;
  Spec.DisabledReason := 'диск╕в нема';
  Spec.Group := 'device';
  Spec.Order := 10;
  Spec.Contexts := [acWindow];
  if not AppKronaConnectSource(DiskSource, [Spec], Me,
    @ExecuteDiskAction, Error) then
    Exit;
  if not AppAddSource(Me, DiskSource) then
    Exit;
  Result := AppActionBind(Me, DiskDeviceActionReload, 'Диск', nil);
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
  AppEnable(Me, 'disk.next', Has, 'диск╕в нема');
  AppEnable(Me, 'disk.reload', Has, 'диск╕в нема');
  AppEnable(Me, 'sector.prev', Has and (DiskViewSectorNumber > 0), 'це перший сектор');
  AppEnable(Me, 'sector.next', Has and not DiskViewIsLast, 'це останн╕й сектор');
  AppEnable(Me, 'sector.first', Has and not DiskViewIsFirst, 'уже сектор 0');
  AppEnable(Me, 'sector.last', Has, 'диск╕в нема');
  AppEnable(Me, 'sector.half', Has, 'диск╕в нема');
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
  Me := AppDefine('Диски', DiskViewCols, DiskViewRows, @Draw);
  if Me < 0 then
    Exit(Me);
  AppAction(Me, 'disk.next', 'Диск', 'Наступний диск', '', @NextDisk);
  AppAction(Me, 'sector.prev', 'Сектор', 'Попередн╕й сектор', '', @PrevSector);
  AppAction(Me, 'sector.next', 'Сектор', 'Наступний сектор', '', @NextSector);
  AppAction(Me, 'sector.first', 'Сектор', 'Сектор 0', '', @FirstSector);
  AppAction(Me, 'sector.last', 'Сектор', 'Останн╕й сектор', '', @LastSector);
  AppAction(Me, 'sector.half', 'Сектор', 'Друга або перша половина', '', @Half);
  if not RegisterDiskSource then
    Exit(-1);
  AppOnKey(Me, @Keys);
  DiskViewReset;
  Sync;
  Result := Me;
end;

end.
