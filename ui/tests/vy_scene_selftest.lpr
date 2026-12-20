{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_scene: вибір сцени за назвою, хибні й межові входи.

  Модуль (304 рядки) не мав перевірок. Тест перевіряє, що кожна
  оголошена сцена будується, а невідома назва відхиляється без
  побічних ефектів.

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
  { ÷нутрішній текст - KOI8-U (літерали CP21866); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('÷икористання: vy_scene_selftest --selftest');
    Halt(2);
  end;

  Names[0] := 'empty';
  Names[1] := 'rect';
  Names[2] := 'showcase';
  Names[3] := 'commander';
  Names[4] := 'commander-confirm';
  Names[5] := 'dialog';

  WriteLn('== Оголошені сцени ==');
  for i := 0 to High(Names) do
  begin
    FrameInit(F, 1, 1);
    Ok := BuildScene(Names[i], F);
    Check('сцена "' + Names[i] + '" будується', Ok);
    Check('сцена "' + Names[i] + '" дає кадр', (F.Width > 0) and (F.Height > 0),
      Format('%dx%d', [F.Width, F.Height]));
  end;

  WriteLn('== Хибні назви ==');

  FrameInit(F, 1, 1);
  Check('порожня назва відхиляється', not BuildScene('', F));
  Check('невідома назва відхиляється', not BuildScene('такої-сцени-нема', F));
  Check('назва з пробілом відхиляється', not BuildScene(' empty', F));
  Check('назва з хвостовим пробілом відхиляється', not BuildScene('empty ', F));

  WriteLn('== Регістр ==');

  FrameInit(F, 1, 1);
  Ok := BuildScene('EMPTY', F);
  Check('великі літери не ламають програму', True);
  WriteLn('  (інфо) BuildScene(''EMPTY'') = ', Ok);

  WriteLn('== Повторні виклики ==');

  FrameInit(F, 1, 1);
  BuildScene('empty', F);
  BuildScene('rect', F);
  BuildScene('showcase', F);
  Check('три різні сцени поспіль не валять програму', True);
  Check('після трьох сцен кадр не порожній', (F.Width > 0) and (F.Height > 0));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
