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

{$mode objfpc}{$H+}{$codepage UTF8}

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
  { 1. Масиви зб╕гаються з константою. }
  Check('GlyphCode '#$CD#$C1#$A4' '#$D2#$A6#$D7#$CE#$CF' GlyphCount '#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$A6#$D7'',
    Length(GlyphCode) = GlyphCount);
  Check('GlyphWidth '#$CD#$C1#$A4' '#$D2#$A6#$D7#$CE#$CF' GlyphCount '#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$A6#$D7'',
    Length(GlyphWidth) = GlyphCount);
  Check('GlyphBits '#$CD#$C1#$A4' GlyphCount * FontCellH '#$C2#$C1#$CA#$D4#$A6#$D7'',
    Length(GlyphBits) = GlyphCount * FontCellH);

  { 2. Коди строго зростають - без дубл╕в ╕ без перестановок. }
  StrictlyIncreasing := True;
  for I := 1 to GlyphCount - 1 do
    if GlyphCode[I] <= GlyphCode[I - 1] then
      StrictlyIncreasing := False;
  Check(#$CB#$CF#$C4#$C9' '#$C7#$CC#$A6#$C6#$A6#$D7' '#$D3#$D4#$D2#$CF#$C7#$CF' '#$DA#$D2#$CF#$D3#$D4#$C1#$C0#$D4#$D8' ('#$C2#$C5#$DA' '#$C4#$D5#$C2#$CC#$A6#$D7')', StrictlyIncreasing);

  { 3. Укра╖нська абетка на м╕сц╕. Без цих л╕тер шрифт не наш. }
  Check(#$A4' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$C1' '#$A6' (U+0456)', HasCode($0456));
  Check(#$A4' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$C1' '#$A7' (U+0457)', HasCode($0457));
  Check(#$A4' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$C1' '#$A4' (U+0454)', HasCode($0454));
  Check(#$A4' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$C1' '#$AD' (U+0491)', HasCode($0491));
  Check(#$A4' '#$C1#$D0#$CF#$D3#$D4#$D2#$CF#$C6'-'#$CC#$C1#$D0#$CB#$C1' (U+2019)', HasCode($2019));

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
  Check(#$D0#$D2#$CF#$C2#$A6#$CC' (U+0020) '#$A4' '#$D7' '#$CE#$C1#$C2#$CF#$D2#$A6'', SpaceIndex >= 0);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C7#$CC#$A6#$C6' '#$D2#$A6#$D7#$CE#$CF' '#$CF#$C4#$C9#$CE'', BlankCount = 1);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C7#$CC#$A6#$C6' - '#$C3#$C5' '#$D0#$D2#$CF#$C2#$A6#$CC'',
    (SpaceIndex >= 0) and GlyphIsBlank(SpaceIndex));

  { 5. Жоден видимий гл╕ф не порожн╕й. }
  BlankCount := 0;
  for I := 0 to GlyphCount - 1 do
    if (GlyphCode[I] <> $0020) and GlyphIsBlank(I) then
      Inc(BlankCount);
  Check(#$D5#$D3#$A6' '#$CE#$C5'-'#$D0#$D2#$CF#$C2#$A6#$CC#$D8#$CE#$A6' '#$C7#$CC#$A6#$C6#$C9' '#$CD#$C1#$C0#$D4#$D8' '#$C8#$CF#$DE' '#$CF#$C4#$C9#$CE' '#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'',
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
  Check(#$CE#$C5#$CD#$C1#$A4' '#$C7#$CC#$A6#$C6#$A6#$D7' '#$CE#$D5#$CC#$D8#$CF#$D7#$CF#$A7' '#$DB#$C9#$D2#$C9#$CE#$C9'', MinWidth > 0);
  Check(#$DB#$C9#$D2#$C9#$CE#$C1' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D7#$C9#$DD#$D5#$A4' '#$CB#$CF#$CD#$A6#$D2#$CB#$D5'', MaxWidth <= 8);

  if Failures = 0 then
  begin
    WriteLn('RESULT: PASS');
    WriteLn('WSM_FONTDATA_SELFTEST_OK');
    Halt(0);
  end;
  WriteLn('RESULT: FAIL ', Failures);
  Halt(1);
end.
