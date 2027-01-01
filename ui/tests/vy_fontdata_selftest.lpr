{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперевірка даних шрифту "Вишнева" (ui/src/vy_fontdata.pas).

  Файл згенерований ui/tools/gen_font.py, тож людина його не читає.
  Ця перевірка ловить саме те, що генератор може зламати мовчки:

    - масиви розійшлися з GlyphCount (додали гліф, забули константу);
    - коди перестали зростати (дубль або неправильний порядок);
    - зникла українська літера - шрифт без неї не шрифт "Вишні";
    - гліф став порожнім (недописаний рядок у джерелі);
    - ширина нульова (гліф невидимий).

  Кожна перевірка без відповідного рядка даних червона.
}

program vy_fontdata_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  vy_fontdata;

var
  Failures: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean);
begin
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name);
    Inc(Failures);
  end;
end;

function HasCode(Code: LongInt): Boolean;
var
  I: LongInt;
begin
  for I := 0 to GlyphCount - 1 do
    if GlyphCode[I] = Code then
    begin
      HasCode := True;
      Exit;
    end;
  HasCode := False;
end;

{ Гліф порожній, якщо всі FontCellH байтів нульові. }
function GlyphIsBlank(Index: LongInt): Boolean;
var
  R: LongInt;
begin
  for R := 0 to FontCellH - 1 do
    if GlyphBits[Index * FontCellH + R] <> 0 then
    begin
      GlyphIsBlank := False;
      Exit;
    end;
  GlyphIsBlank := True;
end;

var
  I: LongInt;
  StrictlyIncreasing: Boolean;
  BlankCount: LongInt;
  SpaceIndex: LongInt;
  MinWidth, MaxWidth: LongInt;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  { 1. Масиви збігаються з константою. }
  Check('GlyphCode має рівно GlyphCount елементів',
    Length(GlyphCode) = GlyphCount);
  Check('GlyphWidth має рівно GlyphCount елементів',
    Length(GlyphWidth) = GlyphCount);
  Check('GlyphBits має GlyphCount * FontCellH байтів',
    Length(GlyphBits) = GlyphCount * FontCellH);

  { 2. Коди строго зростають - без дублів і без перестановок. }
  StrictlyIncreasing := True;
  for I := 1 to GlyphCount - 1 do
    if GlyphCode[I] <= GlyphCode[I - 1] then
      StrictlyIncreasing := False;
  Check('коди гліфів строго зростають (без дублів)', StrictlyIncreasing);

  { 3. Українська абетка на місці. Без цих літер шрифт не наш. }
  Check('є українська і (U+0456)', HasCode($0456));
  Check('є українська ї (U+0457)', HasCode($0457));
  Check('є українська є (U+0454)', HasCode($0454));
  Check('є українська ґ (U+0491)', HasCode($0491));
  Check('є апостроф-лапка (U+2019)', HasCode($2019));

  { 4. Порожній гліф має бути рівно один - пробіл. }
  BlankCount := 0;
  SpaceIndex := -1;
  for I := 0 to GlyphCount - 1 do
  begin
    if GlyphCode[I] = $0020 then
      SpaceIndex := I;
    if GlyphIsBlank(I) then
      Inc(BlankCount);
  end;
  Check('пробіл (U+0020) є в наборі', SpaceIndex >= 0);
  Check('порожній гліф рівно один', BlankCount = 1);
  Check('порожній гліф - це пробіл',
    (SpaceIndex >= 0) and GlyphIsBlank(SpaceIndex));

  { 5. Жоден видимий гліф не порожній. }
  BlankCount := 0;
  for I := 0 to GlyphCount - 1 do
    if (GlyphCode[I] <> $0020) and GlyphIsBlank(I) then
      Inc(BlankCount);
  Check('усі не-пробільні гліфи мають хоч один непорожній рядок',
    BlankCount = 0);

  { 6. Ширини в межах комірки. }
  MinWidth := 255;
  MaxWidth := 0;
  for I := 0 to GlyphCount - 1 do
  begin
    if GlyphWidth[I] < MinWidth then
      MinWidth := GlyphWidth[I];
    if GlyphWidth[I] > MaxWidth then
      MaxWidth := GlyphWidth[I];
  end;
  Check('немає гліфів нульової ширини', MinWidth > 0);
  Check('ширина не перевищує комірку', MaxWidth <= 8);

  if Failures = 0 then
  begin
    WriteLn('RESULT: PASS');
    WriteLn('WSM_FONTDATA_SELFTEST_OK');
    Halt(0);
  end;
  WriteLn('RESULT: FAIL ', Failures);
  Halt(1);
end.
