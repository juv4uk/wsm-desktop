{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Вікно "Доступ агентів" (issue 1251): що дозволено агентові й вимикач агента.

  Винесено з vy_wm_settings: рівень призначає лише людина тут, агентового
  шляху зміни немає (vy_access, AccessSet з asGui). }
unit vy_wm_access;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_region, vy_wm_windows, vy_wm_core;

{ Сторінка "Доступ агентів" (issue 1251): що дозволено агентові. Рівень призначає лише
  людина тут; агентового шляху зміни немає (vy_access, AccessSet з asGui). }
procedure WmAccessOpen(var Wm: TWm; var Damage: TRegion);
procedure WmAccessTake(var Wm: TWm; var Damage: TRegion);

implementation

uses
  vy_ctrl, vy_access;

const
  AccessRightUa: array[TAgentRight] of string =
    ('Екран', 'Ввід', 'Вікна', 'Файли', 'Пакети', 'Налаштування', 'Служби', 'Мережа');
  AccessLevelUa: array[TAccessLevel] of string = ('Нічого', 'Читання', 'Питати', 'Усе');

procedure WmAccessOpen(var Wm: TWm; var Damage: TRegion);
var
  R: TAgentRight;
  L, M: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.AccessId, Damage) then
    Exit;
  DlgInit(Wm.AccessDlg);
  Wm.AccessDlg.CancelCmd := 2;
  if AgentProfile.Stopped then
    DlgLabel(Wm.AccessDlg, 8, 6, 'Агента зупинено')
  else
    DlgLabel(Wm.AccessDlg, 8, 6, 'Що дозволено агентові');
  L := DlgList(Wm.AccessDlg, 8, 18, 140, 84);
  for R := Low(TAgentRight) to High(TAgentRight) do
    DlgListAdd(Wm.AccessDlg, L, AccessRightUa[R] + ': ' + AccessLevelUa[AgentProfile.Level[R]]);
  Wm.AccessDlg.Ctl[L].Sel := Wm.AccessSel;
  M := DlgList(Wm.AccessDlg, 156, 18, 66, 44);
  DlgListAdd(Wm.AccessDlg, M, AccessLevelUa[alNone]);
  DlgListAdd(Wm.AccessDlg, M, AccessLevelUa[alRead]);
  DlgListAdd(Wm.AccessDlg, M, AccessLevelUa[alAsk]);
  DlgListAdd(Wm.AccessDlg, M, AccessLevelUa[alFull]);
  Wm.AccessDlg.Ctl[M].Sel := Ord(AgentProfile.Level[TAgentRight(Wm.AccessSel)]);
  DlgButton(Wm.AccessDlg, 8, 108, 72, 'Призначити', 1, True);
  DlgButton(Wm.AccessDlg, 86, 108, 72, 'Закрити', 2, False);
  if AgentProfile.Stopped then
    DlgButton(Wm.AccessDlg, 164, 108, 60, 'Пустити', 3, False)
  else
    DlgButton(Wm.AccessDlg, 164, 108, 60, 'Зупинити', 3, False);
  OpenDlgWindow(Wm, 232, 130, @Wm.AccessDlg, 'Доступ агентів', Wm.AccessId, Damage);
end;

procedure WmAccessTake(var Wm: TWm; var Damage: TRegion);
var
  I, Sel, Lvl: LongInt;
begin
  I := WinIndexById(Wm, Wm.AccessId);
  if I < 0 then
  begin
    Wm.AccessId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.AccessDlg) of
    1:
      begin
        Sel := Wm.AccessDlg.Ctl[1].Sel;
        Lvl := Wm.AccessDlg.Ctl[2].Sel;
        if (Sel >= 0) and (Sel < AgentRightCount) and (Lvl >= 0) and (Lvl <= Ord(High(TAccessLevel))) then
        begin
          { єдине місце, де профіль міняється: джерело завжди "інтерфейс" }
          AccessSet(AgentProfile, TAgentRight(Sel), TAccessLevel(Lvl), asGui);
          Wm.AccessSel := Sel;
          Wm.AccessApply := True;
        end;
        { перевідкриваємо, щоб у списку було видно нові рівні }
        RemoveWindow(Wm, I, Damage);
        Wm.AccessId := 0;
        WmAccessOpen(Wm, Damage);
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.AccessId := 0;
      end;
    3:
      begin
        { вимикач агента: одним жестом, рівні прав лишаються }
        AccessStop(AgentProfile, not AgentProfile.Stopped, asGui);
        Wm.AccessApply := True;
        RemoveWindow(Wm, I, Damage);
        Wm.AccessId := 0;
        WmAccessOpen(Wm, Damage);
      end;
  end;
end;

end.
