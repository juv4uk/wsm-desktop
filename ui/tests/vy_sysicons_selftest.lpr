{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест системних гліфів WSM: межі, розміри, видимість та інверсія. }
program vy_sysicons_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_sysicons, vy_out;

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
  if (ParamCount <> 0) and ((ParamCount <> 2) or (ParamStr(1) <> '--preview')) then
  begin
    WriteLn('Використання: vy_sysicons_selftest [--preview ШЛЯХ]');
    Halt(2);
  end;

  Failures := 0;
  Check('рівно дванадцять системних гліфів', SysIconCount = 12);
  Check('розмір полотна 32', SysIconSize = 32);
  Check('індекс поза межами порожній', SysIconName(-1) = '');
  Check('індекс за межею порожній', SysIconName(SysIconCount) = '');
  Check('є процесор', SysIconName(SysIconCpu) = 'Процесор');
  Check('є оперативна пам’ять', SysIconName(SysIconMemory) = 'Пам’ять');
  Check('є графічний адаптер', SysIconName(SysIconGraphics) = 'Графіка');
  Check('є USB', SysIconName(SysIconUsb) = 'USB');

  for I := 0 to SysIconCount - 1 do
  begin
    Check('є назва ' + IntToStr(I), SysIconName(I) <> '');
    FrameInit(F, SysIconSize, SysIconSize);
    DrawSysIcon(F, 0, 0, I, False);
    BlackPixels := 0;
    for Y := 0 to SysIconSize - 1 do
      for X := 0 to SysIconSize - 1 do
        if FrameGet(F, X, Y) then
          Inc(BlackPixels);
    Check('гліф ' + IntToStr(I) + ' не порожній', BlackPixels > 12);
    Check('гліф ' + IntToStr(I) + ' не залив усе полотно', BlackPixels < 500);
  end;

  { Значок із відступом не торкається зовнішнього 2-піксельного поля. }
  for I := 0 to SysIconCount - 1 do
  begin
    FrameInit(F, SysIconSize + 4, SysIconSize + 4);
    DrawSysIcon(F, 2, 2, I, False);
    BlackPixels := 0;
    for Y := 0 to SysIconSize + 3 do
      for X := 0 to SysIconSize + 3 do
        if (X < 2) or (Y < 2) or (X >= SysIconSize + 2) or (Y >= SysIconSize + 2) then
          if FrameGet(F, X, Y) then
            Inc(BlackPixels);
    Check('гліф ' + IntToStr(I) + ' не виходить за межі полотна', BlackPixels = 0);
  end;

  FrameInit(F, SysIconSize + 4, SysIconSize + 4);
  DrawSysIcon(F, 2, 2, SysIconNetwork, False);
  Check('малювання має зміщення 2,2', FrameGet(F, 22, 18));
  Check('поза значком фон не змінюється', not FrameGet(F, 0, 0));

  FrameInit(F, SysIconSize, SysIconSize);
  FillRect(F, 0, 0, SysIconSize, SysIconSize, PatBlack);
  DrawSysIcon(F, 0, 0, SysIconPower, True);
  WhitePixels := 0;
  for Y := 0 to SysIconSize - 1 do
    for X := 0 to SysIconSize - 1 do
      if not FrameGet(F, X, Y) then
        Inc(WhitePixels);
  Check('інверсний гліф малює світлі пікселі', WhitePixels > 12);

  { Одне PBM-полотно для візуального огляду всієї серії: 4 колонки × 3 рядки. }
  if ParamCount = 2 then
  begin
    PreviewPath := ParamStr(2);
    FrameInit(Atlas, SysIconSize * 4, SysIconSize * 3);
    for I := 0 to SysIconCount - 1 do
      DrawSysIcon(Atlas, (I mod 4) * SysIconSize,
        (I div 4) * SysIconSize, I, False);
    Err := WritePbm(Atlas, PreviewPath);
    Check('створено PBM-прев’ю 4×3', Err = '', Err);
  end;

  WriteLn('Перевірок завершено; збоїв: ', Failures);
  Halt(Failures);
end.
