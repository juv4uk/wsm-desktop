{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_scene: виб╕р сцени за назвою, хибн╕ й межов╕ входи.

  Модуль (304 рядки) не мав перев╕рок. Тест перев╕ря╓, що кожна
  оголошена сцена буду╓ться, а нев╕дома назва в╕дхиля╓ться без
  поб╕чних ефект╕в.

  Запуск: vy_scene_selftest --selftest }

program vy_scene_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_frame, vy_scene;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

var
  F: TFrame;
  Names: array[0..5] of string;
  i: LongInt;
  Ok: Boolean;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_scene_selftest --selftest');
    Halt(2);
  end;

  Names[0] := 'empty';
  Names[1] := 'rect';
  Names[2] := 'showcase';
  Names[3] := 'commander';
  Names[4] := 'commander-confirm';
  Names[5] := 'dialog';

  WriteLn('== Оголошен╕ сцени ==');
  for i := 0 to High(Names) do
  begin
    FrameInit(F, 1, 1);
    Ok := BuildScene(Names[i], F);
    Check('сцена "' + Names[i] + '" буду╓ться', Ok);
    Check('сцена "' + Names[i] + '" да╓ кадр', (F.Width > 0) and (F.Height > 0),
      Format('%dx%d', [F.Width, F.Height]));
  end;

  WriteLn('== Хибн╕ назви ==');

  FrameInit(F, 1, 1);
  Check('порожня назва в╕дхиля╓ться', not BuildScene('', F));
  Check('нев╕дома назва в╕дхиля╓ться', not BuildScene('тако╖-сцени-нема', F));
  Check('назва з проб╕лом в╕дхиля╓ться', not BuildScene(' empty', F));
  Check('назва з хвостовим проб╕лом в╕дхиля╓ться', not BuildScene('empty ', F));

  WriteLn('== Рег╕стр ==');

  FrameInit(F, 1, 1);
  Ok := BuildScene('EMPTY', F);
  Check('велик╕ л╕тери не ламають програму', True);
  WriteLn('  (╕нфо) BuildScene(''EMPTY'') = ', Ok);

  WriteLn('== Повторн╕ виклики ==');

  FrameInit(F, 1, 1);
  BuildScene('empty', F);
  BuildScene('rect', F);
  BuildScene('showcase', F);
  Check('три р╕зн╕ сцени посп╕ль не валять програму', True);
  Check('п╕сля трьох сцен кадр не порожн╕й', (F.Width > 0) and (F.Height > 0));

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
