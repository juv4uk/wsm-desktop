{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Вікно "Екран" (ADR 0018) і вікно підтвердження після зміни екрана: полотно,
  масштаб і гасіння після простою.

  Винесено з vy_wm_settings: менеджер вікон кличе WmScreenOpen і
  WmScreenConfirm*, тож їм своє місце. }
unit vy_wm_screen;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_region, vy_wm_menu, vy_wm_dock, vy_wm_windows, vy_wm_core;

{ Вікно "Екран" (ADR 0018): полотно й масштаб. "Застосувати" ставить Wm.ScreenApply, решту робить
  оболонка (вона знає справжній екран). Cfg це поточний вибір, щоб показати його в списках. }
procedure WmScreenOpen(var Wm: TWm; var Damage: TRegion);
procedure WmScreenTake(var Wm: TWm; var Damage: TRegion);
{ Після зміни екрана: вікно "Лишити цей вигляд?" зі зворотним відліком. Безпечне значення (Enter, Esc)
  повертає попередній вигляд, бо людина могла обрати те, на чому нічого не видно. }
procedure WmScreenConfirmOpen(var Wm: TWm; Seconds: LongInt; var Damage: TRegion);
procedure WmScreenConfirmTick(var Wm: TWm; Seconds: LongInt; var Damage: TRegion);
{ Закриває вікно, якщо воно є (час вийшов). }
procedure WmScreenConfirmClose(var Wm: TWm; var Damage: TRegion);
{ 1 лишити, 2 повернути, -1 ще нічого; після відповіді вікно закрито. }
function WmScreenConfirmTake(var Wm: TWm; var Damage: TRegion): LongInt;

implementation

uses
  vy_os, vy_ctrl, vy_screen, vy_idle;

procedure WmScreenOpen(var Wm: TWm; var Damage: TRegion);
var
  I, Cv, Sc, K, Id: LongInt;
begin
  I := WinIndexById(Wm, Wm.ScrId);
  if I >= 0 then
  begin
    if Wm.Win[I].Minimized then
      RestoreWindow(Wm, I, Damage)
    else
      Raise_(Wm, I, Damage);
    Exit;
  end;
  DlgInit(Wm.ScrDlg);
  Wm.ScrDlg.CancelCmd := 2;
  DlgLabel(Wm.ScrDlg, 8, 6, 'Полотно');
  Cv := DlgList(Wm.ScrDlg, 8, 16, 150, 34);
  for K := 0 to CanvasCount - 1 do
    DlgListAdd(Wm.ScrDlg, Cv, CanvasNames[K]);
  Wm.ScrDlg.Ctl[Cv].Sel := ScreenCfg.Canvas;
  DlgLabel(Wm.ScrDlg, 8, 56, 'Масштаб');
  Sc := DlgList(Wm.ScrDlg, 8, 66, 150, 54);
  for K := 0 to ScaleSelCount - 1 do
    DlgListAdd(Wm.ScrDlg, Sc, ScaleSelName(K));
  Wm.ScrDlg.Ctl[Sc].Sel := ScreenCfg.ScaleSel;
  DlgButton(Wm.ScrDlg, 8, 184, 72, 'Застосувати', 1, True);
  DlgButton(Wm.ScrDlg, 86, 184, 72, 'Закрити', 2, False);
  { після кнопок: номери попередніх елементів не міняються }
  DlgLabel(Wm.ScrDlg, 8, 124, 'Гасити після простою');
  Id := DlgList(Wm.ScrDlg, 8, 134, 150, 44);
  DlgListAdd(Wm.ScrDlg, Id, 'Ніколи');
  for K := 1 to IdleChoiceCount - 1 do
  begin
    DlgListAdd(Wm.ScrDlg, Id, OsIntToStr(IdleChoices[K]) + ' хв');
    if IdleChoices[K] = IdleMinutes then
      Wm.ScrDlg.Ctl[Id].Sel := K;
  end;
  if WmAddDialog(Wm, (Wm.ScreenW - 176) div 2, (Wm.ScreenH - 218) div 2, 174, 206,
                 @Wm.ScrDlg, 'Екран', 0) then
  begin
    Wm.ScrId := Wm.Win[Wm.Count - 1].Id;
    RgnAddRect(Damage, WinExtent(Wm.Win[Wm.Count - 1]));
    RgnAddRect(Damage, MenuBarRect(Wm));
    if Wm.DockOpen then
      RgnAddRect(Damage, DockRect(Wm));
    if Wm.Count > 1 then
      RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 2]));
    WmMenuSync(Wm, Damage);
  end;
end;

procedure WmScreenTake(var Wm: TWm; var Damage: TRegion);
var
  I, Cv, Sc, K: LongInt;
begin
  I := WinIndexById(Wm, Wm.ScrId);
  if I < 0 then
  begin
    Wm.ScrId := 0;
    Exit;
  end;
  Cv := Wm.ScrDlg.Ctl[1].Sel;
  Sc := Wm.ScrDlg.Ctl[3].Sel;
  case DlgTakeResult(Wm.ScrDlg) of
    1:
      begin
        if (Cv >= 0) and (Cv < CanvasCount) and (Sc >= 0) and (Sc < ScaleSelCount) then
        begin
          { підтвердження потрібне лише коли міняється сам вигляд }
          if (Cv <> ScreenCfg.Canvas) or (Sc <> ScreenCfg.ScaleSel) then
          begin
            Wm.ScreenCanvas := Cv;
            Wm.ScreenScale := Sc;
            Wm.ScreenApply := True;
          end;
          K := Wm.ScrDlg.Ctl[7].Sel;
          if (K >= 0) and (K < IdleChoiceCount) then
            IdleMinutes := IdleChoices[K];
        end;
        RemoveWindow(Wm, I, Damage);
        Wm.ScrId := 0;
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.ScrId := 0;
      end;
  end;
end;

function ConfText(Seconds: LongInt): string;
begin
  ConfText := 'Повернення через ' + OsIntToStr(Seconds) + ' с';
end;

procedure WmScreenConfirmOpen(var Wm: TWm; Seconds: LongInt; var Damage: TRegion);
var
  Back: LongInt;
begin
  if WinIndexById(Wm, Wm.ConfId) >= 0 then
    Exit;
  DlgInit(Wm.ConfDlg);
  Wm.ConfDlg.CancelCmd := 2;
  DlgLabel(Wm.ConfDlg, 8, 6, 'Лишити цей вигляд екрана?');
  DlgLabel(Wm.ConfDlg, 8, 18, ConfText(Seconds));
  DlgButton(Wm.ConfDlg, 8, 34, 70, 'Лишити', 1, False);
  Back := DlgButton(Wm.ConfDlg, 84, 34, 70, 'Повернути', 2, True);
  Wm.ConfDlg.Focus := Back;
  if WmAddDialog(Wm, (Wm.ScreenW - 172) div 2, (Wm.ScreenH - 72) div 2, 170, 60,
                 @Wm.ConfDlg, 'Екран', 0) then
  begin
    Wm.ConfId := Wm.Win[Wm.Count - 1].Id;
    RgnAddRect(Damage, WinExtent(Wm.Win[Wm.Count - 1]));
    RgnAddRect(Damage, MenuBarRect(Wm));
    if Wm.Count > 1 then
      RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 2]));
  end;
end;

procedure WmScreenConfirmTick(var Wm: TWm; Seconds: LongInt; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.ConfId);
  if I < 0 then
    Exit;
  Wm.ConfDlg.Ctl[1].Text := ConfText(Seconds);
  RgnAddRect(Damage, WinExtent(Wm.Win[I]));
end;

procedure WmScreenConfirmClose(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.ConfId);
  if I >= 0 then
    RemoveWindow(Wm, I, Damage);
  Wm.ConfId := 0;
end;

function WmScreenConfirmTake(var Wm: TWm; var Damage: TRegion): LongInt;
begin
  WmScreenConfirmTake := -1;
  if WinIndexById(Wm, Wm.ConfId) < 0 then
  begin
    Wm.ConfId := 0;
    Exit;
  end;
  WmScreenConfirmTake := DlgTakeResult(Wm.ConfDlg);
  if WmScreenConfirmTake >= 0 then
    WmScreenConfirmClose(Wm, Damage)
  else
    WmScreenConfirmTake := -1;
end;

end.
