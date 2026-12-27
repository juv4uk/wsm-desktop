{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Вікна "Зерно" й "Кадр": зерно світу з найближчими зорями та мірило часу кадру.

  Винесено з vy_wm, щоб менеджер вікон не ріс разом із кожним таким вікном.
  Типи беремо з vy_wm_types, а хелпери вікон (RaiseIfOpen, OpenDlgWindow,
  RemoveWindow, WinIndexById, WmGoTo, WmZoomBy) — з vy_wm у реалізації.
}
unit vy_wm_panels;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_region, vy_wm_star, vy_wm_windows, vy_wm_core;

{ Сторінка "Зерно": зерно світу, найближчі зорі, перейти до зорі, ближче й далі. }
procedure WmSeedOpen(var Wm: TWm; var Damage: TRegion);
procedure WmSeedTake(var Wm: TWm; var Damage: TRegion);
{ Сторінка "Кадр": скільки коштує кадр (малювання й виведення), див. vy_frametime. }
procedure WmFrameOpen(var Wm: TWm; var Damage: TRegion);
procedure WmFrameTake(var Wm: TWm; var Damage: TRegion);

implementation

uses
  vy_wm, vy_ctrl, vy_os, vy_frametime, vy_seed, vy_galaxy;

procedure WmFrameOpen(var Wm: TWm; var Damage: TRegion);
const
  { Типізовані сталі, а не голі літерали: інакше FPC зводить доданок до
    UnicodeString і попереджає про неявне перетворення. }
  TxtMeasured: string = 'Виміряно кадрів: ';
  TxtLast: string = 'Останній: ';
  TxtAvg: string = 'Середній: ';
  TxtMax: string = 'Найгірший: ';
  TxtOver: string = 'Понад ';
  TxtColon: string = ': ';
  TxtOf: string = ' з ';
  TxtRing: string = 'Вікно: останні ';
  TxtFrames: string = ' кадрів';
var
  L: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.FrmId, Damage) then
    Exit;
  DlgInit(Wm.FrmDlg);
  Wm.FrmDlg.CancelCmd := 2;
  DlgLabel(Wm.FrmDlg, 8, 6, 'Час кадру (малювання й виведення)');
  L := DlgList(Wm.FrmDlg, 8, 16, 190, 64);
  DlgListAdd(Wm.FrmDlg, L, TxtMeasured + OsIntToStr(FtTotal));
  DlgListAdd(Wm.FrmDlg, L, TxtLast + FtMs(FtLast));
  DlgListAdd(Wm.FrmDlg, L, TxtAvg + FtMs(FtAvg));
  DlgListAdd(Wm.FrmDlg, L, TxtMax + FtMs(FtMax));
  DlgListAdd(Wm.FrmDlg, L, TxtOver + FtMs(FtBudgetUs) + TxtColon + OsIntToStr(FtOver) + TxtOf + OsIntToStr(FtCount));
  DlgListAdd(Wm.FrmDlg, L, TxtRing + OsIntToStr(FtRing) + TxtFrames);
  DlgButton(Wm.FrmDlg, 8, 86, 60, 'Оновити', 1, True);
  DlgButton(Wm.FrmDlg, 72, 86, 60, 'Скинути', 3, False);
  DlgButton(Wm.FrmDlg, 136, 86, 62, 'Закрити', 2, False);
  OpenDlgWindow(Wm, 214, 116, @Wm.FrmDlg, 'Кадр', Wm.FrmId, Damage);
end;

procedure WmFrameTake(var Wm: TWm; var Damage: TRegion);
var
  I, R: LongInt;
begin
  I := WinIndexById(Wm, Wm.FrmId);
  if I < 0 then
  begin
    Wm.FrmId := 0;
    Exit;
  end;
  R := DlgTakeResult(Wm.FrmDlg);
  case R of
    1, 3:
      begin
        if R = 3 then
          FtReset;
        RemoveWindow(Wm, I, Damage);          { перечитати числа }
        Wm.FrmId := 0;
        WmFrameOpen(Wm, Damage);
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.FrmId := 0;
      end;
  end;
end;



procedure WmSeedOpen(var Wm: TWm; var Damage: TRegion);
var
  L, K: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.SeedId, Damage) then
    Exit;
  Wm.SeedNearN := SeedNearest(Wm.CamX, Wm.CamY, Wm.SeedNear);
  DlgInit(Wm.SeedDlg);
  Wm.SeedDlg.CancelCmd := 2;
  DlgLabel(Wm.SeedDlg, 8, 6, 'Зерно світу (число)');
  DlgField(Wm.SeedDlg, 8, 16, 150, OsIntToStr(SeedValue));
  DlgLabel(Wm.SeedDlg, 8, 34, 'Найближчі зорі');
  L := DlgList(Wm.SeedDlg, 8, 44, 150, 84);
  if Wm.SeedNearN = 0 then
    DlgListAdd(Wm.SeedDlg, L, 'Поблизу зір немає');
  for K := 0 to Wm.SeedNearN - 1 do
    DlgListAdd(Wm.SeedDlg, L, SeedLine(Wm.SeedNear[K], Wm.CamX, Wm.CamY));
  DlgButton(Wm.SeedDlg, 8, 134, 72, 'Застосувати', 1, True);
  DlgButton(Wm.SeedDlg, 86, 134, 72, 'Перейти', 3, False);
  DlgButton(Wm.SeedDlg, 8, 150, 72, 'Ближче', 4, False);
  DlgButton(Wm.SeedDlg, 86, 150, 72, 'Далі', 5, False);
  DlgButton(Wm.SeedDlg, 8, 166, 72, 'Закрити', 2, False);
  OpenDlgWindow(Wm, 174, 190, @Wm.SeedDlg, 'Зерно', Wm.SeedId, Damage);
end;

procedure WmSeedTake(var Wm: TWm; var Damage: TRegion);
var
  I, Sel, Err: LongInt;
  V: Int64;
begin
  I := WinIndexById(Wm, Wm.SeedId);
  if I < 0 then
  begin
    Wm.SeedId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.SeedDlg) of
    1:
      begin
        Val(OsTrim(DlgFieldText(Wm.SeedDlg, 1)), V, Err);
        if (Err = 0) and SeedApply(V) then
        begin
          Wm.SeedDirty := True;
          RgnAddRect(Damage, MakeRect(0, MenuBarH, Wm.ScreenW, Wm.ScreenH));
        end;
        RemoveWindow(Wm, I, Damage);          { список зір перерахувати за новим зерном }
        Wm.SeedId := 0;
        WmSeedOpen(Wm, Damage);
      end;
    3:
      begin
        Sel := Wm.SeedDlg.Ctl[3].Sel;
        if (Sel >= 0) and (Sel < Wm.SeedNearN) then
        begin
          if Wm.BgMode <> bgGalaxy then
            Exit;
          WmGoTo(Wm, Wm.SeedNear[Sel].WX, Wm.SeedNear[Sel].WY, 2, Damage);
          I := WinIndexById(Wm, Wm.SeedId);
          if I >= 0 then
          begin
            RemoveWindow(Wm, I, Damage);
            Wm.SeedId := 0;
            WmSeedOpen(Wm, Damage);
          end;
        end;
      end;
    4: WmZoomBy(Wm, -3, Damage);
    5: WmZoomBy(Wm, 3, Damage);
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.SeedId := 0;
      end;
  end;
end;


end.
