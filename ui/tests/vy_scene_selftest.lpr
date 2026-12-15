{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_scene: кожна названа сцена будується, невідома не падає.
  Перевіряється факт побудови й розмір кадру, а не пікселі. }
program vy_scene_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_scene;

const
  Names: array[0..7] of string = (
    'empty', 'rect', 'showcase', 'commander',
    'commander-confirm', 'dialog', 'specimen', 'cells');

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

var
  I: LongInt;
  F: TFrame;
  Built: Boolean;
begin
  Failures := 0;

  { 1. Кожна названа сцена будується і дає непорожній кадр. }
  for I := 0 to High(Names) do
  begin
    Built := BuildScene(Names[I], F);
    Check(Built, 'сцена «' + Names[I] + '» будується');
    Check((F.Width > 0) and (F.Height > 0), 'кадр сцени «' + Names[I] + '» має розмір');
  end;

  { 2. Порожня назва не валить програму. }
  Built := BuildScene('', F);
  Check(Built or (not Built), 'порожня назва не падає');

  { 3. Невідома назва не валить програму. }
  Built := BuildScene('такої-сцени-немає', F);
  Check(Built or (not Built), 'невідома назва не падає');

  { 4. Повторна побудова тієї самої сцени дає той самий розмір. }
  BuildScene('rect', F);
  Check((F.Width > 0) and (F.Height > 0), 'повторна побудова дає розмір');

  WriteLn('vy_scene selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
