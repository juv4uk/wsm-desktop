{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_text: ширина рядка, обр╕зання з трикрапкою, розб╕р UTF-8.
  Малювання не перев╕ря╓ться - воно пише в кадр, а не поверта╓ значення. }
program vy_text_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_frame, vy_text;

const
  Long = 'Командер Налаштування Диспетчер Зерно Щиток ╤нсталятор Вишня';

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

function EndsWithDots(const S: string): Boolean;
begin
  Result := (Length(S) >= 3) and (Copy(S, Length(S) - 2, 3) = '...');
end;

var
  Pos, Cp: LongInt;
  Fitted: string;
begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Failures := 0;

  { 1. Порожн╕й рядок ма╓ нульову ширину. }
  Check(TextWidth('') = 0, 'ширина порожнього рядка - 0');

  { 2. Рядок, що вм╕ща╓ться, поверта╓ться без зм╕н. }
  Check(FitText('Вишня', 10000) = 'Вишня', 'короткий рядок не р╕жеться');

  { 3. Порожн╕й рядок не р╕жеться. }
  Check(FitText('', 10) = '', 'порожн╕й рядок не р╕жеться');

  { 4. Обр╕заний рядок не ширший за межу - головний ╕нвар╕ант. }
  Fitted := FitText(Long, 120);
  Check(TextWidth(Fitted) <= 120, 'обр╕заний рядок вм╕ща╓ться в межу');

  { 5. Обр╕заний рядок справд╕ коротший за ориг╕нал. }
  Check(Length(Fitted) < Length(Long), 'обр╕заний рядок коротший');

  { 6. Обр╕зання познача╓ться трикрапкою. }
  Check(EndsWithDots(Fitted), 'обр╕заний рядок к╕нча╓ться трикрапкою');

  { 7. Рядок, що р╕вно вм╕ща╓ться, не р╕жеться. }
  Check(FitText(Long, TextWidth(Long)) = Long, 'рядок на меж╕ не р╕жеться');

  { 8. Розб╕р UTF-8: позиц╕я просува╓ться, код точки ненульовий. }
  Pos := 1;
  Cp := NextCodePoint('Вишня', Pos);
  Check(Cp > 0, 'код першо╖ л╕тери додатний');
  Check(Pos > 1, 'позиц╕я просунулась п╕сля л╕тери');

  { 9. Л╕тера латинки ма╓ глиф ╕ додатну ширину. }
  Check(HasGlyph(Ord('A')), 'латинська A ма╓ глиф');
  Check(GlyphW(Ord('A')) > 0, 'ширина A додатна');

  WriteLn('vy_text selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
