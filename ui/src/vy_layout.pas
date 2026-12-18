{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Розкладки клав╕атури. Клав╕ша в систем╕ це ф╕зична клав╕ша (╖╖ ╕дентиф╕катор зб╕га╓ться з
  л╕терою US-розкладки: a..z, 0..9, розд╕лов╕ знаки kMinus..kSlash), а розкладка лише
  переводить ╖╖ в текст UTF-8. Тому сполучення (Ctrl+S, Alt+F4) працюють за ф╕зичною клав╕шею
  в будь-як╕й розкладц╕, а друкований текст залежить в╕д поточно╖ розкладки.

  Розкладки: 0 США (ENG), 1 укра╖нська стандартна ЙЦУКЕН (УКР). Перемика╓ Alt+Shift
  (р╕шення власника 2026-12-14): под╕я kLayout. Шрифт "Вишнева" ма╓ лише л╕тери укра╖нсько╖
  абетки, тому апостроф сто╖ть на клав╕ш╕ з тильдою як звичайний ', а N не п╕дтримано (Shift+3 да╓ #).
}
unit vy_layout;

{$mode objfpc}{$H+}

interface

const
  LayoutCount = 2;
  LayoutUs = 0;
  LayoutUk = 1;

var
  LayoutCur: LongInt = 0;   { поточна розкладка сеансу }

function LayoutName(Layout: LongInt): string;     { 'ENG', 'УКР' }
procedure LayoutToggle;                           { наступна розкладка по колу }
{ Текст (UTF-8), який друку╓ клав╕ша Key з модиф╕каторами Mods у розкладц╕ Layout;
  '' якщо клав╕ша н╕чого не друку╓ (або тримають Ctrl чи Alt). }
function KeyText(Layout, Key, Mods: LongInt): string;
{ Байт, яким цей один символ видно в с╕тц╕ fp (кирилиця це слоти драйвера, ASCII лиша╓ться);
  0, якщо символа там нема╓. }
function FpByteOfText(const S: string): LongInt;

implementation

uses
  vy_events;

const
  UkLower: array[0..25] of string = (#$C6'', #$C9'', #$D3'', #$D7'', #$D5'', #$C1'', #$D0'', #$D2'', #$DB'', #$CF'', #$CC'', #$C4'', #$D8'',
    #$D4'', #$DD'', #$DA'', #$CA'', #$CB'', #$A6'', #$C5'', #$C7'', #$CD'', #$C3'', #$DE'', #$CE'', #$D1'');
  UkUpper: array[0..25] of string = (#$E6'', #$E9'', #$F3'', #$F7'', #$F5'', #$E1'', #$F0'', #$F2'', #$FB'', #$EF'', #$EC'', #$E4'', #$F8'',
    #$F4'', #$FD'', #$FA'', #$EA'', #$EB'', #$B6'', #$E5'', #$E7'', #$ED'', #$E3'', #$FE'', #$EE'', #$F1'');
  { розд╕лов╕ клав╕ш╕ в порядку kMinus..kSlash: - = [ ] ; ' ` \ , . / }
  UkPunctPlain: array[0..10] of string = ('-', '=', #$C8'', #$A7'', #$D6'', #$A4'', '''', #$AD'', #$C2'', #$C0'', '.');
  UkPunctShift: array[0..10] of string = ('_', '+', #$E8'', #$B7'', #$F6'', #$B4'', '~', #$BD'', #$E2'', #$E0'', ',');
  UsPunctPlain = '-=[];''`\,./';
  UsPunctShift = '_+{}:"~|<>?';
  DigitShiftUs = ')!@#$%^&*(';
  DigitShiftUk = ')!"#;%:?*(';
  { абетка fp: слоти драйвера vyshnia_drv (див. ui/fp/gen_uk.py) }
  FpUpper = #$E1#$E2#$F7#$E7#$BD#$E4#$E5#$B4#$F6#$FA#$E9#$B6#$B7#$EA#$EB#$EC#$ED#$EE#$EF#$F0#$F2#$F3#$F4#$F5#$E6#$E8#$E3#$FE#$FB#$FD#$F8#$E0#$F1'';
  FpLower = #$C1#$C2#$D7#$C7#$AD#$C4#$C5#$A4#$D6#$DA#$C9#$A6#$A7#$CA#$CB#$CC#$CD#$CE#$CF#$D0#$D2#$D3#$D4#$D5#$C6#$C8#$C3#$DE#$DB#$DD#$D8#$C0#$D1'';

function LayoutName(Layout: LongInt): string;
begin
  { ╤ндекс поза межами не ма╓ називатися реальною розкладкою: ран╕ше
    будь-яке значення, кр╕м LayoutUk, повертало 'ENG', тобто -1 ╕ 99
    мовчки виглядали як американська розкладка. Знайдено
    vy_layout_selftest, який доти не запускався в CI. }
  case Layout of
    LayoutUs: Result := 'ENG';
    LayoutUk: Result := #$F5#$EB#$F2'';
  else
    Result := '?';
  end;
end;

procedure LayoutToggle;
begin
  LayoutCur := (LayoutCur + 1) mod LayoutCount;
end;

function KeyText(Layout, Key, Mods: LongInt): string;
var
  Sh: Boolean;
begin
  Result := '';
  if (Mods and (modCtrl or modAlt or modSuper)) <> 0 then
    Exit;
  { Нев╕дома розкладка не ма╓ друкувати л╕тери: без ц╕╓╖ перев╕рки
    будь-який ╕ндекс, кр╕м LayoutUk, мовчки працював як US - та сама
    вада, що була в LayoutName. }
  if (Layout <> LayoutUs) and (Layout <> LayoutUk) then
    Exit;
  Sh := (Mods and modShift) <> 0;
  if Key = kSpace then
    Exit(' ');
  if (Key >= Ord('a')) and (Key <= Ord('z')) then
  begin
    if Layout = LayoutUk then
    begin
      if Sh then Result := UkUpper[Key - Ord('a')] else Result := UkLower[Key - Ord('a')];
    end
    else if Sh then
      Result := Chr(Key - 32)
    else
      Result := Chr(Key);
  end
  else if (Key >= Ord('0')) and (Key <= Ord('9')) then
  begin
    if not Sh then
      Result := Chr(Key)
    else if Layout = LayoutUk then
      Result := DigitShiftUk[Key - Ord('0') + 1]
    else
      Result := DigitShiftUs[Key - Ord('0') + 1];
  end
  else if (Key >= kMinus) and (Key <= kSlash) then
  begin
    if Layout = LayoutUk then
    begin
      if Sh then Result := UkPunctShift[Key - kMinus] else Result := UkPunctPlain[Key - kMinus];
    end
    else if Sh then
      Result := UsPunctShift[Key - kMinus + 1]
    else
      Result := UsPunctPlain[Key - kMinus + 1];
  end;
end;

function Utf8Len(const S: string; I: LongInt): LongInt;
begin
  if (Ord(S[I]) and $80) = 0 then Result := 1
  else if (Ord(S[I]) and $E0) = $C0 then Result := 2
  else if (Ord(S[I]) and $F0) = $E0 then Result := 3
  else Result := 4;
end;

function FpByteOfText(const S: string): LongInt;
var
  N, I, Idx: LongInt;
  A: string;
begin
  Result := 0;
  if S = '' then
    Exit;
  N := Utf8Len(S, 1);
  if N <> Length(S) then
    Exit;                         { лише один символ }
  if N = 1 then
    Exit(Ord(S[1]));
  { слоти: 0x80..0xAF, 0xE0..0xEF, 0xF4..0xF7 для великих, пот╕м малих л╕тер }
  I := 1;
  Idx := 0;
  A := FpUpper + FpLower;
  while I <= Length(A) do
  begin
    if Copy(A, I, Utf8Len(A, I)) = S then
    begin
      if Idx < 48 then Exit($80 + Idx)
      else if Idx < 64 then Exit($E0 + Idx - 48)
      else Exit($F4 + Idx - 64);
    end;
    Inc(I, Utf8Len(A, I));
    Inc(Idx);
  end;
end;

end.
