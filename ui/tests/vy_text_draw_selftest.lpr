{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_text: повернене курсора на порожньому рядку.

  DrawText ╕ DrawTextDim ран╕ше повертали X - GlyphGap нав╕ть тод╕,
  коли н╕чого не малювали (PR #1483, #1494). Тут це заф╕ксовано,
  щоб дефект не повернувся.

  Запуск: vy_text_draw_selftest --selftest }

program vy_text_draw_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_frame, vy_text;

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
  R: LongInt;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_text_draw_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== DrawText ==');

  FrameInit(F, 40, 12);
  R := DrawText(F, 5, 2, '', True);
  Check('порожн╕й рядок поверта╓ X', R = 5, Format('%d', [R]));
  Check('порожн╕й рядок не малю╓ п╕ксел╕в', not FrameGet(F, 4, 2));

  FrameInit(F, 40, 12);
  R := DrawText(F, 0, 0, '', True);
  Check('порожн╕й рядок на нул╕ поверта╓ 0', R = 0, Format('%d', [R]));

  FrameInit(F, 40, 12);
  R := DrawText(F, 5, 2, 'A', True);
  Check('непорожн╕й рядок зсува╓ курсор праворуч', R > 5,
    Format('%d', [R]));
  Check('непорожн╕й рядок поверта╓ X + TextWidth',
    R = 5 + TextWidth('A'), Format('%d проти %d', [R, 5 + TextWidth('A')]));

  WriteLn('== DrawTextDim ==');

  FrameInit(F, 40, 12);
  R := DrawTextDim(F, 5, 2, '');
  Check('порожн╕й рядок поверта╓ X', R = 5, Format('%d', [R]));

  FrameInit(F, 40, 12);
  R := DrawTextDim(F, 0, 0, '');
  Check('порожн╕й рядок на нул╕ поверта╓ 0', R = 0, Format('%d', [R]));

  FrameInit(F, 40, 12);
  R := DrawTextDim(F, 5, 2, 'A');
  Check('непорожн╕й рядок поверта╓ X + TextWidth',
    R = 5 + TextWidth('A'), Format('%d проти %d', [R, 5 + TextWidth('A')]));

  WriteLn('== Узгоджен╕сть ╕з TextWidth ==');

  FrameInit(F, 40, 12);
  Check('TextWidth порожнього дор╕вню╓ 0', TextWidth('') = 0,
    Format('%d', [TextWidth('')]));

  FrameInit(F, 40, 12);
  R := DrawText(F, 3, 3, 'АБ', True);
  Check('кирилиця: курсор = X + TextWidth',
    R = 3 + TextWidth('АБ'), Format('%d проти %d', [R, 3 + TextWidth('АБ')]));

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
