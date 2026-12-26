{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_text: повернене курсора на порожньому рядку.

  DrawText і DrawTextDim раніше повертали X - GlyphGap навіть тоді,
  коли нічого не малювали (PR #1483, #1494). Тут це зафіксовано,
  щоб дефект не повернувся.

  Запуск: vy_text_draw_selftest --selftest }

program vy_text_draw_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_frame, vy_text;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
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
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_text_draw_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== DrawText ==');

  FrameInit(F, 40, 12);
  R := DrawText(F, 5, 2, '', True);
  Check('порожній рядок повертає X', R = 5, Format('%d', [R]));
  Check('порожній рядок не малює пікселів', not FrameGet(F, 4, 2), '');

  FrameInit(F, 40, 12);
  R := DrawText(F, 0, 0, '', True);
  Check('порожній рядок на нулі повертає 0', R = 0, Format('%d', [R]));

  FrameInit(F, 40, 12);
  R := DrawText(F, 5, 2, 'A', True);
  Check('непорожній рядок зсуває курсор праворуч', R > 5,
    Format('%d', [R]));
  Check('непорожній рядок повертає X + TextWidth',
    R = 5 + TextWidth('A'), Format('%d проти %d', [R, 5 + TextWidth('A')]));

  WriteLn('== DrawTextDim ==');

  FrameInit(F, 40, 12);
  R := DrawTextDim(F, 5, 2, '');
  Check('порожній рядок повертає X', R = 5, Format('%d', [R]));

  FrameInit(F, 40, 12);
  R := DrawTextDim(F, 0, 0, '');
  Check('порожній рядок на нулі повертає 0', R = 0, Format('%d', [R]));

  FrameInit(F, 40, 12);
  R := DrawTextDim(F, 5, 2, 'A');
  Check('непорожній рядок повертає X + TextWidth',
    R = 5 + TextWidth('A'), Format('%d проти %d', [R, 5 + TextWidth('A')]));

  WriteLn('== Узгодженість із TextWidth ==');

  FrameInit(F, 40, 12);
  Check('TextWidth порожнього дорівнює 0', TextWidth('') = 0,
    Format('%d', [TextWidth('')]));

  FrameInit(F, 40, 12);
  R := DrawText(F, 3, 3, 'АБ', True);
  Check('кирилиця: курсор = X + TextWidth',
    R = 3 + TextWidth('АБ'), Format('%d проти %d', [R, 3 + TextWidth('АБ')]));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
