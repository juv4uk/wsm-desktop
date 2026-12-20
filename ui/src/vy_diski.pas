{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  "Диски": вікно, з якого читають сектори дисків, що їх знайшло ядро (K6). Лише читання.
  Логіка в vy_disk_view; тут дії меню, клавіші й малювання. Дисків без ядра нема (хост,
  фізична машина в режимі огляду): вікно тоді каже про це, а не показує вигадані байти.
}
unit vy_diski;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

interface

{ Реєструє програму; повторний виклик нічого не робить. Повертає її номер. }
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

{ Draw викликає Sync, оголошену нижче. }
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
  Spec.DisabledReason := 'дисків нема';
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
  { Рядок помилки інверсний; байти звичайні. }
  for Row := 0 to DiskViewRows - 1 do
    GridText(G, 0, Row, DiskViewLine(Row), 0);
  if (DiskViewStatus <> 0) and DiskViewHasDisk then
    GridText(G, 0, 3, DiskViewLine(3), AttrInverse);
end;

{ Дія без змісту вимкнена й пояснює чому. }
procedure Sync;
var
  Has: Boolean;
begin
  Has := DiskViewHasDisk;
  AppEnable(Me, 'disk.next', Has, 'дисків нема');
  AppEnable(Me, 'disk.reload', Has, 'дисків нема');
  AppEnable(Me, 'sector.prev', Has and (DiskViewSectorNumber > 0), 'це перший сектор');
  AppEnable(Me, 'sector.next', Has and not DiskViewIsLast, 'це останній сектор');
  AppEnable(Me, 'sector.first', Has and not DiskViewIsFirst, 'уже сектор 0');
  AppEnable(Me, 'sector.last', Has, 'дисків нема');
  AppEnable(Me, 'sector.half', Has, 'дисків нема');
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
  AppAction(Me, 'sector.prev', 'Сектор', 'Попередній сектор', '', @PrevSector);
  AppAction(Me, 'sector.next', 'Сектор', 'Наступний сектор', '', @NextSector);
  AppAction(Me, 'sector.first', 'Сектор', 'Сектор 0', '', @FirstSector);
  AppAction(Me, 'sector.last', 'Сектор', 'Останній сектор', '', @LastSector);
  AppAction(Me, 'sector.half', 'Сектор', 'Друга або перша половина', '', @Half);
  if not RegisterDiskSource then
    Exit(-1);
  AppOnKey(Me, @Keys);
  DiskViewReset;
  Sync;
  Result := Me;
end;

end.
