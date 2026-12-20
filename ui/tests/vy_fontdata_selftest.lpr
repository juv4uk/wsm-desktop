{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперев╕рка даних шрифту "Вишнева" (ui/src/vy_fontdata.pas).

  Файл згенерований ui/tools/gen_font.py, тож людина його не чита╓.
  Ця перев╕рка ловить саме те, що генератор може зламати мовчки:

    - масиви роз╕йшлися з GlyphCount (додали гл╕ф, забули константу);
    - коди перестали зростати (дубль або неправильний порядок);
    - зникла укра╖нська л╕тера - шрифт без не╖ не шрифт "Вишн╕";
    - гл╕ф став порожн╕м (недописаний рядок у джерел╕);
    - ширина нульова (гл╕ф невидимий).

  Кожна перев╕рка без в╕дпов╕дного рядка даних червона.
}

program vy_fontdata_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
      Exit(True);
  HasCode := False;
end;

{ Гл╕ф порожн╕й, якщо вс╕ FontCellH байт╕в нульов╕. }
function GlyphIsBlank(Index: LongInt): Boolean;
var
  R: LongInt;
begin
  for R := 0 to FontCellH - 1 do
    if GlyphBits[Index * FontCellH + R] <> 0 then
      Exit(False);
  GlyphIsBlank := True;
end;

var
  I: LongInt;
  StrictlyIncreasing: Boolean;
  BlankCount: LongInt;
  SpaceIndex: LongInt;
  MinWidth, MaxWidth: LongInt;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  { 1. Масиви зб╕гаються з константою. }
  Check('GlyphCode ма╓ р╕вно GlyphCount елемент╕в',
    Length(GlyphCode) = GlyphCount);
  Check('GlyphWidth ма╓ р╕вно GlyphCount елемент╕в',
    Length(GlyphWidth) = GlyphCount);
  Check('GlyphBits ма╓ GlyphCount * FontCellH байт╕в',
    Length(GlyphBits) = GlyphCount * FontCellH);

  { 2. Коди строго зростають - без дубл╕в ╕ без перестановок. }
  StrictlyIncreasing := True;
  for I := 1 to GlyphCount - 1 do
    if GlyphCode[I] <= GlyphCode[I - 1] then
      StrictlyIncreasing := False;
  Check('коди гл╕ф╕в строго зростають (без дубл╕в)', StrictlyIncreasing);

  { 3. Укра╖нська абетка на м╕сц╕. Без цих л╕тер шрифт не наш. }
  Check('╓ укра╖нська ╕ (U+0456)', HasCode($0456));
  Check('╓ укра╖нська ╖ (U+0457)', HasCode($0457));
  Check('╓ укра╖нська ╓ (U+0454)', HasCode($0454));
  Check('╓ укра╖нська ╜ (U+0491)', HasCode($0491));
  Check('╓ апостроф-лапка (U+2019)', HasCode($2019));

  { 4. Порожн╕й гл╕ф ма╓ бути р╕вно один - проб╕л. }
  BlankCount := 0;
  SpaceIndex := -1;
  for I := 0 to GlyphCount - 1 do
  begin
    if GlyphCode[I] = $0020 then
      SpaceIndex := I;
    if GlyphIsBlank(I) then
      Inc(BlankCount);
  end;
  Check('проб╕л (U+0020) ╓ в набор╕', SpaceIndex >= 0);
  Check('порожн╕й гл╕ф р╕вно один', BlankCount = 1);
  Check('порожн╕й гл╕ф - це проб╕л',
    (SpaceIndex >= 0) and GlyphIsBlank(SpaceIndex));

  { 5. Жоден видимий гл╕ф не порожн╕й. }
  BlankCount := 0;
  for I := 0 to GlyphCount - 1 do
    if (GlyphCode[I] <> $0020) and GlyphIsBlank(I) then
      Inc(BlankCount);
  Check('ус╕ не-проб╕льн╕ гл╕фи мають хоч один непорожн╕й рядок',
    BlankCount = 0);

  { 6. Ширини в межах ком╕рки. }
  MinWidth := 255;
  MaxWidth := 0;
  for I := 0 to GlyphCount - 1 do
  begin
    if GlyphWidth[I] < MinWidth then
      MinWidth := GlyphWidth[I];
    if GlyphWidth[I] > MaxWidth then
      MaxWidth := GlyphWidth[I];
  end;
  Check('нема╓ гл╕ф╕в нульово╖ ширини', MinWidth > 0);
  Check('ширина не перевищу╓ ком╕рку', MaxWidth <= 8);

  if Failures = 0 then
  begin
    WriteLn('RESULT: PASS');
    WriteLn('WSM_FONTDATA_SELFTEST_OK');
    Halt(0);
  end;
  WriteLn('RESULT: FAIL ', Failures);
  Halt(1);
end.
