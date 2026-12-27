{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест vy_text: ширина рядка, обрізання з трикрапкою, розбір UTF-8.
  Малювання не перевіряється - воно пише в кадр, а не повертає значення. }
program vy_text_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_frame, vy_text;

const
  Long = 'Командер Налаштування Диспетчер Зерно Щиток Інсталятор Вишня';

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
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Failures := 0;

  { 1. Порожній рядок має нульову ширину. }
  Check(TextWidth('') = 0, 'ширина порожнього рядка - 0');

  { 2. Рядок, що вміщається, повертається без змін. }
  Check(FitText('Вишня', 10000) = 'Вишня', 'короткий рядок не ріжеться');

  { 3. Порожній рядок не ріжеться. }
  Check(FitText('', 10) = '', 'порожній рядок не ріжеться');

  { 4. Обрізаний рядок не ширший за межу - головний інваріант. }
  Fitted := FitText(Long, 120);
  Check(TextWidth(Fitted) <= 120, 'обрізаний рядок вміщається в межу');

  { 5. Обрізаний рядок справді коротший за оригінал. }
  Check(Length(Fitted) < Length(Long), 'обрізаний рядок коротший');

  { 6. Обрізання позначається трикрапкою. }
  Check(EndsWithDots(Fitted), 'обрізаний рядок кінчається трикрапкою');

  { 7. Рядок, що рівно вміщається, не ріжеться. }
  Check(FitText(Long, TextWidth(Long)) = Long, 'рядок на межі не ріжеться');

  { 8. Розбір UTF-8: позиція просувається, код точки ненульовий. }
  Pos := 1;
  Cp := NextCodePoint('Вишня', Pos);
  Check(Cp > 0, 'код першої літери додатний');
  Check(Pos > 1, 'позиція просунулась після літери');

  { 9. Літера латинки має глиф і додатну ширину. }
  Check(HasGlyph(Ord('A')), 'латинська A має глиф');
  Check(GlyphW(Ord('A')) > 0, 'ширина A додатна');

  WriteLn('vy_text selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
