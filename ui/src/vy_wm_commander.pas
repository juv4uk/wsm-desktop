{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Вишня Командер: вікно подвійної панелі, його меню, клавіші, команди й миша.

  Винесено з vy_wm (крок 8 #1585), щоб менеджер вікон не тримав ще й Командер.
  Типи беруться з vy_wm_types, vy_fm, vy_ctrl і vy_region; хелпери вікон
  (WmAdd, OpenDlgWindow, RaiseIfOpen, RemoveWindow, WinIndexById, WinExtent) —
  з vy_wm у реалізації.
}
unit vy_wm_commander;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_region, vy_frame, vy_text, vy_cells, vy_ctrl, vy_fm, vy_cmd,
  vy_app, vy_wm_menu, vy_wm_dock, vy_wm_windows, vy_wm_core;

{ Вікно Вишні Командера (Kind 8): розмір змінюється, панелі підлаштовуються. }
function WmAddCommander(var Wm: TWm; X, Y, W, H: LongInt; Fm: PCommander; const Title: string; AppId: LongInt): Boolean;
{ Клавіша активному Командеру; True, якщо він її обробив. }
function WmCommanderKey(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
{ Меню Вишні Командера для програми App: "Файл" (копіювати, перемістити, видалити, нова тека,
  скасувати дію) і "Панель". Скорочень не призначає: їх узгодить власник. }
procedure WmCommanderMenu(var Wm: TWm; App: LongInt);
{ Відкриває вікно Командера для Fm (або піднімає наявне) і ставить його меню. }
procedure WmOpenCommander(var Wm: TWm; Fm: PCommander; const Title: string; var Damage: TRegion);
{ Виконує команду cmFmXxx над Командером у передньому вікні. Дії, що змінюють файли, лише
  відкривають діалог підтвердження; нічого не виконується без нього. }
procedure WmCommanderCmd(var Wm: TWm; Cmd: LongInt; var Damage: TRegion);
{ Забирає відповідь діалогу Командера; викликається після кожної події. }
procedure WmFmTake(var Wm: TWm; var Damage: TRegion);
{ Миша у Командері: клік вибирає, подвійний клік відчиняє теку, перетягування
  на теку чи другу панель просить перемістити (з підтвердженням). }
procedure FmPointerDown(var Wm: TWm; X, Y: LongInt; Double: Boolean; var Damage: TRegion);
procedure FmPointerMove(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
procedure FmPointerUp(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);

implementation

uses
  vy_wm;

{ Дії Командера оголошено в каркасі (ADR 0035): стрічка меню й вуса з одного місця. }
procedure CommanderAppCommand(var Wm: TWm; App, Cmd: LongInt;
  var Damage: TRegion);
begin
  if App = AppCommander then
    WmCommanderCmd(Wm, Cmd, Damage);
end;

procedure DeclareCommander(App: LongInt);
begin
  if AppDeclared(App) or (AppAdopt('Командер', App, 8) < 0) then
    Exit;
  AppCommand(App, 'fm.copy', 'Файл', 'Копіювати', '', cmFmCopy);
  AppCommand(App, 'fm.move', 'Файл', 'Перемістити', '', cmFmMove);
  AppCommand(App, 'fm.delete', 'Файл', 'Видалити', '', cmFmDelete);
  AppCommand(App, 'fm.mkdir', 'Файл', 'Нова тека...', '', cmFmMkDir);
  AppCommand(App, 'fm.undo', 'Файл', 'Скасувати дію', '', cmFmUndo);
  AppCommand(App, 'fm.empty-trash', 'Файл', 'Спорожнити Кошик...', '', cmFmEmptyTrash);
  AppCommand(App, 'fm.swap', 'Панель', 'Інша панель', '', cmFmSwap);
  AppCommand(App, 'fm.up', 'Панель', 'Нагору', '', cmFmUp);
  if App = AppCommander then
    AppOnCommand(App, @CommanderAppCommand);
  AppWhisker(App, 'fm.copy');
  AppWhisker(App, 'fm.move');
  AppWhisker(App, 'fm.delete');
  AppWhisker(App, 'fm.mkdir');
  AppWhisker(App, 'fm.up');
end;

procedure WmCommanderMenu(var Wm: TWm; App: LongInt);
begin
  if Wm.Apps[App].MenuCount[0] > 0 then
    Exit;                        { меню вже поставлено }
  DeclareCommander(App);
  AppBuildMenu(Wm, App);
end;

function FmCommanderIndex(const Wm: TWm; Fm: PCommander): LongInt;
var
  I: LongInt;
begin
  FmCommanderIndex := -1;
  for I := Wm.Count - 1 downto 0 do
    if (Wm.Win[I].Kind = 8) and (Wm.Win[I].Fm = Fm) then
      Exit(I);
end;

function FmNum(N: LongInt): string;
begin
  Str(N, FmNum);
end;

function FmShort(const S: string): string;
begin
  { 24 байти - це 12 кириличних літер; різати на байті не можна. }
  FmShort := Utf8SafeTruncate(S, 24);
end;

function FmOpenDialog(var Wm: TWm; Fm: PCommander; Mode, W, H: LongInt; const Title: string;
  var Damage: TRegion): Boolean;
begin
  FmOpenDialog := WmAddDialog(Wm, (Wm.ScreenW - W - 2) div 2, (Wm.ScreenH - H - 8) div 2, W, H,
                        @Wm.FmDlg, Title, 0);
  if not FmOpenDialog then
    Exit;
  Wm.FmId := Wm.Win[Wm.Count - 1].Id;
  Wm.FmTarget := Fm;
  Wm.FmMode := Mode;
  RgnAddRect(Damage, WinExtent(Wm.Win[Wm.Count - 1]));
  RgnAddRect(Damage, MenuBarRect(Wm));
  if Wm.DockOpen then
    RgnAddRect(Damage, DockRect(Wm));
  if Wm.Count > 1 then
    RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 2]));
  WmMenuSync(Wm, Damage);
end;

procedure FmConfirmDialog(var Wm: TWm; Fm: PCommander; var Damage: TRegion);
var
  Cancel: LongInt;
  Verb, Where: string;
begin
  case Fm^.Pend.Kind of
    { Тека призначення береться з самої дії: при перетягуванні вона не
      обов'язково тека другої панелі. У кореня нема імені - показуємо шлях. }
    opCopy, opMove:
      begin
        if Fm^.Pend.Kind = opCopy then
          Verb := 'Копіювати'
        else
          Verb := 'Перемістити';
        Where := ParentPath(Fm^.Pend.Dst[0]);
        if Where <> '/' then
          Where := FmShort(BaseName(Where));
        Where := 'У каталог: ' + Where;
      end;
    opDelete: begin Verb := 'Видалити'; Where := 'Вони підуть у Кошик'; end;
    opEmptyTrash: begin Verb := 'Спорожнити Кошик'; Where := 'Назавжди, скасувати не можна'; end;
  else
    Exit;
  end;
  DlgInit(Wm.FmDlg);
  Wm.FmDlg.CancelCmd := 2;
  if Fm^.Pend.Kind = opEmptyTrash then
    DlgLabel(Wm.FmDlg, 8, 6, Verb + ': ' + FmNum(Fm^.TrashCount) + ' елем.?')
  else
    DlgLabel(Wm.FmDlg, 8, 6, Verb + ': ' + FmNum(Fm^.Pend.N) + ' елем.?');
  DlgLabel(Wm.FmDlg, 8, 18, Where);
  if Fm^.Pend.Conflicts > 0 then
    DlgLabel(Wm.FmDlg, 8, 30, 'Уже існують, пропущу: ' + FmNum(Fm^.Pend.Conflicts))
  else if Fm^.Pend.Kind = opDelete then
    DlgLabel(Wm.FmDlg, 8, 30, 'Дію можна скасувати')
  else if Fm^.Pend.Kind = opEmptyTrash then
    DlgLabel(Wm.FmDlg, 8, 30, 'Видалене зникне остаточно')
  else
    DlgLabel(Wm.FmDlg, 8, 30, 'Існуюче не перезаписується');
  DlgButton(Wm.FmDlg, 20, 46, 60, 'Виконати', 1, False);
  Cancel := DlgButton(Wm.FmDlg, 88, 46, 60, 'Скасувати', 2, True);
  Wm.FmDlg.Focus := Cancel;      { безпечне значення за замовчуванням }
  if not FmOpenDialog(Wm, Fm, 1, 168, 64, 'Підтвердження', Damage) then
    CommanderCancel(Fm^);
end;

{ Куди в Командері вікна I влучив вказівник. }
function FmHit(const Wm: TWm; I, X, Y: LongInt; var P, Idx: LongInt): Boolean;
var
  Base: LongInt;
begin
  if Wm.Win[I].Maxed then
    Base := Wm.Win[I].Y
  else
    Base := Wm.Win[I].Y + TitleH;
  FmHit := CommanderHit(Wm.Win[I].Fm^, Wm.Win[I].W - 2, Wm.Win[I].Y + Wm.Win[I].H - Base - 1,
    X - Wm.Win[I].X - 1, Y - Base, P, Idx);
end;

procedure FmPointerDown(var Wm: TWm; X, Y: LongInt; Double: Boolean; var Damage: TRegion);
var
  I, P, Idx: LongInt;
  Fm: PCommander;
begin
  Wm.FmDragId := 0;
  if (Wm.FmId <> 0) or Wm.Dragging or Wm.Resizing then
    Exit;
  I := WmTopAt(Wm, X, Y);
  if (I < 0) or (Wm.Win[I].Kind <> 8) or (Wm.Win[I].Fm = nil) or
     not FmHit(Wm, I, X, Y, P, Idx) then
    Exit;
  Fm := Wm.Win[I].Fm;
  Fm^.Active := P;
  if Idx >= 0 then
  begin
    Fm^.Panel[P].Cursor := Idx;
    if Double then
      CommanderEnter(Fm^, P)
    else
    begin
      Wm.FmDragId := Wm.Win[I].Id;
      Wm.FmDragPanel := P;
      Wm.FmDragIdx := Idx;
      Wm.FmDragX := X;
      Wm.FmDragY := Y;
    end;
  end;
  RgnAddRect(Damage, WinExtent(Wm.Win[I]));
end;

procedure FmPointerMove(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
var
  I, P, Idx: LongInt;
  Fm: PCommander;
begin
  if Wm.FmDragId = 0 then
    Exit;
  I := WinIndexById(Wm, Wm.FmDragId);
  if (I < 0) or ((Abs(X - Wm.FmDragX) < 4) and (Abs(Y - Wm.FmDragY) < 4)) then
    Exit;
  Fm := Wm.Win[I].Fm;
  if not (FmHit(Wm, I, X, Y, P, Idx) and
          CommanderCanDrop(Fm^, Wm.FmDragPanel, Wm.FmDragIdx, P, Idx)) then
    P := -1;
  if (P = Fm^.HintPanel) and (Idx = Fm^.HintIdx) then
    Exit;
  Fm^.HintPanel := P;
  Fm^.HintIdx := Idx;
  RgnAddRect(Damage, WinExtent(Wm.Win[I]));
end;

procedure FmPointerUp(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
var
  I, P, Idx: LongInt;
  Fm: PCommander;
begin
  if Wm.FmDragId = 0 then
    Exit;
  I := WinIndexById(Wm, Wm.FmDragId);
  Wm.FmDragId := 0;
  if I < 0 then
    Exit;
  Fm := Wm.Win[I].Fm;
  Fm^.HintPanel := -1;
  RgnAddRect(Damage, WinExtent(Wm.Win[I]));
  if ((Abs(X - Wm.FmDragX) >= 4) or (Abs(Y - Wm.FmDragY) >= 4)) and
     FmHit(Wm, I, X, Y, P, Idx) and
     CommanderRequestDrop(Fm^, Wm.FmDragPanel, Wm.FmDragIdx, P, Idx) then
    FmConfirmDialog(Wm, Fm, Damage);
end;

procedure WmCommanderCmd(var Wm: TWm; Cmd: LongInt; var Damage: TRegion);
var
  I: LongInt;
  Fm: PCommander;
  Ok: Boolean;
begin
  if Wm.FmId <> 0 then
    Exit;                        { діалог уже відкритий }
  I := KeyTop(Wm);
  if (I < 0) or (Wm.Win[I].Kind <> 8) then
    Exit;
  Fm := Wm.Win[I].Fm;
  if Fm = nil then
    Exit;
  Ok := True;
  case Cmd of
    cmFmCopy: if CommanderRequestCopy(Fm^) then FmConfirmDialog(Wm, Fm, Damage);
    cmFmMove: if CommanderRequestMove(Fm^) then FmConfirmDialog(Wm, Fm, Damage);
    cmFmDelete: if CommanderRequestDelete(Fm^) then FmConfirmDialog(Wm, Fm, Damage);
    cmFmEmptyTrash: if CommanderRequestEmptyTrash(Fm^) then FmConfirmDialog(Wm, Fm, Damage);
    cmFmMkDir:
      begin
        DlgInit(Wm.FmDlg);
        Wm.FmDlg.CancelCmd := 2;
        DlgLabel(Wm.FmDlg, 8, 6, 'Назва нової теки:');
        DlgField(Wm.FmDlg, 8, 18, 152, '');
        DlgButton(Wm.FmDlg, 20, 36, 60, 'Створити', 1, True);
        DlgButton(Wm.FmDlg, 88, 36, 60, 'Скасувати', 2, False);
        Wm.FmDlg.Focus := 1;
        FmOpenDialog(Wm, Fm, 2, 168, 54, 'Нова тека', Damage);
      end;
    cmFmUndo:
      { Undo повертає Boolean із самого початку - просто ніхто не дивився.
        Коли скасовувати нічого, команда мовчала, і це виглядало як
        "нічого не сталося". Тепер кажемо про це в смузі підсумку. }
      if not CommanderUndo(Fm^) then
        Fm^.LastFailText := 'немає що скасовувати'
      else
        Fm^.LastFailText := '';
    cmFmSwap: CommanderSwitchPanel(Fm^);
    cmFmUp: CommanderUp(Fm^, Fm^.Active);
  else
    Ok := False;
  end;
  if Ok then
  begin
    I := FmCommanderIndex(Wm, Fm);
    if I >= 0 then
      RgnAddRect(Damage, WinExtent(Wm.Win[I]));
  end;
end;

procedure WmFmTake(var Wm: TWm; var Damage: TRegion);
var
  I, R: LongInt;
  Fm: PCommander;
begin
  if Wm.FmId = 0 then
    Exit;
  I := WinIndexById(Wm, Wm.FmId);
  if I < 0 then
  begin
    Wm.FmId := 0;
    Exit;
  end;
  R := DlgTakeResult(Wm.FmDlg);
  if R < 0 then
    Exit;
  Fm := Wm.FmTarget;
  if R = 1 then
  begin
    if Wm.FmMode = 1 then
      CommanderConfirm(Fm^)
    else if Wm.FmMode = 2 then
      if CommanderRequestMkDir(Fm^, DlgFieldText(Wm.FmDlg, 1)) then
        CommanderConfirm(Fm^);                     { сама назва в діалозі є підтвердженням }
  end
  else
    CommanderCancel(Fm^);
  RemoveWindow(Wm, I, Damage);
  Wm.FmId := 0;
  Wm.FmTarget := nil;
  I := FmCommanderIndex(Wm, Fm);
  if I >= 0 then
    RgnAddRect(Damage, WinExtent(Wm.Win[I]));
end;

procedure WmOpenCommander(var Wm: TWm; Fm: PCommander; const Title: string; var Damage: TRegion);
var
  I: LongInt;
begin
  I := FmCommanderIndex(Wm, Fm);
  if I >= 0 then
  begin
    if Wm.Win[I].Minimized then
      RestoreWindow(Wm, I, Damage)
    else
      Raise_(Wm, I, Damage);
    Exit;
  end;
  WmCommanderMenu(Wm, AppCommander);
  if WmAddCommander(Wm, 30, 24, 400, 200, Fm, Title, AppCommander) then
  begin
    RgnAddRect(Damage, WinExtent(Wm.Win[Wm.Count - 1]));
    RgnAddRect(Damage, MenuBarRect(Wm));
    if Wm.DockOpen then
      RgnAddRect(Damage, DockRect(Wm));
    if Wm.Count > 1 then
      RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 2]));
    WmMenuSync(Wm, Damage);
    WmMenuReload(Wm);
  end;
end;

function WmAddCommander(var Wm: TWm; X, Y, W, H: LongInt; Fm: PCommander; const Title: string; AppId: LongInt): Boolean;
begin
  WmAddCommander := WmAdd(Wm, X, Y, W, H, 8, Title, AppId);
  if WmAddCommander then
    Wm.Win[Wm.Count - 1].Fm := Fm;
end;

function WmCommanderKey(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
var
  Top: LongInt;
begin
  WmCommanderKey := False;
  Top := KeyTop(Wm);
  if (Top < 0) or (Wm.Win[Top].Fm = nil) then
    Exit;
  WmCommanderKey := CommanderKeyDown(Wm.Win[Top].Fm^, Key, Mods);
  if WmCommanderKey then
    RgnAddRect(Damage, WinExtent(Wm.Win[Top]));
end;

end.
