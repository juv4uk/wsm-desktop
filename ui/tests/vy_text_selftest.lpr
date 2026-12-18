{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_text: ширина рядка, обр╕зання з трикрапкою, розб╕р UTF-8.
  Малювання не перев╕ря╓ться - воно пише в кадр, а не поверта╓ значення. }
program vy_text_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_text;

const
  Long = #$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2' '#$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$E4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2' '#$FA#$C5#$D2#$CE#$CF' '#$FD#$C9#$D4#$CF#$CB' '#$B6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2' '#$F7#$C9#$DB#$CE#$D1'';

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
  Failures := 0;

  { 1. Порожн╕й рядок ма╓ нульову ширину. }
  Check(TextWidth('') = 0, #$DB#$C9#$D2#$C9#$CE#$C1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$C7#$CF' '#$D2#$D1#$C4#$CB#$C1' - 0');

  { 2. Рядок, що вм╕ща╓ться, поверта╓ться без зм╕н. }
  Check(FitText(#$F7#$C9#$DB#$CE#$D1'', 10000) = #$F7#$C9#$DB#$CE#$D1'', #$CB#$CF#$D2#$CF#$D4#$CB#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$D2#$A6#$D6#$C5#$D4#$D8#$D3#$D1'');

  { 3. Порожн╕й рядок не р╕жеться. }
  Check(FitText('', 10) = '', #$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$D2#$A6#$D6#$C5#$D4#$D8#$D3#$D1'');

  { 4. Обр╕заний рядок не ширший за межу - головний ╕нвар╕ант. }
  Fitted := FitText(Long, 120);
  Check(TextWidth(Fitted) <= 120, #$CF#$C2#$D2#$A6#$DA#$C1#$CE#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D7#$CD#$A6#$DD#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$CD#$C5#$D6#$D5'');

  { 5. Обр╕заний рядок справд╕ коротший за ориг╕нал. }
  Check(Length(Fitted) < Length(Long), #$CF#$C2#$D2#$A6#$DA#$C1#$CE#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CB#$CF#$D2#$CF#$D4#$DB#$C9#$CA'');

  { 6. Обр╕зання познача╓ться трикрапкою. }
  Check(EndsWithDots(Fitted), #$CF#$C2#$D2#$A6#$DA#$C1#$CE#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CB#$A6#$CE#$DE#$C1#$A4#$D4#$D8#$D3#$D1' '#$D4#$D2#$C9#$CB#$D2#$C1#$D0#$CB#$CF#$C0'');

  { 7. Рядок, що р╕вно вм╕ща╓ться, не р╕жеться. }
  Check(FitText(Long, TextWidth(Long)) = Long, #$D2#$D1#$C4#$CF#$CB' '#$CE#$C1' '#$CD#$C5#$D6#$A6' '#$CE#$C5' '#$D2#$A6#$D6#$C5#$D4#$D8#$D3#$D1'');

  { 8. Розб╕р UTF-8: позиц╕я просува╓ться, код точки ненульовий. }
  Pos := 1;
  Cp := NextCodePoint(#$F7#$C9#$DB#$CE#$D1'', Pos);
  Check(Cp > 0, #$CB#$CF#$C4' '#$D0#$C5#$D2#$DB#$CF#$A7' '#$CC#$A6#$D4#$C5#$D2#$C9' '#$C4#$CF#$C4#$C1#$D4#$CE#$C9#$CA'');
  Check(Pos > 1, #$D0#$CF#$DA#$C9#$C3#$A6#$D1' '#$D0#$D2#$CF#$D3#$D5#$CE#$D5#$CC#$C1#$D3#$D8' '#$D0#$A6#$D3#$CC#$D1' '#$CC#$A6#$D4#$C5#$D2#$C9'');

  { 9. Л╕тера латинки ма╓ глиф ╕ додатну ширину. }
  Check(HasGlyph(Ord('A')), #$CC#$C1#$D4#$C9#$CE#$D3#$D8#$CB#$C1' A '#$CD#$C1#$A4' '#$C7#$CC#$C9#$C6'');
  Check(GlyphW(Ord('A')) > 0, #$DB#$C9#$D2#$C9#$CE#$C1' A '#$C4#$CF#$C4#$C1#$D4#$CE#$C1'');

  WriteLn('vy_text selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7'');
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(Failures);
end.
