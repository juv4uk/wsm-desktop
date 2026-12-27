{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Знімок сцени для швидкої перевірки на хості: shot <сцена> <файл.pbm>. Сцени: dash, icons, settings. }
program shot;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  SysUtils, vy_region, vy_frame, vy_out, vy_wm, vy_wm_pages, vy_wm_settings, cwstring, vy_wm_paint, vy_wm_core;

var
  Wm: TWm;
  F: TFrame;
  Dmg: TRegion;
  W, H: LongInt;
  Scene, Err: string;
begin
  if ParamCount < 2 then
  begin
    WriteLn('shot <dash|icons|settings> <файл.pbm>');
    Halt(2);
  end;
  Scene := ParamStr(1);
  if Scene = 'icons' then
  begin
    W := 960;
    H := 540;
  end
  else
  begin
    W := 480;
    H := 270;
  end;
  WmInit(Wm, W, H);
  FrameInit(F, W, H);
  Wm.IconsShown := True;
  Wm.BgMode := 1;
  SetLength(Dmg, 0);
  if Scene = 'dash' then
    WmDashOpen(Wm, Dmg)
  else if Scene = 'settings' then
    WmSettingsOpen(Wm, Dmg)
  else if Scene <> 'icons' then
  begin
    WriteLn('невідома сцена: ', Scene);
    Halt(2);
  end;
  WmPaintAll(Wm, F);
  if FileExists(ParamStr(2)) then
    DeleteFile(ParamStr(2));
  Err := WritePbm(F, ParamStr(2));
  if Err <> '' then
  begin
    WriteLn(Err);
    Halt(1);
  end;
end.
