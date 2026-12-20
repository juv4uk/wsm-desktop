{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест системних гліфів WSM: межі, розміри, видимість та інверсія. }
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
  { ÷нутрішній текст - KOI8-U (літерали CP21866); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount <> 0) and ((ParamCount <> 2) or (ParamStr(1) <> '--preview')) then
  begin
    WriteLn('÷икористання: vy_devicons_selftest [--preview ШЛЯХ]');
    Halt(2);
  end;

  Failures := 0;
  Check('рівно дванадцять системних гліфів', DevIconCount = 12);
  Check('розмір полотна 32', DevIconSize = 32);
  Check('індекс поза межами порожній', DevIconName(-1) = '');
  Check('індекс за межею порожній', DevIconName(DevIconCount) = '');
  Check('є процесор', DevIconName(DevIconCpu) = 'Процесор');
  Check('є оперативна пам''ять', DevIconName(DevIconMemory) = 'Пам''ять');
  Check('є графічний адаптер', DevIconName(DevIconGraphics) = 'Графіка');
  Check('є USB', DevIconName(DevIconUsb) = 'USB');

  for I := 0 to DevIconCount - 1 do
  begin
    Check('є назва ' + IntToStr(I), DevIconName(I) <> '');
    FrameInit(F, DevIconSize, DevIconSize);
    DrawDevIcon(F, 0, 0, I, False);
    BlackPixels := 0;
    for Y := 0 to DevIconSize - 1 do
      for X := 0 to DevIconSize - 1 do
        if FrameGet(F, X, Y) then
          Inc(BlackPixels);
    Check('гліф ' + IntToStr(I) + ' не порожній', BlackPixels > 12);
    Check('гліф ' + IntToStr(I) + ' не залив усе полотно', BlackPixels < 500);
  end;

  { Значок із відступом не торкається зовнішнього 2-піксельного поля. }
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
    Check('гліф ' + IntToStr(I) + ' не виходить за межі полотна', BlackPixels = 0);
  end;

  FrameInit(F, DevIconSize + 4, DevIconSize + 4);
  DrawDevIcon(F, 2, 2, DevIconNetwork, False);
  Check('малювання має зміщення 2,2', FrameGet(F, 22, 18));
  Check('поза значком фон не змінюється', not FrameGet(F, 0, 0));

  FrameInit(F, DevIconSize, DevIconSize);
  FillRect(F, 0, 0, DevIconSize, DevIconSize, PatBlack);
  DrawDevIcon(F, 0, 0, DevIconPower, True);
  WhitePixels := 0;
  for Y := 0 to DevIconSize - 1 do
    for X := 0 to DevIconSize - 1 do
      if not FrameGet(F, X, Y) then
        Inc(WhitePixels);
  Check('інверсний гліф малює світлі пікселі', WhitePixels > 12);

  { Одне PBM-полотно для візуального огляду всієї серії: 4 колонки x 3 рядки. }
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

  WriteLn('Перевірок завершено; збоїв: ', Failures);
  Halt(Failures);
end.
