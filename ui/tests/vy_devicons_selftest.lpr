{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест системних гл╕ф╕в WSM: меж╕, розм╕ри, видим╕сть та ╕нверс╕я. }
program vy_devicons_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_frame, vy_devicons, vy_out;

var
  F, Atlas: TFrame;
  I, X, Y, BlackPixels, WhitePixels, Failures: LongInt;
  PreviewPath, Err: string;

procedure Check(const Name: string; Ok: Boolean);
begin
  if Ok then
    WriteLn('PASS ', Name)
  else
  begin
    WriteLn('FAIL ', Name);
    Inc(Failures);
  end;
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount <> 0) and ((ParamCount <> 2) or (ParamStr(1) <> '--preview')) then
  begin
    WriteLn('Використання: vy_devicons_selftest [--preview ШЛЯХ]');
    Halt(2);
  end;

  Failures := 0;
  Check('р╕вно дванадцять системних гл╕ф╕в', DevIconCount = 12);
  Check('розм╕р полотна 32', DevIconSize = 32);
  Check('╕ндекс поза межами порожн╕й', DevIconName(-1) = '');
  Check('╕ндекс за межею порожн╕й', DevIconName(DevIconCount) = '');
  Check('╓ процесор', DevIconName(DevIconCpu) = 'Процесор');
  Check('╓ оперативна пам''ять', DevIconName(DevIconMemory) = 'Пам''ять');
  Check('╓ граф╕чний адаптер', DevIconName(DevIconGraphics) = 'Граф╕ка');
  Check('╓ USB', DevIconName(DevIconUsb) = 'USB');

  for I := 0 to DevIconCount - 1 do
  begin
    Check('╓ назва ' + IntToStr(I), DevIconName(I) <> '');
    FrameInit(F, DevIconSize, DevIconSize);
    DrawDevIcon(F, 0, 0, I, False);
    BlackPixels := 0;
    for Y := 0 to DevIconSize - 1 do
      for X := 0 to DevIconSize - 1 do
        if FrameGet(F, X, Y) then
          Inc(BlackPixels);
    Check('гл╕ф ' + IntToStr(I) + ' не порожн╕й', BlackPixels > 12);
    Check('гл╕ф ' + IntToStr(I) + ' не залив усе полотно', BlackPixels < 500);
  end;

  { Значок ╕з в╕дступом не торка╓ться зовн╕шнього 2-п╕ксельного поля. }
  for I := 0 to DevIconCount - 1 do
  begin
    FrameInit(F, DevIconSize + 4, DevIconSize + 4);
    DrawDevIcon(F, 2, 2, I, False);
    BlackPixels := 0;
    for Y := 0 to DevIconSize + 3 do
      for X := 0 to DevIconSize + 3 do
        if (X < 2) or (Y < 2) or (X >= DevIconSize + 2) or (Y >= DevIconSize + 2) then
          if FrameGet(F, X, Y) then
            Inc(BlackPixels);
    Check('гл╕ф ' + IntToStr(I) + ' не виходить за меж╕ полотна', BlackPixels = 0);
  end;

  FrameInit(F, DevIconSize + 4, DevIconSize + 4);
  DrawDevIcon(F, 2, 2, DevIconNetwork, False);
  Check('малювання ма╓ зм╕щення 2,2', FrameGet(F, 22, 18));
  Check('поза значком фон не зм╕ню╓ться', not FrameGet(F, 0, 0));

  FrameInit(F, DevIconSize, DevIconSize);
  FillRect(F, 0, 0, DevIconSize, DevIconSize, PatBlack);
  DrawDevIcon(F, 0, 0, DevIconPower, True);
  WhitePixels := 0;
  for Y := 0 to DevIconSize - 1 do
    for X := 0 to DevIconSize - 1 do
      if not FrameGet(F, X, Y) then
        Inc(WhitePixels);
  Check('╕нверсний гл╕ф малю╓ св╕тл╕ п╕ксел╕', WhitePixels > 12);

  { Одне PBM-полотно для в╕зуального огляду вс╕╓╖ сер╕╖: 4 колонки x 3 рядки. }
  if ParamCount = 2 then
  begin
    PreviewPath := ParamStr(2);
    FrameInit(Atlas, DevIconSize * 4, DevIconSize * 3);
    for I := 0 to DevIconCount - 1 do
      DrawDevIcon(Atlas, (I mod 4) * DevIconSize,
        (I div 4) * DevIconSize, I, False);
    Err := WritePbm(Atlas, PreviewPath);
    Check('створено PBM-прев''ю 4x3', Err = '');
  end;

  WriteLn('Перев╕рок завершено; збо╖в: ', Failures);
  Halt(Failures);
end.
