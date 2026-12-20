{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  В╕конний ╕нтерфейс Bazar (#1520).

  Це UI-only модуль: жодного SysUtils, файлового API, NAR-коду чи процес╕в.
  Справжн╕ операц╕╖ над сховищем приходять через callback-и в╕д host adapter.
  Тому той самий д╕алог можна з╕брати в freestanding UI-core, де д╕╖ чесно
  показують unavailable, доки ядро не матиме файлового бекенда.
}
unit vy_packages;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  vy_region, vy_wm, vy_ctrl, vy_app;

const
  AppDesktop = 0;                 { меню столу як джерело команд Крони }
  AppPackages = 2;                { окремий системний слот; 4 належить Pascal runner }
  PackagesCmdOpen = cmFmLast + 1;  { команда в╕дкриття з меню "Програми" }
  PackagesCmdInstall = PackagesCmdOpen + 1;
  PackagesCmdRemove = PackagesCmdOpen + 2;
  PackagesCmdRefresh = PackagesCmdOpen + 3;
  PackagesCmdVerify = PackagesCmdOpen + 4;
  PackagesCmdGcPreview = PackagesCmdOpen + 5;

  PackagesActionRefresh = 1;
  PackagesActionInstall = 2;
  PackagesActionRemove = 3;
  PackagesActionVerify = 4;
  PackagesActionGcPreview = 5;
  PackagesActionClose = 6;

type
  TPackagesResult = (prsFailed, prsChanged, prsUnchanged);

  TPackagesItem = record
    Id: string;
    Title: string;
    Summary: string;
  end;
  TPackagesItems = array of TPackagesItem;

  TPackagesListHandler = function(const Root: string;
    out Items: TPackagesItems; out Truncated: Boolean;
    out ErrorText: string): Boolean;
  TPackagesInstallHandler = function(const Root, NarPath: string;
    out PackageId, SignerName, ErrorText: string): TPackagesResult;
  TPackagesRemoveHandler = function(const Root, PackageId: string;
    out ErrorText: string): Boolean;
  TPackagesVerifyHandler = function(const Root, PackageId, ArchivePath: string;
    out Summary, SignerName, SignerFingerprint, ErrorText: string): Boolean;
  TPackagesGcHandler = function(const Root: string;
    out Report, ErrorText: string): Boolean;

procedure PackagesSetRoot(const Root: string);
procedure PackagesSetHandlers(ListHandler: TPackagesListHandler;
  InstallHandler: TPackagesInstallHandler;
  RemoveHandler: TPackagesRemoveHandler;
  VerifyHandler: TPackagesVerifyHandler;
  GcHandler: TPackagesGcHandler);
function PackagesRegisterMenu(var Wm: TWm; var Damage: TRegion): Boolean;
function PackagesCommand(var Wm: TWm; App, Cmd: LongInt;
  var Damage: TRegion): Boolean;
procedure PackagesOpen(var Wm: TWm; var Damage: TRegion);
procedure PackagesTake(var Wm: TWm; var Damage: TRegion);

implementation

uses
  vy_text, vy_actions;

const
  DialogW = 352;
  DialogH = 218;
  ListControl = 1;
  NarPathControl = 3;
  VerifyArchiveControl = 5;
  ConfirmRemoveControl = 6;
  StatusLine1 = 13;
  StatusLine2 = 14;

var
  PackageDialog: TDialog;
  PackageDialogId: LongInt = 0;
  PackageRoot: string = '/bazar';
  PackageItems: TPackagesItems;
  PackageTruncated: Boolean = False;
  PackageStatus: string = '';
  PackageList: TPackagesListHandler = nil;
  PackageInstall: TPackagesInstallHandler = nil;
  PackageRemove: TPackagesRemoveHandler = nil;
  PackageVerify: TPackagesVerifyHandler = nil;
  PackageGc: TPackagesGcHandler = nil;
  PackageAppReady: Boolean = False;
  PackageDesktopReady: Boolean = False;
  { One-shot confirmation is bound to the package selected when the checkbox
    was checked. Changing selection invalidates it before any destructive action. }
  RemoveConfirmationPackageId: string = '';

function DialogIndex(const Wm: TWm): LongInt;
var
  I: LongInt;
begin
  for I := 0 to Wm.Count - 1 do
    if Wm.Win[I].Id = PackageDialogId then
      Exit(I);
  Result := -1;
end;

procedure DamageDialog(const Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := DialogIndex(Wm);
  if I < 0 then
    Exit;
  RgnAddRect(Damage, MakeRect(Wm.Win[I].X, Wm.Win[I].Y,
    Wm.Win[I].X + Wm.Win[I].W + 2,
    Wm.Win[I].Y + Wm.Win[I].H + TitleH + 2));
end;

procedure SetStatus(const First, Second: string; var Wm: TWm;
  var Damage: TRegion);
begin
  PackageStatus := First;
  if StatusLine1 < PackageDialog.Count then
    PackageDialog.Ctl[StatusLine1].Text := Utf8SafeTruncate(First, 63);
  if StatusLine2 < PackageDialog.Count then
    PackageDialog.Ctl[StatusLine2].Text := Utf8SafeTruncate(Second, 63);
  DamageDialog(Wm, Damage);
end;

function ItemDisplay(const Item: TPackagesItem): string;
var
  S: string;
begin
  if Item.Title <> '' then
    S := Item.Title + ' [' + Item.Id + ']'
  else
    S := Item.Id;
  Result := Utf8SafeTruncate(S, 47);
end;

procedure ReloadPackages(var Wm: TWm; var Damage: TRegion);
var
  Fresh: TPackagesItems;
  I: LongInt;
  Truncated: Boolean;
  ErrorText: string;
begin
  SetLength(PackageItems, 0);
  PackageTruncated := False;
  PackageDialog.Ctl[ListControl].ItemCount := 0;
  PackageDialog.Ctl[ListControl].Sel := 0;
  PackageDialog.Ctl[ListControl].Top := 0;
  if not Assigned(PackageList) then
  begin
    SetStatus('Bazar host backend не п╕дключено.',
      'Перел╕к пакет╕в недоступний у цьому середовищ╕.', Wm, Damage);
    Exit;
  end;
  ErrorText := '';
  Truncated := False;
  if not PackageList(PackageRoot, Fresh, Truncated, ErrorText) then
  begin
    SetStatus('Не вдалося прочитати сховище Bazar.', ErrorText, Wm, Damage);
    Exit;
  end;
  PackageItems := Fresh;
  PackageTruncated := Truncated or (Length(PackageItems) > ListMax);
  for I := 0 to High(PackageItems) do
    DlgListAdd(PackageDialog, ListControl, ItemDisplay(PackageItems[I]));
  if Length(PackageItems) = 0 then
    SetStatus('У сховищ╕ ще нема╓ пакет╕в.',
      'Вкаж╕ть шлях до NAR, щоб встановити пакет.', Wm, Damage)
  else if PackageTruncated then
    SetStatus('Показано перш╕ 16 запис╕в.',
      'Сховище ма╓ б╕льше пакет╕в; перел╕к обмежено.', Wm, Damage)
  else
    SetStatus('Перел╕к пакет╕в оновлено.',
      'Вибер╕ть запис ╕ натисн╕ть д╕ю нижче.', Wm, Damage);
end;

function SelectedPackageId: string;
var
  Index: LongInt;
begin
  Result := '';
  Index := DlgListSel(PackageDialog, ListControl);
  if (Index >= 0) and (Index < Length(PackageItems)) then
    Result := PackageItems[Index].Id;
end;

procedure ResetRemoveConfirmation;
begin
  RemoveConfirmationPackageId := '';
  PackageDialog.Ctl[ConfirmRemoveControl].Checked := False;
end;

procedure SyncRemoveConfirmation;
var
  SelectedId: string;
begin
  if not DlgChecked(PackageDialog, ConfirmRemoveControl) then
  begin
    RemoveConfirmationPackageId := '';
    Exit;
  end;
  SelectedId := SelectedPackageId;
  if SelectedId = '' then
  begin
    ResetRemoveConfirmation;
    Exit;
  end;
  if RemoveConfirmationPackageId = '' then
    RemoveConfirmationPackageId := SelectedId
  else if RemoveConfirmationPackageId <> SelectedId then
    ResetRemoveConfirmation;
end;

procedure BuildDialog;
var
  L: LongInt;
begin
  DlgInit(PackageDialog);
  PackageDialog.CancelCmd := PackagesActionClose;
  DlgLabel(PackageDialog, 8, 5,
    FitText('Bazar: ' + PackageRoot, DialogW - 16));
  L := DlgList(PackageDialog, 8, 17, 336, 64);
  DlgLabel(PackageDialog, 8, 84, 'Файл NAR для встановлення:');
  DlgField(PackageDialog, 8, 94, 336, '');
  DlgLabel(PackageDialog, 8, 109, 'NAR для додатково╖ перев╕рки (необов''язково):');
  DlgField(PackageDialog, 8, 119, 336, '');
  DlgCheck(PackageDialog, 8, 134, 'П╕дтверджую вилучення вибраного пакета', False);
  DlgButton(PackageDialog, 8, 149, 62, 'Встановити', PackagesActionInstall, False);
  DlgButton(PackageDialog, 74, 149, 62, 'Вилучити', PackagesActionRemove, False);
  DlgButton(PackageDialog, 140, 149, 62, 'Перев╕рити', PackagesActionVerify, False);
  DlgButton(PackageDialog, 206, 149, 62, 'Оновити', PackagesActionRefresh, False);
  DlgButton(PackageDialog, 272, 149, 72, 'GC dry-run', PackagesActionGcPreview, False);
  DlgButton(PackageDialog, 8, 166, 62, 'Закрити', PackagesActionClose, True);
  DlgLabel(PackageDialog, 8, 182, '');
  DlgLabel(PackageDialog, 8, 194, '');
  { ListControl is the second control; keep this assertion local and cheap. }
  if L <> ListControl then
    PackageDialog.Ctl[ListControl].ItemCount := 0;
end;

procedure PackagesSetRoot(const Root: string);
begin
  if (Root <> '') and (Root[1] = '/') then
    PackageRoot := Root;
end;

procedure PackagesSetHandlers(ListHandler: TPackagesListHandler;
  InstallHandler: TPackagesInstallHandler;
  RemoveHandler: TPackagesRemoveHandler;
  VerifyHandler: TPackagesVerifyHandler;
  GcHandler: TPackagesGcHandler);
begin
  PackageList := ListHandler;
  PackageInstall := InstallHandler;
  PackageRemove := RemoveHandler;
  PackageVerify := VerifyHandler;
  PackageGc := GcHandler;
end;

{ Bazar is an AppAdopt program: its declarations, shortcuts, search result and
  disabled explanations all come from the single Krona action model. }
function RegisterPackageApp: Boolean;
begin
  Result := False;
  if not PackageDesktopReady then
  begin
    if AppDeclared(AppDesktop) then
    begin
      if AppTitle(AppDesktop) <> 'Робочий ст╕л' then
      begin
        PackageStatus := 'Системний слот стола вже ма╓ ╕ншого власника.';
        Exit;
      end;
    end
    else if AppAdopt('Робочий ст╕л', AppDesktop, 0) < 0 then
    begin
      PackageStatus := 'Не вдалося заре╓струвати ст╕л у Крон╕: ' + AppError;
      Exit;
    end;
    if not AppCommand(AppDesktop, 'desktop.packages', 'Програми',
      'Менеджер пакет╕в...', '', PackagesCmdOpen) then
    begin
      PackageStatus := AppError;
      Exit;
    end;
    PackageDesktopReady := True;
  end;

  if PackageAppReady then
    Exit(True);

  if AppDeclared(AppPackages) then
  begin
    if AppTitle(AppPackages) <> 'Bazar' then
    begin
      PackageStatus := 'Системний слот Bazar уже зайнято ╕ншою програмою.';
      Exit;
    end;
  end
  else if AppAdopt('Bazar', AppPackages, 7) < 0 then
  begin
    PackageStatus := 'Не вдалося заре╓струвати Bazar у Крон╕: ' + AppError;
    Exit;
  end;

  if not AppCommand(AppPackages, 'packages.install', 'Пакет',
    'Встановити', '', PackagesCmdInstall) then
    PackageStatus := AppError
  else if not AppCommand(AppPackages, 'packages.remove', 'Пакет',
    'Вилучити', '', PackagesCmdRemove) then
    PackageStatus := AppError
  else
  begin
    AppSeparator(AppPackages);
    if not AppCommand(AppPackages, 'packages.refresh', 'Пакет',
      'Оновити перел╕к', '', PackagesCmdRefresh) then
      PackageStatus := AppError
    else
    begin
      AppSeparator(AppPackages);
      if not AppCommand(AppPackages, 'packages.verify', 'Перев╕рка',
        'Перев╕рити пакет', '', PackagesCmdVerify) then
        PackageStatus := AppError
      else
      begin
        AppSeparator(AppPackages);
        if not AppCommand(AppPackages, 'packages.gc-preview', 'Сховище',
          'GC: попередн╕й перегляд', '', PackagesCmdGcPreview) then
          PackageStatus := AppError
        else
          PackageAppReady := True;
      end;
    end;
  end;
  Result := PackageAppReady;
end;

function SyncPackageAppActions: Boolean;
begin
  Result := False;
  if not PackageAppReady then
    Exit;
  if not AppEnable(AppPackages, 'packages.install', Assigned(PackageInstall),
      'Bazar host backend не п╕дключено') then
    Exit;
  if not AppEnable(AppPackages, 'packages.remove', Assigned(PackageRemove),
      'Bazar host backend не п╕дключено') then
    Exit;
  if not AppEnable(AppPackages, 'packages.refresh', Assigned(PackageList),
      'Читання сховища недоступне в цьому середовищ╕') then
    Exit;
  if not AppEnable(AppPackages, 'packages.verify', Assigned(PackageVerify),
      'Перев╕рка пакета недоступна в цьому середовищ╕') then
    Exit;
  if not AppEnable(AppPackages, 'packages.gc-preview', Assigned(PackageGc),
      'GC недоступний у цьому середовищ╕') then
    Exit;
  Result := True;
end;

function PackagesRegisterMenu(var Wm: TWm; var Damage: TRegion): Boolean;
var
  I, ActionIndex: LongInt;
  Action: TActionSpec;
begin
  Result := False;
  if not RegisterPackageApp or not SyncPackageAppActions then
    Exit;
  ActionIndex := AppActionFind(AppDesktop, 'desktop.packages');
  if (ActionIndex < 0) or not AppActionAt(AppDesktop, ActionIndex, Action) then
    Exit;
  if not WmAppSetMenuName(Wm, AppDesktop, 1, 'Програми') then
    Exit;
  for I := 0 to Wm.Apps[AppDesktop].MenuCount[1] - 1 do
    if Wm.Apps[AppDesktop].MenuItems[1, I].Cmd = PackagesCmdOpen then
      Exit(True);
  Result := WmAppAddItem(Wm, AppDesktop, 1, Action.Caption, '',
    PackagesCmdOpen);
  if Result then
  begin
    WmMenuReload(Wm);
    RgnAddRect(Damage, MakeRect(0, 0, Wm.ScreenW, MenuBarH));
  end;
end;

function PackagesCommand(var Wm: TWm; App, Cmd: LongInt;
  var Damage: TRegion): Boolean;
var
  Action: LongInt;
begin
  Result := False;
  if (App = AppDesktop) and (Cmd = PackagesCmdOpen) then
  begin
    PackagesOpen(Wm, Damage);
    Exit(True);
  end;
  { AppAdopt-команда виклика╓ться лише п╕сля усп╕шно╖ AppCommandDispatch
    у сп╕льн╕й черз╕ vy_run. Обидва входи - меню й кнопка - завершуються
    одним DlgTakeResult/PackagesTake. }
  if (App <> AppPackages) or (PackageDialogId = 0) or
     (DialogIndex(Wm) < 0) then
    Exit;
  case Cmd of
    PackagesCmdInstall:
      begin
        if not Assigned(PackageInstall) then Exit;
        Action := PackagesActionInstall;
      end;
    PackagesCmdRemove:
      begin
        if not Assigned(PackageRemove) then Exit;
        Action := PackagesActionRemove;
      end;
    PackagesCmdRefresh:
      begin
        if not Assigned(PackageList) then Exit;
        Action := PackagesActionRefresh;
      end;
    PackagesCmdVerify:
      begin
        if not Assigned(PackageVerify) then Exit;
        Action := PackagesActionVerify;
      end;
    PackagesCmdGcPreview:
      begin
        if not Assigned(PackageGc) then Exit;
        Action := PackagesActionGcPreview;
      end;
  else
    Exit;
  end;
  PackageDialog.Result := Action;
  Result := True;
end;

procedure PackagesOpen(var Wm: TWm; var Damage: TRegion);
var
  X, Y: LongInt;
begin
  if not RegisterPackageApp then
  begin
    PackageStatus := 'Не вдалося п╕дготувати Bazar у Крон╕: ' + PackageStatus;
    Exit;
  end;
  if not SyncPackageAppActions then
  begin
    PackageStatus := 'Не вдалося оновити д╕╖ Bazar: ' + AppError;
    Exit;
  end;
  AppBuildMenu(Wm, AppPackages);
  if PackageDialogId <> 0 then
  begin
    if DialogIndex(Wm) >= 0 then
    begin
      WmRaiseWindow(Wm, PackageDialogId, Damage);
      WmMenuSync(Wm, Damage);
      Exit;
    end;
    PackageDialogId := 0;
  end;
  RemoveConfirmationPackageId := '';
  BuildDialog;
  X := (Wm.ScreenW - DialogW - 2) div 2;
  Y := (Wm.ScreenH - DialogH - TitleH - 2) div 2;
  if X < 0 then X := 0;
  if Y < MenuBarH + 1 then Y := MenuBarH + 1;
  if WmAddDialog(Wm, X, Y, DialogW, DialogH, @PackageDialog,
    'Менеджер пакет╕в Bazar', AppPackages) then
  begin
    PackageDialogId := Wm.Win[Wm.Count - 1].Id;
    WmMenuSync(Wm, Damage);
    DamageDialog(Wm, Damage);
    ReloadPackages(Wm, Damage);
  end
  else
    PackageStatus := 'Не вдалося в╕дкрити в╕кно Bazar.';
end;

procedure CloseDialog(var Wm: TWm; Index: LongInt; var Damage: TRegion);
begin
  if (Index >= 0) and (Index = Wm.Count - 1) then
    WmCloseTop(Wm, Damage);
  PackageDialogId := 0;
  RemoveConfirmationPackageId := '';
end;

procedure PackagesTake(var Wm: TWm; var Damage: TRegion);
var
  Index, Action, Command, ActionIndex: LongInt;
  ActionId: ShortString;
  ActionSpec: TActionSpec;
  Path, ArchivePath, PackageId, Dest, Signer, ErrorText, Summary,
  Fingerprint, Report, ConfirmedPackageId: string;
  State: TPackagesResult;
begin
  if PackageDialogId = 0 then
    Exit;
  Index := DialogIndex(Wm);
  if Index < 0 then
  begin
    PackageDialogId := 0;
    RemoveConfirmationPackageId := '';
    Exit;
  end;
  { Run this after every UI event, not just after the remove button. A list
    selection change consumes the old confirmation before it can be reused. }
  SyncRemoveConfirmation;
  Action := DlgTakeResult(PackageDialog);
  if Action < 0 then
    Exit;

  { Внутр╕шн╕ кнопки д╕алогу - т╕ сам╕ д╕╖ Крони, що й пункти меню.
    Не дозволя╓мо об╕йти AppEnable через локальний Dlg Result. }
  Command := -1;
  ActionId := '';
  case Action of
    PackagesActionRefresh:
      begin Command := PackagesCmdRefresh; ActionId := 'packages.refresh'; end;
    PackagesActionInstall:
      begin Command := PackagesCmdInstall; ActionId := 'packages.install'; end;
    PackagesActionRemove:
      begin Command := PackagesCmdRemove; ActionId := 'packages.remove'; end;
    PackagesActionVerify:
      begin Command := PackagesCmdVerify; ActionId := 'packages.verify'; end;
    PackagesActionGcPreview:
      begin Command := PackagesCmdGcPreview; ActionId := 'packages.gc-preview'; end;
  end;
  if Command >= 0 then
    if not AppCommandDispatch(AppPackages, Command) then
    begin
      ActionIndex := AppActionFind(AppPackages, ActionId);
      if (ActionIndex >= 0) and AppActionAt(AppPackages, ActionIndex, ActionSpec) and
         (ActionSpec.DisabledReason <> '') then
        SetStatus('Д╕я недоступна.', ActionSpec.DisabledReason, Wm, Damage)
      else
        SetStatus('Д╕ю в╕дхилено Кроною.', 'Стан дозволу не п╕дтверджено.', Wm, Damage);
      Exit;
    end;

  case Action of
    PackagesActionClose:
      begin
        CloseDialog(Wm, Index, Damage);
        Exit;
      end;
    PackagesActionRefresh:
      ReloadPackages(Wm, Damage);
    PackagesActionInstall:
      begin
        Path := DlgFieldText(PackageDialog, NarPathControl);
        if Path = '' then
          SetStatus('Не задано шлях до NAR.', 'Введ╕ть шлях до звичайного .nar-файла.', Wm, Damage)
        else if not Assigned(PackageInstall) then
          SetStatus('Встановлення недоступне.', 'Bazar host backend не п╕дключено.', Wm, Damage)
        else
        begin
          Dest := '';
          Signer := '';
          ErrorText := '';
          State := PackageInstall(PackageRoot, Path, Dest, Signer, ErrorText);
          case State of
            prsChanged:
              begin
                ReloadPackages(Wm, Damage);
                if Signer <> '' then
                  SetStatus('Встановлено: ' + Dest, 'П╕дпис п╕дтверджено: ' + Signer, Wm, Damage)
                else
                  SetStatus('Встановлено: ' + Dest, 'Дов╕ру не п╕дтверджено.', Wm, Damage);
              end;
            prsUnchanged:
              begin
                ReloadPackages(Wm, Damage);
                SetStatus('Пакет уже встановлено: ' + Dest, 'Вм╕ст повторно перев╕рено.', Wm, Damage);
              end;
            prsFailed:
              SetStatus('Не вдалося встановити пакет.', ErrorText, Wm, Damage);
          end;
        end;
      end;
    PackagesActionRemove:
      begin
        PackageId := SelectedPackageId;
        ConfirmedPackageId := RemoveConfirmationPackageId;
        { Consume before validating the backend or performing I/O. A failed
          attempt, missing selection, or unavailable adapter cannot leave an
          authorization available for the next package. }
        ResetRemoveConfirmation;
        if PackageId = '' then
          SetStatus('Не вибрано пакет.', 'Спершу вибер╕ть запис у перел╕ку.', Wm, Damage)
        else if ConfirmedPackageId <> PackageId then
          SetStatus('Потр╕бне п╕дтвердження вилучення.', 'П╕дтверд╕ть саме вибраний пакет.', Wm, Damage)
        else if not Assigned(PackageRemove) then
          SetStatus('Вилучення недоступне.', 'Bazar host backend не п╕дключено.', Wm, Damage)
        else
        begin
          ErrorText := '';
          if PackageRemove(PackageRoot, PackageId, ErrorText) then
          begin
            ReloadPackages(Wm, Damage);
            SetStatus('Вилучено: ' + PackageId, 'Залежност╕ перев╕рено перед вилученням.', Wm, Damage);
          end
          else
            SetStatus('Пакет не вилучено.', ErrorText, Wm, Damage);
        end;
      end;
    PackagesActionVerify:
      begin
        PackageId := SelectedPackageId;
        if PackageId = '' then
          SetStatus('Не вибрано пакет.', 'Спершу вибер╕ть запис у перел╕ку.', Wm, Damage)
        else if not Assigned(PackageVerify) then
          SetStatus('Перев╕рка недоступна.', 'Bazar host backend не п╕дключено.', Wm, Damage)
        else
        begin
          ArchivePath := DlgFieldText(PackageDialog, VerifyArchiveControl);
          Summary := '';
          Signer := '';
          Fingerprint := '';
          ErrorText := '';
          if PackageVerify(PackageRoot, PackageId, ArchivePath,
            Summary, Signer, Fingerprint, ErrorText) then
            if Signer <> '' then
              SetStatus('Перев╕рку пройдено: ' + PackageId,
                Utf8SafeTruncate(Summary + '; ключ ' + Fingerprint, 63), Wm, Damage)
            else
              SetStatus('Перев╕рено вм╕ст: ' + PackageId,
                Utf8SafeTruncate(Summary, 63), Wm, Damage)
          else
            SetStatus('Перев╕рка не пройдена.', ErrorText, Wm, Damage);
        end;
      end;
    PackagesActionGcPreview:
      begin
        Report := '';
        ErrorText := '';
        if not Assigned(PackageGc) then
          SetStatus('GC недоступний.', 'Bazar host backend не п╕дключено.', Wm, Damage)
        else
        begin
          if PackageGc(PackageRoot, Report, ErrorText) then
            SetStatus('Попередн╕й перегляд GC завершено.', Report, Wm, Damage)
          else
            SetStatus('Жодного пакета не видалено.', Report + ' ' + ErrorText, Wm, Damage);
        end;
      end;
  end;
end;

end.
