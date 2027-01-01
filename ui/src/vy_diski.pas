{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  "Диски": вікно, з якого читають диски, що їх знайшло ядро (K6): сектори байтами або файли
  томів FAT. Лише читання. Логіка в vy_disk_view і vy_faily_view; тут дії меню, клавіші й
  малювання. Дисків без ядра нема (хост,
  фізична машина в режимі огляду): вікно тоді каже про це, а не показує вигадані байти.
}
unit vy_diski;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

{ Реєструє програму; повторний виклик нічого не робить. Повертає її номер. }
function DiskiRegister: LongInt;

implementation

uses
  vy_cells, vy_events, vy_app, vy_actions, vy_disk_view, vy_faily_view;

const
  DiskDeviceSourceId = 'block.disks';
  DiskDeviceActionReload = 'disk.reload';

var
  Me: LongInt = -1;
  DiskSource: TActionSource;
  Files: Boolean = False;       { вікно показує файли, а не сектори }

{ Draw викликає Sync, оголошену нижче. }
procedure Sync; forward;

function ExecuteDiskAction(OwnerContext, ActionIndex: LongInt): Boolean;
var
  Action: TActionSpec;
begin
  ExecuteDiskAction := False;
  if (OwnerContext <> Me) or
     not AppKronaReadAction(ActionIndex, Action) then
    Exit;
  if not ActionSourceEqual(Action.Source, DiskSource) or
     (Action.Identifier <> DiskDeviceActionReload) then
    Exit;
  DiskViewReload;
  if Files then
    FailyReset;
  Sync;
  ExecuteDiskAction := True;
end;

function RegisterDiskSource: Boolean;
var
  Spec: TActionSpec;
  Error: TActionError;
begin
  RegisterDiskSource := False;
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
  RegisterDiskSource := AppActionBind(Me, DiskDeviceActionReload, 'Диск', nil);
end;

procedure Draw(var G: TCellGrid);
var
  Row: LongInt;
begin
  if Files then
  begin
    FailyRefresh;
    Sync;
    { Вибраний рядок інверсний. }
    for Row := 0 to FailyRows - 1 do
      if Row = FailySelectedRow then
        GridText(G, 0, Row, FailyLine(Row), AttrInverse)
      else
        GridText(G, 0, Row, FailyLine(Row), 0);
    Exit;
  end;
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
  Has, Sectors: Boolean;
  Why: string;
begin
  Has := DiskViewHasDisk;
  Sectors := Has and not Files;
  if Files then
    Why := 'відкрито файли'
  else
    Why := 'дисків нема';
  AppEnable(Me, 'disk.next', Sectors, Why);
  AppEnable(Me, 'disk.reload', Has, 'дисків нема');
  AppEnable(Me, 'disk.files', Sectors, Why);
  AppEnable(Me, 'files.open', Files and FailyCanOpen, 'нема чого відкрити');
  AppEnable(Me, 'files.back', Files, 'це вже сектори');
  if Files then
  begin
    AppEnable(Me, 'sector.prev', False, Why);
    AppEnable(Me, 'sector.next', False, Why);
    AppEnable(Me, 'sector.first', False, Why);
    AppEnable(Me, 'sector.last', False, Why);
    AppEnable(Me, 'sector.half', False, Why);
    Exit;
  end;
  AppEnable(Me, 'sector.prev', Has and (DiskViewSectorNumber > 0), 'це перший сектор');
  AppEnable(Me, 'sector.next', Has and not DiskViewIsLast, 'це останній сектор');
  AppEnable(Me, 'sector.first', Has and not DiskViewIsFirst, 'уже сектор 0');
  AppEnable(Me, 'sector.last', Has, 'дисків нема');
  AppEnable(Me, 'sector.half', Has, 'дисків нема');
end;

procedure ShowFiles;
begin
  Files := True;
  FailyReset;
  Sync;
end;

procedure OpenItem;
begin
  FailyOpen;
  Sync;
end;

{ Назад по теках; зі списку томів вікно вертається до секторів. }
procedure Back;
begin
  if FailyCanBack then
    FailyBack
  else
    Files := False;
  Sync;
end;

function FilesKey(Key: LongInt): Boolean;
begin
  FilesKey := True;
  case Key of
    kEnter, kRight: OpenItem;
    kBackspace, kEsc, kLeft: Back;
    kUp: FailyMove(-1);
    kDown: FailyMove(1);
    kPgUp: FailyMove(-FailyListRows);
    kPgDn: FailyMove(FailyListRows);
    kHome: FailyFirst;
    kEnd: FailyLast;
  else
    FilesKey := False;
  end;
  if FilesKey then
    Sync;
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
  Keys := False;
  if Mods <> 0 then
    Exit;
  if Files then
    Exit(FilesKey(Key));
  Keys := True;
  if (Key >= Ord('0')) and (Key <= Ord('9')) then
    DiskViewDigit(Key - Ord('0'))
  else
    case Key of
      kBackspace: DiskViewBackspace;
      kEsc: DiskViewClearInput;
      kEnter:
        if DiskViewHasInput or not DiskViewHasDisk then
          DiskViewEnter
        else
          ShowFiles;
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
      Keys := False;
    end;
  if Keys then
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
  AppAction(Me, 'disk.files', 'Диск', 'Файли на дисках', '', @ShowFiles);
  AppAction(Me, 'files.open', 'Диск', 'Відкрити', '', @OpenItem);
  AppAction(Me, 'files.back', 'Диск', 'Назад', '', @Back);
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
  DiskiRegister := Me;
end;

end.
