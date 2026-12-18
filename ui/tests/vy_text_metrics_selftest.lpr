{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест м╕р тексту vy_text - решта interface п╕сля Utf8SafeTruncate ╕ FitText.

  Уже покрито ╕ншими тестами й тут не повторю╓ться:
    * Utf8SafeTruncate - vy_text_utf8_selftest;
    * FitText          - vy_text_fittext_selftest.

  Цей тест закрива╓ решту interface:
    * NextCodePoint - розб╕р UTF-8 на кодов╕ точки;
    * HasGlyph, GlyphW - наявн╕сть ╕ ширина л╕тери в таблиц╕ шрифту;
    * TextWidth - ширина рядка в п╕кселях;
    * DrawText, DrawTextDim - малювання й повернене X.

  Малювання перев╕ря╓ться без фреймбуфера: TFrame це звичайний масив б╕т╕в
  у пам'ят╕ (vy_frame), тож кадр створю╓ться FrameInit у куп╕ й чита╓ться
  FrameGet. Жодного пристрою, sysfs чи /dev/fb тут не потр╕бно.

  Розб╕р UTF-8 перев╕ря╓ться проти власного строгого декодера в цьому файл╕
  (ReferenceDecode), а не проти самого NextCodePoint: ╕накше тест повторив би
  помилку модуля. Для з╕псованого входу строгий декодер незастосовний, тому
  там перев╕ряються ╕нвар╕анти: U+FFFD, поступ уперед, в╕дсутн╕сть зациклення,
  в╕дсутн╕сть пад╕ння.

  Запуск: vy_text_metrics_selftest --selftest }

program vy_text_metrics_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_fontdata, vy_text;

const
  FFFD = $FFFD;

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

{ ------------------------------------------------------------------ }
{ Дов╕дков╕ засоби                                        }
{ ------------------------------------------------------------------ }

{ ╤ндекс л╕тери в таблиц╕ шрифту, л╕н╕йним пошуком: навмисно не дв╕йковим,
  щоб не повторити можливу помилку FindGlyph ╕з модуля. -1 якщо нема╓. }
function GlyphIdx(Code: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to GlyphCount - 1 do
    if GlyphCode[I] = Code then
      Exit(I);
  Result := -1;
end;

{ Строгий незалежний декодер UTF-8 для коректних посл╕довностей.
  Поверта╓ кодову точку й довжину посл╕довност╕; Valid = False, якщо
  посл╕довн╕сть не ╓ коректним UTF-8 за RFC 3629. }
function ReferenceDecode(const S: string; Pos: LongInt;
  out Cp: LongInt; out Len: LongInt): Boolean;
var
  B, I: LongInt;
  Lo, Hi: LongInt;
begin
  Cp := 0;
  Len := 0;
  Result := False;
  if (Pos < 1) or (Pos > Length(S)) then
    Exit;
  B := Ord(S[Pos]);
  if B < $80 then
  begin
    Cp := B; Len := 1;
    Exit(True);
  end;
  if (B >= $C2) and (B <= $DF) then begin Len := 2; Lo := $80; Hi := $7FF; end
  else if (B >= $E0) and (B <= $EF) then begin Len := 3; Lo := $800; Hi := $FFFF; end
  else if (B >= $F0) and (B <= $F4) then begin Len := 4; Lo := $10000; Hi := $10FFFF; end
  else
    Exit;
  if Pos + Len - 1 > Length(S) then
    Exit;
  Cp := B and ($7F shr Len);
  for I := 1 to Len - 1 do
  begin
    B := Ord(S[Pos + I]);
    if (B and $C0) <> $80 then
      Exit;
    Cp := (Cp shl 6) or (B and $3F);
  end;
  if (Cp < Lo) or (Cp > Hi) then
    Exit;                                  { надм╕рне кодування / поза межами }
  if (Cp >= $D800) and (Cp <= $DFFF) then
    Exit;                                  { сурогат }
  Result := True;
end;

{ Строгий прох╕д по рядку: чи ╓ S коректним UTF-8 ц╕лком. }
function IsValidUtf8(const S: string): Boolean;
var
  Pos, Cp, Len: LongInt;
begin
  Pos := 1;
  while Pos <= Length(S) do
  begin
    if not ReferenceDecode(S, Pos, Cp, Len) then
      Exit(False);
    Inc(Pos, Len);
  end;
  Result := True;
end;

{ Роз╕брати рядок через NextCodePoint ╕ скласти кодов╕ точки в масив.
  Заразом перев╕ря╓ться, що позиц╕я завжди росте - ╕накше цикл зациклився б. }
function DecodeAll(const S: string; var Cps: array of LongInt;
  out Count: LongInt): Boolean;
var
  Pos, Prev: LongInt;
begin
  Count := 0;
  Pos := 1;
  Result := True;
  while Pos <= Length(S) do
  begin
    Prev := Pos;
    if Count > High(Cps) then
      Exit(False);
    Cps[Count] := NextCodePoint(S, Pos);
    Inc(Count);
    if Pos <= Prev then
      Exit(False);                        { нема поступу - зациклення }
    if Pos > Length(S) + 1 then
      Exit(False);
  end;
end;

{ ------------------------------------------------------------------ }
{ Перев╕рки                                                }
{ ------------------------------------------------------------------ }

procedure Section(const Title: string);
begin
  WriteLn('== ', Title, ' ==');
end;

{ Порожн╕й рядок. }
procedure TestEmpty;
var
  Pos, Cp: LongInt;
  F: TFrame;
begin
  Section(#$F0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'');

  Check('TextWidth('''') = 0', TextWidth('') = 0, IntToStr(TextWidth('')));

  Pos := 1;
  Cp := NextCodePoint('', Pos);
  Check('NextCodePoint '#$CE#$C1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$CD#$D5' '#$C4#$C1#$A4' U+FFFD', Cp = FFFD,
    IntToStr(Cp));
  Check('NextCodePoint '#$CE#$C1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$CD#$D5' '#$CE#$C5' '#$DA#$D3#$D5#$D7#$C1#$A4' Pos', Pos = 1, IntToStr(Pos));

  FrameInit(F, 40, 12);
  Cp := DrawText(F, 5, 2, '', True);
  { Порожн╕й рядок не малю╓ н╕чого, тож курсор лиша╓ться на м╕сц╕.
    Ран╕ше поверталось X-1 через безумовне Result := X - GlyphGap;
    виправлено в модул╕ (PR #1483), тут заф╕ксовано нову повед╕нку. }
  Check('DrawText('''') '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' X', Cp = 5, IntToStr(Cp));
  Check('DrawText('''') '#$CE#$C5' '#$CD#$C1#$CC#$C0#$A4' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7'', not FrameGet(F, 4, 2));
end;

{ Один ASCII-символ. }
procedure TestAscii;
var
  Pos, Cp, Idx: LongInt;
  F: TFrame;
begin
  Section(#$EF#$C4#$C9#$CE' ASCII-'#$D3#$C9#$CD#$D7#$CF#$CC'');

  Pos := 1;
  Cp := NextCodePoint('A', Pos);
  Check('NextCodePoint(''A'') = $41', Cp = $41, IntToStr(Cp));
  Check('Pos '#$D0#$A6#$D3#$CC#$D1' ''A'' = 2', Pos = 2, IntToStr(Pos));

  Idx := GlyphIdx(Ord('A'));
  Check(#$CC#$C1#$D4#$C9#$CE#$D3#$D8#$CB#$C1' A '#$A4' '#$D7' '#$D4#$C1#$C2#$CC#$C9#$C3#$A6' '#$DB#$D2#$C9#$C6#$D4#$D5'', Idx >= 0);
  Check('HasGlyph(''A'')', HasGlyph(Ord('A')));
  Check('GlyphW(''A'') = GlyphWidth '#$D4#$C1#$C2#$CC#$C9#$C3#$A6'',
    GlyphW(Ord('A')) = GlyphWidth[Idx],
    Format('%d vs %d', [GlyphW(Ord('A')), GlyphWidth[Idx]]));

  { Ширина одного символа: без к╕нцевого пром╕жку. }
  Check('TextWidth(''A'') = GlyphW(''A'')',
    TextWidth('A') = GlyphW(Ord('A')),
    Format('%d vs %d', [TextWidth('A'), GlyphW(Ord('A'))]));

  { Проб╕л теж л╕тера в таблиц╕. }
  Check(#$D0#$D2#$CF#$C2#$A6#$CC' '#$CD#$C1#$A4' '#$C7#$CC#$C9#$C6'', HasGlyph(Ord(' ')));
  Check('TextWidth('' '') = GlyphW('#$D0#$D2#$CF#$C2#$A6#$CC')',
    TextWidth(' ') = GlyphW(Ord(' ')));
end;

{ Кирилиця - 2 байти на символ. }
procedure TestCyrillic;
const
  B: LongInt = $412;      { В }
var
  S: string;
  Pos, Cp, Idx, N: LongInt;
  Cps: array[0..7] of LongInt;
  F: TFrame;
begin
  Section(#$EB#$C9#$D2#$C9#$CC#$C9#$C3#$D1' (2 '#$C2#$C1#$CA#$D4#$C9')');

  S := #$D0#$92;          { "В" у UTF-8 }
  Check(#$C4#$D7#$C1' '#$C2#$C1#$CA#$D4#$C9'', Length(S) = 2, IntToStr(Length(S)));
  Check(#$D2#$D1#$C4#$CF#$CB' '#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' '#$DA#$C1' '#$D3#$D4#$D2#$CF#$C7#$C9#$CD' '#$C4#$C5#$CB#$CF#$C4#$C5#$D2#$CF#$CD'', IsValidUtf8(S));

  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check('NextCodePoint '#$C4#$C1#$A4' $412', Cp = B, IntToStr(Cp));
  Check('Pos '#$D0#$A6#$D3#$CC#$D1' '#$C4#$D7#$CF#$C2'a'#$CA#$D4#$CF#$D7#$CF#$C7#$CF' = 3', Pos = 3, IntToStr(Pos));

  Idx := GlyphIdx(B);
  Check(#$CB#$C9#$D2#$C9#$CC#$C9#$DE#$CE#$C1' '#$F7' '#$A4' '#$D7' '#$D4#$C1#$C2#$CC#$C9#$C3#$A6'', Idx >= 0);
  Check('HasGlyph($412)', HasGlyph(B));
  Check('GlyphW($412) = '#$D4#$C1#$C2#$CC#$C9#$C3#$D1'', GlyphW(B) = GlyphWidth[Idx]);
  Check('TextWidth('#$F7') = GlyphW('#$F7')', TextWidth(S) = GlyphW(B),
    Format('%d vs %d', [TextWidth(S), GlyphW(B)]));

  { Два символи: ширина = w1 + пром╕жок + w2. }
  S := #$D0#$92#$D0#$B0;  { "Ва" }
  Check(#$C4#$D7#$C1' '#$CB#$C9#$D2#$C9#$CC#$C9#$DE#$CE#$A6' = 4 '#$C2#$C1#$CA#$D4#$C9'', Length(S) = 4);
  Check('TextWidth('#$F7#$C1') = w('#$F7')+Gap+w('#$C1')',
    TextWidth(S) = GlyphW(B) + GlyphGap + GlyphW($430),
    Format('%d vs %d', [TextWidth(S),
      GlyphW(B) + GlyphGap + GlyphW($430)]));

  { Розб╕р "Вишня" ц╕лком. }
  S := #$F7#$C9#$DB#$CE#$D1'';
  Check('"'#$F7#$C9#$DB#$CE#$D1'" '#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C1'', IsValidUtf8(S));
  Check(#$D2#$CF#$DA#$C2#$A6#$D2' '#$C4#$C1#$A4' 5 '#$CB#$CF#$C4#$CF#$D7#$C9#$C8' '#$D4#$CF#$DE#$CF#$CB'', DecodeAll(S, Cps, N) and (N = 5),
    IntToStr(N));
  Check(#$D0#$C5#$D2#$DB#$C1' '#$CB#$CF#$C4#$CF#$D7#$C1' '#$D4#$CF#$DE#$CB#$C1' $412', (N >= 1) and (Cps[0] = $412),
    IntToStr(Cps[0]));
  Check(#$CF#$D3#$D4#$C1#$CE#$CE#$D1' '#$CB#$CF#$C4#$CF#$D7#$C1' '#$D4#$CF#$DE#$CB#$C1' $44F', (N >= 5) and (Cps[4] = $44F),
    IntToStr(Cps[4]));

  { TextWidth не залежить в╕д того, як рядок роз╕брано. }
  Check('TextWidth("'#$F7#$C9#$DB#$CE#$D1'") = '#$D3#$D5#$CD#$C1' '#$DB#$C9#$D2#$C9#$CE' + '#$D0#$D2#$CF#$CD#$A6#$D6#$CB#$C9'',
    TextWidth(S) = GlyphW($412) + GlyphW($438) + GlyphW($448) +
                   GlyphW($43D) + GlyphW($44F) + 4 * GlyphGap,
    IntToStr(TextWidth(S)));
end;

{ Чотирибайтов╕ символи. }
procedure TestFourByte;
var
  S: string;
  Pos, Cp, N: LongInt;
  Cps: array[0..7] of LongInt;
  F: TFrame;
  R, R2: LongInt;
begin
  Section(#$FE#$CF#$D4#$C9#$D2#$C9#$C2#$C1#$CA#$D4#$CF#$D7#$A6' '#$D3#$C9#$CD#$D7#$CF#$CC#$C9'');

  { Емукодз╕ збира╓мо з байт╕в, щоб не залежати в╕д кодування джерела:
    U+1F600 = F0 9F 98 80. }
  S := #$F0#$9F#$98#$80;
  Check(#$DE#$CF#$D4#$C9#$D2#$C9' '#$C2#$C1#$CA#$D4#$C9'', Length(S) = 4, IntToStr(Length(S)));
  Check(#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' '#$DA#$C1' '#$D3#$D4#$D2#$CF#$C7#$C9#$CD' '#$C4#$C5#$CB#$CF#$C4#$C5#$D2#$CF#$CD'', IsValidUtf8(S));

  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check('NextCodePoint = $1F600', Cp = $1F600, IntToStr(Cp));
  Check('Pos '#$D0#$A6#$D3#$CC#$D1' '#$DE#$CF#$D4#$C9#$D2#$C9#$C2#$C1#$CA#$D4#$CF#$D7#$CF#$C7#$CF' = 5', Pos = 5, IntToStr(Pos));

  { Глифа нема╓, тому ширина - ширина л╕тери-зам╕ни. }
  Check(#$C5#$CD#$D5#$CB#$CF#$C4#$DA#$A6' '#$CE#$C5' '#$CD#$C1#$A4' '#$C7#$CC#$C9#$C6#$C1'', not HasGlyph($1F600));
  Check('GlyphW('#$C5#$CD#$D5#$CB#$CF#$C4#$DA#$A6') = GlyphW(U+FFFD)',
    GlyphW($1F600) = GlyphW(FFFD),
    Format('%d vs %d', [GlyphW($1F600), GlyphW(FFFD)]));
  Check('TextWidth('#$C5#$CD#$D5#$CB#$CF#$C4#$DA#$A6') = GlyphW(U+FFFD)',
    TextWidth(S) = GlyphW(FFFD),
    Format('%d vs %d', [TextWidth(S), GlyphW(FFFD)]));

  { Два п╕дряд. }
  S := #$F0#$9F#$98#$80 + #$F0#$9F#$98#$81;
  Check(#$C4#$D7#$C1' '#$C5#$CD#$D5#$CB#$CF#$C4#$DA#$A6' = 8 '#$C2#$C1#$CA#$D4#$A6#$D7'', Length(S) = 8);
  Check(#$D2#$CF#$DA#$C2#$A6#$D2' '#$C4#$C1#$A4' 2 '#$CB#$CF#$C4#$CF#$D7#$A6' '#$D4#$CF#$DE#$CB#$C9'', DecodeAll(S, Cps, N) and (N = 2),
    IntToStr(N));
  Check(#$CB#$CF#$C4#$CF#$D7#$A6' '#$D4#$CF#$DE#$CB#$C9' '#$D2#$A6#$DA#$CE#$A6'', (N = 2) and (Cps[0] = $1F600) and (Cps[1] = $1F601),
    Format('%d %d', [Cps[0], Cps[1]]));
  Check('TextWidth '#$C4#$D7#$CF#$C8' '#$C5#$CD#$D5#$CB#$CF#$C4#$DA#$A6' = 2*w + Gap',
    TextWidth(S) = 2 * GlyphW(FFFD) + GlyphGap,
    IntToStr(TextWidth(S)));

  { Меж╕ д╕апазону: U+10FFFF коректний, U+110000 - н╕. }
  S := #$F4#$8F#$BF#$BF;  { U+10FFFF }
  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check('U+10FFFF '#$D2#$CF#$DA#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1' '#$D1#$CB' $10FFFF', Cp = $10FFFF, IntToStr(Cp));

  S := #$F4#$90#$80#$80;  { $110000 - поза Unicode }
  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check('U+110000 '#$C4#$C1#$A4' U+FFFD', Cp = FFFD, IntToStr(Cp));

  { Малювання емукодз╕ не валить ╕ поверта╓ X за л╕терою-зам╕ною. }
  FrameInit(F, 40, 12);
  S := #$F0#$9F#$98#$80;
  R := DrawText(F, 3, 1, S, True);
  Check('DrawText('#$C5#$CD#$D5#$CB#$CF#$C4#$DA#$A6') '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' 3 + GlyphW(U+FFFD)',
    R = 3 + GlyphW(FFFD), IntToStr(R));
end;

{ Багатосимвольний рядок. }
procedure TestLong;
const
  S = #$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2' '#$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$E4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2'';
var
  N, I, W, Sum, Pos, Cp, Prev: LongInt;
  Cps: array[0..63] of LongInt;
  T: string;
begin
  Section(#$E2#$C1#$C7#$C1#$D4#$CF#$D3#$C9#$CD#$D7#$CF#$CC#$D8#$CE#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB'');

  Check(#$D2#$D1#$C4#$CF#$CB' '#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' '#$DA#$C1' '#$D3#$D4#$D2#$CF#$C7#$C9#$CD' '#$C4#$C5#$CB#$CF#$C4#$C5#$D2#$CF#$CD'', IsValidUtf8(S));
  Check(#$D2#$CF#$DA#$C2#$A6#$D2' '#$C4#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$C4#$CF' '#$CB#$A6#$CE#$C3#$D1'', DecodeAll(S, Cps, N));
  Check(#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$CB#$CF#$C4#$CF#$D7#$C9#$C8' '#$D4#$CF#$DE#$CF#$CB' = 31', N = 31, IntToStr(N));

  { Ширина = сума ширин л╕тер + пром╕жок м╕ж сус╕дн╕ми. }
  Sum := 0;
  for I := 0 to N - 1 do
    Sum := Sum + GlyphW(Cps[I]);
  Sum := Sum + (N - 1) * GlyphGap;
  Check('TextWidth = '#$D3#$D5#$CD#$C1' '#$DB#$C9#$D2#$C9#$CE' + '#$D0#$D2#$CF#$CD#$A6#$D6#$CB#$C9'', TextWidth(S) = Sum,
    Format('%d vs %d', [TextWidth(S), Sum]));

  { Адитивн╕сть: width(A+B) = width(A) + Gap + width(B). }
  T := #$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2'';
  Check(#$C1#$C4#$C9#$D4#$C9#$D7#$CE#$A6#$D3#$D4#$D8' '#$DB#$C9#$D2#$C9#$CE#$C9'',
    TextWidth(T + ' ' + #$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1'') =
      TextWidth(T) + GlyphGap + TextWidth(' ') + GlyphGap +
      TextWidth(#$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1''),
    IntToStr(TextWidth(T + ' ' + #$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1'')));

  { Довший рядок ширший: TextWidth монотонна за додаванням л╕тери. }
  T := '';
  W := 0;
  for I := 0 to N - 1 do
  begin
    T := T + S[I];               { побайтово: тут це лише перев╕рка зростання }
    if I = 0 then
      Continue;
    if (Ord(S[I]) and $C0) = $80 then
      Continue;                  { середина символа - рядок T об╕рваний }
    if TextWidth(T) <= W then
    begin
      Check(Format(#$DB#$C9#$D2#$C9#$CE#$C1' '#$D2#$CF#$D3#$D4#$C5' '#$CE#$C1' '#$CB#$D2#$CF#$C3#$A6' %d', [I]), False,
        Format('%d <= %d', [TextWidth(T), W]));
      Break;
    end;
    W := TextWidth(T);
  end;
  Check(#$DB#$C9#$D2#$C9#$CE#$C1' '#$CD#$CF#$CE#$CF#$D4#$CF#$CE#$CE#$CF' '#$D2#$CF#$D3#$D4#$C5' '#$DA' '#$CB#$CF#$D6#$CE#$CF#$C0' '#$CC#$A6#$D4#$C5#$D2#$CF#$C0'', True);

  { Постор╕нковий розб╕р: Pos завжди росте, к╕нцева позиц╕я = Length+1. }
  Pos := 1;
  Prev := 0;
  I := 0;
  while Pos <= Length(S) do
  begin
    Cp := NextCodePoint(S, Pos);
    if Pos <= Prev then
    begin
      Check(#$D0#$CF#$D3#$D4#$D5#$D0' '#$D5#$D0#$C5#$D2#$C5#$C4' '#$CE#$C1' '#$CB#$CF#$D6#$CE#$CF#$CD#$D5' '#$CB#$D2#$CF#$C3#$A6'', False, IntToStr(Pos));
      Break;
    end;
    Prev := Pos;
    Inc(I);
  end;
  Check(#$D2#$CF#$DA#$C2#$A6#$D2' '#$C2#$C1#$C7#$C1#$D4#$CF#$D3#$C9#$CD#$D7#$CF#$CC#$D8#$CE#$CF#$C7#$CF' '#$CE#$C5' '#$DA#$C1#$C3#$C9#$CB#$CC#$C0#$A4#$D4#$D8#$D3#$D1'', True);
  Check(#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$CB#$D2#$CF#$CB#$A6#$D7' = '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$CB#$CF#$C4#$CF#$D7#$C9#$C8' '#$D4#$CF#$DE#$CF#$CB'', I = N,
    Format('%d vs %d', [I, N]));
end;

{ З╕псований вх╕д. }
procedure TestBroken;
const
  Cases: array[0..9] of string = (
    #$C0#$80,                       { надм╕рне кодування 2 байти }
    #$E0#$80#$AF,                   { надм╕рне кодування 3 байти }
    #$F0#$80#$80#$80,               { надм╕рне кодування 4 байти }
    #$ED#$A0#$80,                   { сурогат D800 }
    #$F5#$80#$80#$80,               { стартовий байт поза д╕апазоном }
    #$80#$80#$80,                   { сам╕ продовження }
    #$FF,                           { невал╕дний байт }
    #$D0,                           { об╕рвана 2-байтова }
    #$E2#$82,                       { об╕рвана 3-байтова }
    #$F0#$9F#$98                    { об╕рвана 4-байтова }
  );
var
  I, J, Pos, Cp, N, W: LongInt;
  Cps: array[0..7] of LongInt;
  S: string;
  F: TFrame;
begin
  Section(#$FA#$A6#$D0#$D3#$CF#$D7#$C1#$CE#$C9#$CA' '#$D7#$C8#$A6#$C4'');

  for I := 0 to High(Cases) do
  begin
    S := Cases[I];
    Pos := 1;
    Cp := NextCodePoint(S, Pos);
    Check(Format(#$D7#$C9#$D0#$C1#$C4#$CF#$CB' %d: '#$C4#$C1#$A4' U+FFFD', [I]), Cp = FFFD,
      Format('cp=%d', [Cp]));
    Check(Format(#$D7#$C9#$D0#$C1#$C4#$CF#$CB' %d: '#$D0#$CF#$D3#$D4#$D5#$D0' '#$C8#$CF#$DE#$C1' '#$C2' '#$CE#$C1' '#$C2#$C1#$CA#$D4'', [I]), Pos > 1,
      IntToStr(Pos));
    Check(Format(#$D7#$C9#$D0#$C1#$C4#$CF#$CB' %d: '#$CE#$C5' '#$DA#$C1#$C3#$C9#$CB#$CC#$C0#$A4#$D4#$D8#$D3#$D1'', [I]),
      DecodeAll(S, Cps, N));
    for J := 0 to N - 1 do
      if Cps[J] <> FFFD then
      begin
        Check(Format(#$D7#$C9#$D0#$C1#$C4#$CF#$CB' %d: '#$D4#$CF#$DE#$CB#$C1' %d '#$CE#$C5' U+FFFD', [I, J]), False,
          IntToStr(Cps[J]));
        Break;
      end;
    Check(Format(#$D7#$C9#$D0#$C1#$C4#$CF#$CB' %d: '#$D5#$D3#$A6' '#$D4#$CF#$DE#$CB#$C9' U+FFFD', [I]), True);
    { Ширина не пада╓ й не валить. }
    W := TextWidth(S);
    Check(Format(#$D7#$C9#$D0#$C1#$C4#$CF#$CB' %d: TextWidth '#$CE#$C5' '#$D7#$A6#$C4''''#$A4#$CD#$CE#$C1'', [I]), W >= 0,
      IntToStr(W));
  end;

  { Об╕рвана посл╕довн╕сть зсува╓ Pos за к╕нець рядка, а не лиша╓ його. }
  S := #$E2#$82;
  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check(#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C1' 3-'#$C2#$C1#$CA#$D4#$CF#$D7#$C1': U+FFFD', Cp = FFFD);
  Check(#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C1' 3-'#$C2#$C1#$CA#$D4#$CF#$D7#$C1': Pos '#$DA#$C1' '#$CB#$A6#$CE#$C3#$C5#$CD'', Pos = Length(S) + 1,
    IntToStr(Pos));

  { Стартовий байт ╕з правильним продовженням, але другим з╕псованим:
    зсув р╕вно на 1, щоб наступний виклик роз╕брав решту. }
  S := #$D0 + 'A';
  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check(#$D3#$D4#$C1#$D2#$D4' '#$C2#$C5#$DA' '#$D0#$D2#$CF#$C4#$CF#$D7#$D6#$C5#$CE#$CE#$D1': U+FFFD', Cp = FFFD);
  Check(#$D3#$D4#$C1#$D2#$D4' '#$C2#$C5#$DA' '#$D0#$D2#$CF#$C4#$CF#$D7#$D6#$C5#$CE#$CE#$D1': '#$DA#$D3#$D5#$D7' '#$CE#$C1' 1', Pos = 2, IntToStr(Pos));
  Cp := NextCodePoint(S, Pos);
  Check(#$CE#$C1#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$C2#$C1#$CA#$D4' '#$D2#$CF#$DA#$A6#$C2#$D2#$C1#$CE#$CF' '#$D1#$CB' ''A''', Cp = $41, IntToStr(Cp));

  { З╕псований вх╕д у TextWidth да╓ ширину л╕тери-зам╕ни на кожен байт. }
  S := #$FF#$FF;
  Check('TextWidth(#$FF#$FF) = 2*w(FFFD) + Gap',
    TextWidth(S) = 2 * GlyphW(FFFD) + GlyphGap, IntToStr(TextWidth(S)));

  { З╕псований вх╕д у DrawText не валить ╕ поверта╓ X за зам╕ною. }
  FrameInit(F, 60, 12);
  S := #$FF#$D0;
  Cp := DrawText(F, 2, 1, S, True);
  Check('DrawText('#$DA#$A6#$D0#$D3#$CF#$D7#$C1#$CE#$C9#$CA') '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' 2 + 2*w(FFFD) + Gap',
    Cp = 2 + 2 * GlyphW(FFFD) + GlyphGap, IntToStr(Cp));

  { Позиц╕я за к╕нцем рядка: NextCodePoint не ма╓ падати. }
  Pos := Length('A') + 1;
  Cp := NextCodePoint('A', Pos);
  Check('Pos '#$DA#$C1' '#$CB#$A6#$CE#$C3#$C5#$CD' '#$C4#$C1#$A4' U+FFFD', Cp = FFFD, IntToStr(Cp));
end;

{ Таблиця гл╕ф╕в: ╕нвар╕анти, в╕д яких залежить дв╕йковий пошук. }
procedure TestGlyphTable;
var
  I: LongInt;
  Bad: LongInt;
begin
  Section(#$F4#$C1#$C2#$CC#$C9#$C3#$D1' '#$C7#$CC#$A6#$C6#$A6#$D7'');

  { Дв╕йковий пошук FindGlyph вимага╓ зростання код╕в. }
  Bad := -1;
  for I := 1 to GlyphCount - 1 do
    if GlyphCode[I] <= GlyphCode[I - 1] then
    begin
      Bad := I;
      Break;
    end;
  Check(#$D4#$C1#$C2#$CC#$C9#$C3#$D1' '#$CB#$CF#$C4#$A6#$D7' '#$D3#$D4#$D2#$CF#$C7#$CF' '#$DA#$D2#$CF#$D3#$D4#$C1#$A4'', Bad < 0,
    Format(#$D0#$CF#$D2#$D5#$DB#$C5#$CE#$CF' '#$CE#$C1' '#$A6#$CE#$C4#$C5#$CB#$D3#$A6' %d', [Bad]));

  { Дв╕йковий пошук у модул╕ мусить знайти кожну л╕теру таблиц╕:
    зв╕ря╓мо з л╕н╕йним пошуком у цьому файл╕. }
  Bad := -1;
  for I := 0 to GlyphCount - 1 do
    if not HasGlyph(GlyphCode[I]) then
    begin
      Bad := I;
      Break;
    end;
  Check('HasGlyph '#$A6#$D3#$D4#$C9#$CE#$CE#$C5' '#$C4#$CC#$D1' '#$CB#$CF#$D6#$CE#$CF#$A7' '#$CC#$A6#$D4#$C5#$D2#$C9' '#$D4#$C1#$C2#$CC#$C9#$C3#$A6'', Bad < 0,
    Format(#$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' '#$A6#$CE#$C4#$C5#$CB#$D3' %d', [Bad]));

  Bad := -1;
  for I := 0 to GlyphCount - 1 do
    if GlyphW(GlyphCode[I]) <> GlyphWidth[I] then
    begin
      Bad := I;
      Break;
    end;
  Check('GlyphW '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' GlyphWidth '#$C4#$CC#$D1' '#$CB#$CF#$D6#$CE#$CF#$A7' '#$CC#$A6#$D4#$C5#$D2#$C9'', Bad < 0,
    Format(#$D2#$CF#$DA#$C2#$A6#$D6#$CE#$A6#$D3#$D4#$D8' '#$CE#$C1' '#$A6#$CE#$C4#$C5#$CB#$D3#$A6' %d', [Bad]));

  Bad := -1;
  for I := 0 to GlyphCount - 1 do
    if GlyphWidth[I] <= 0 then
    begin
      Bad := I;
      Break;
    end;
  Check(#$DB#$C9#$D2#$C9#$CE#$C1' '#$CB#$CF#$D6#$CE#$CF#$A7' '#$CC#$A6#$D4#$C5#$D2#$C9' '#$C4#$CF#$C4#$C1#$D4#$CE#$C1'', Bad < 0,
    Format(#$CE#$D5#$CC#$D8#$CF#$D7#$C1' '#$DB#$C9#$D2#$C9#$CE#$C1' '#$CE#$C1' '#$A6#$CE#$C4#$C5#$CB#$D3#$A6' %d', [Bad]));

  { Л╕тери поза таблицею не мають глифа. }
  Check('U+0000 '#$C2#$C5#$DA' '#$C7#$CC#$C9#$C6#$C1'', not HasGlyph(0));
  Check('U+0007 '#$C2#$C5#$DA' '#$C7#$CC#$C9#$C6#$C1'', not HasGlyph(7));
  Check('U+007F '#$C2#$C5#$DA' '#$C7#$CC#$C9#$C6#$C1'', not HasGlyph($7F));
  Check('U+0100 '#$C2#$C5#$DA' '#$C7#$CC#$C9#$C6#$C1'', not HasGlyph($100));
  Check('U+1F600 '#$C2#$C5#$DA' '#$C7#$CC#$C9#$C6#$C1'', not HasGlyph($1F600));
  Check('U+10FFFF '#$C2#$C5#$DA' '#$C7#$CC#$C9#$C6#$C1'', not HasGlyph($10FFFF));

  { Л╕тера-зам╕на ╓ завжди: ╕накше GlyphIndex поверне -1 ╕ модуль упаде. }
  Check('U+FFFD '#$CD#$C1#$A4' '#$C7#$CC#$C9#$C6'', HasGlyph(FFFD));
  Check(#$DB#$C9#$D2#$C9#$CE#$C1' U+FFFD '#$C4#$CF#$C4#$C1#$D4#$CE#$C1'', GlyphW(FFFD) > 0);

  { Нев╕дома л╕тера ма╓ ширину л╕тери-зам╕ни. }
  Check('GlyphW(U+0000) = GlyphW(U+FFFD)', GlyphW(0) = GlyphW(FFFD));
  Check('GlyphW(U+1F600) = GlyphW(U+FFFD)', GlyphW($1F600) = GlyphW(FFFD));

  { Дв╕йковий пошук не ма╓ хибних спрацювань на кодах м╕ж л╕терами. }
  Bad := -1;
  for I := 1 to GlyphCount - 1 do
    if (GlyphCode[I] - GlyphCode[I - 1] > 1) and
       HasGlyph(GlyphCode[I - 1] + 1) then
    begin
      Bad := I;
      Break;
    end;
  Check(#$CB#$CF#$C4' '#$CD#$A6#$D6' '#$D3#$D5#$D3#$A6#$C4#$CE#$A6#$CD#$C9' '#$CC#$A6#$D4#$C5#$D2#$C1#$CD#$C9' '#$CE#$C5' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8#$D3#$D1'', Bad < 0,
    Format(#$C8#$C9#$C2#$CE#$C5' '#$D3#$D0#$D2#$C1#$C3#$C0#$D7#$C1#$CE#$CE#$D1' '#$CE#$C1' '#$A6#$CE#$C4#$C5#$CB#$D3#$A6' %d', [Bad]));
end;

{ Ск╕льки п╕ксел╕в у кадр╕ роз╕йшлися з оч╕куваними. Оч╕куване береться
  прямо з таблиц╕ шрифту: тест не в╕рить DrawText на слово. }
function MaskMismatch(var F: TFrame; X0, Y0, Idx: LongInt;
  Black, Dim: Boolean): LongInt;
var
  Col, Row, Bits: LongInt;
  Want, Got: Boolean;
begin
  Result := 0;
  for Row := 0 to FontCellH - 1 do
  begin
    Bits := GlyphBits[Idx * FontCellH + Row];
    for Col := 0 to GlyphWidth[Idx] - 1 do
    begin
      Want := (Bits and ($80 shr Col)) <> 0;
      if Want and Dim and (((X0 + Col + 2 * (Y0 + Row)) and 3) = 0) then
        Want := False;
      if not Black then
        Want := False;
      Got := FrameGet(F, X0 + Col, Y0 + Row);
      if Got <> Want then
        Inc(Result);
    end;
  end;
end;

{ Ск╕льки чорних п╕ксел╕в у прямокутнику [X1,X2) x [Y1,Y2). }
function CountBlack(var F: TFrame; X1, Y1, X2, Y2: LongInt): LongInt;
var
  X, Y: LongInt;
begin
  Result := 0;
  for Y := Y1 to Y2 - 1 do
    for X := X1 to X2 - 1 do
      if FrameGet(F, X, Y) then
        Inc(Result);
end;

{ Ск╕льки чорних п╕ксел╕в у кадр╕ поза прямокутником [X1,X2) x [Y1,Y2). }
function BlackOutside(var F: TFrame; X1, Y1, X2, Y2: LongInt): LongInt;
var
  X, Y: LongInt;
begin
  Result := 0;
  for Y := 0 to FrameH(F) - 1 do
    for X := 0 to FrameW(F) - 1 do
      if ((X < X1) or (X >= X2) or (Y < Y1) or (Y >= Y2)) and FrameGet(F, X, Y) then
        Inc(Result);
end;

{ Малювання в кадр у пам'ят╕: без фреймбуфера. }
procedure TestDrawing;
const
  X0 = 2;
  Y0 = 1;
var
  F, G: TFrame;
  R, R2, Idx, W, I: LongInt;
begin
  Section(#$ED#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$D7' '#$CB#$C1#$C4#$D2' '#$D5' '#$D0#$C1#$CD''''#$D1#$D4#$A6'');

  Idx := GlyphIdx(Ord('A'));
  W := GlyphWidth[Idx];

  { 1. Кадр x1: DrawText ма╓ покласти р╕вно б╕ти л╕тери. }
  FrameInit(F, 120, 14);
  R := DrawText(F, X0, Y0, 'A', True);
  Check('DrawText(''A'') '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' X + GlyphW(''A'')', R = X0 + W, IntToStr(R));
  Check('DrawText(''A'') '#$CB#$CC#$C1#$C4#$C5' '#$D2#$A6#$D7#$CE#$CF' '#$C2#$A6#$D4#$C9' '#$CC#$A6#$D4#$C5#$D2#$C9' A',
    MaskMismatch(F, X0, Y0, Idx, True, False) = 0,
    Format('%d '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7' '#$D2#$CF#$DA#$A6#$CA#$DB#$CC#$C9#$D3#$D1'', [MaskMismatch(F, X0, Y0, Idx, True, False)]));
  Check('DrawText(''A'') '#$CE#$C5' '#$CD#$C1#$CC#$C0#$A4' '#$D0#$CF#$DA#$C1' '#$CB#$CF#$CD#$A6#$D2#$CB#$CF#$C0' '#$CC#$A6#$D4#$C5#$D2#$C9'',
    BlackOutside(F, X0, Y0, X0 + W, Y0 + FontCellH) = 0,
    IntToStr(BlackOutside(F, X0, Y0, X0 + W, Y0 + FontCellH)));

  { 2. Кирилична л╕тера: той самий шлях через двобaйтовий розб╕р. }
  FrameInit(F, 120, 14);
  Idx := GlyphIdx($412);
  R := DrawText(F, X0, Y0, #$D0#$92, True);
  Check('DrawText('#$F7') '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' X + GlyphW('#$F7')',
    R = X0 + GlyphWidth[Idx], IntToStr(R));
  Check('DrawText('#$F7') '#$CB#$CC#$C1#$C4#$C5' '#$D2#$A6#$D7#$CE#$CF' '#$C2#$A6#$D4#$C9' '#$CC#$A6#$D4#$C5#$D2#$C9' '#$F7'',
    MaskMismatch(F, X0, Y0, Idx, True, False) = 0,
    Format('%d '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7' '#$D2#$CF#$DA#$A6#$CA#$DB#$CC#$C9#$D3#$D1'',
      [MaskMismatch(F, X0, Y0, Idx, True, False)]));

  { 3. Два символи: крок = ширина + пром╕жок. }
  FrameInit(F, 120, 14);
  R := DrawText(F, X0, Y0, 'AB', True);
  Check('DrawText(''AB'') '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' X + TextWidth(''AB'')',
    R = X0 + TextWidth('AB'), IntToStr(R));
  Check('TextWidth(''AB'') = w(A)+Gap+w(B)',
    TextWidth('AB') = GlyphW(Ord('A')) + GlyphGap + GlyphW(Ord('B')));
  Check(#$C4#$D2#$D5#$C7#$C1' '#$CC#$A6#$D4#$C5#$D2#$C1' '#$D0#$CF#$DE#$C9#$CE#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA#$C1' '#$D0#$C5#$D2#$DB#$CF#$C0'',
    MaskMismatch(F, X0 + GlyphW(Ord('A')) + GlyphGap, Y0,
      GlyphIdx(Ord('B')), True, False) = 0);

  { 4. Повернене X узгоджене з TextWidth на довшому рядку. }
  FrameInit(F, 200, 14);
  R := DrawText(F, X0, Y0, #$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2'', True);
  Check('DrawText("'#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2'") '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' X + TextWidth',
    R = X0 + TextWidth(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2''),
    Format('%d vs %d', [R, X0 + TextWidth(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2'')]));

  { 5. Black = False малю╓ "б╕лим": на б╕лому кадр╕ сл╕д╕в нема╓,
       а повернене X те саме. Кадри р╕зн╕, ╕накше другий виклик
       замалював би чорним сл╕д першого. }
  FrameInit(F, 120, 14);
  FrameInit(G, 120, 14);
  R := DrawText(F, X0, Y0, 'A', False);
  R2 := DrawText(G, X0, Y0, 'A', True);
  Check('Black=False '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D4#$C5' '#$D3#$C1#$CD#$C5' X, '#$DD#$CF' Black=True', R = R2,
    Format('%d vs %d', [R, R2]));
  Check('Black=False '#$CE#$C5' '#$CC#$C9#$DB#$C1#$A4' '#$DE#$CF#$D2#$CE#$C9#$C8' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7'', CountBlack(F, 0, 0, 120, 14) = 0,
    IntToStr(CountBlack(F, 0, 0, 120, 14)));
  Check('Black=True '#$CC#$C9#$DB#$C1#$A4' '#$DE#$CF#$D2#$CE#$A6' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6'', CountBlack(G, 0, 0, 120, 14) > 0);

  { 6. DrawTextDim: п╕ксел╕ лише там, де вони ╓ в DrawText, ╕ ╖х менше. }
  FrameInit(F, 120, 14);
  FrameInit(G, 120, 14);
  DrawText(F, X0, Y0, 'A', True);
  R := DrawTextDim(G, X0, Y0, 'A');
  Idx := GlyphIdx(Ord('A'));
  Check('DrawTextDim '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D4#$C5' '#$D3#$C1#$CD#$C5' X, '#$DD#$CF' DrawText',
    R = X0 + GlyphWidth[Idx], IntToStr(R));
  Check('DrawTextDim '#$CB#$CC#$C1#$C4#$C5' '#$D2#$A6#$D7#$CE#$CF' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6' '#$DB#$C1#$C8#$CF#$D7#$CF#$C7#$CF' '#$D0#$CF#$D2#$D1#$C4#$CB#$D5'',
    MaskMismatch(G, X0, Y0, Idx, True, True) = 0,
    Format('%d '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7' '#$D2#$CF#$DA#$A6#$CA#$DB#$CC#$C9#$D3#$D1'',
      [MaskMismatch(G, X0, Y0, Idx, True, True)]));
  Check('DrawTextDim '#$CE#$C5' '#$CD#$C1#$CC#$C0#$A4' '#$D0#$CF#$DA#$C1' '#$CB#$CF#$CD#$A6#$D2#$CB#$CF#$C0' '#$CC#$A6#$D4#$C5#$D2#$C9'',
    BlackOutside(G, X0, Y0, X0 + GlyphWidth[Idx], Y0 + FontCellH) = 0);
  Check('DrawTextDim '#$CD#$C1#$CC#$C0#$A4' '#$CD#$C5#$CE#$DB#$C5', '#$CE#$A6#$D6' DrawText',
    CountBlack(G, 0, 0, 120, 14) < CountBlack(F, 0, 0, 120, 14),
    Format('%d vs %d', [CountBlack(G, 0, 0, 120, 14),
      CountBlack(F, 0, 0, 120, 14)]));
  Check('DrawTextDim '#$CD#$C1#$CC#$C0#$A4' '#$C8#$CF#$DE' '#$DD#$CF#$D3#$D8'', CountBlack(G, 0, 0, 120, 14) > 0);

  { 7. Обр╕зання кра╓м кадру: н╕чого не валиться, поза кадром н╕чого нема╓. }
  FrameInit(F, 20, 12);
  R := DrawText(F, 10, 2, #$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2'', True);
  Check(#$C4#$CF#$D7#$C7#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D5' '#$D7#$D5#$DA#$D8#$CB#$CF#$CD#$D5' '#$CB#$C1#$C4#$D2#$A6' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8'',
    R = 10 + TextWidth(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2''), IntToStr(R));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CE#$D1' '#$CB#$C1#$C4#$D2' '#$CD#$C1#$A4' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6'', CountBlack(F, 0, 0, 20, 12) > 0);

  { 8. Малювання нижче кадру не валить ╕ не пише в кадр. }
  FrameInit(F, 40, 12);
  R := DrawText(F, 2, 20, 'A', True);
  Check(#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$CE#$C9#$D6#$DE#$C5' '#$CB#$C1#$C4#$D2#$D5' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8'', R = 2 + GlyphW(Ord('A')),
    IntToStr(R));
  Check(#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$CE#$C9#$D6#$DE#$C5' '#$CB#$C1#$C4#$D2#$D5' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D0#$C9#$DB#$C5'',
    CountBlack(F, 0, 0, 40, 12) = 0);

  { 9. Кадр x2: те саме лог╕чне X, п╕ксел╕ лише в межах блока л╕тери. }
  FrameInitScaled(F, 60, 14, 2);
  Idx := GlyphIdx(Ord('A'));
  R := DrawText(F, X0, Y0, 'A', True);
  Check(#$CB#$C1#$C4#$D2' x2: '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D4#$C5' '#$D3#$C1#$CD#$C5' '#$CC#$CF#$C7#$A6#$DE#$CE#$C5' X', R = X0 + GlyphWidth[Idx],
    IntToStr(R));
  Check(#$CB#$C1#$C4#$D2' x2: '#$D0#$A6#$CB#$D3#$C5#$CC#$A6' '#$CC#$C9#$DB#$C5' '#$D7' '#$CD#$C5#$D6#$C1#$C8' '#$CC#$A6#$D4#$C5#$D2#$C9'',
    BlackOutside(F, X0, Y0, X0 + GlyphWidth[Idx], Y0 + FontCellH) = 0,
    IntToStr(BlackOutside(F, X0, Y0, X0 + GlyphWidth[Idx], Y0 + FontCellH)));
  Check(#$CB#$C1#$C4#$D2' x2: '#$CC#$A6#$D4#$C5#$D2#$C1' '#$DA#$C1#$CA#$CD#$C1#$A4' '#$C2#$A6#$CC#$D8#$DB#$C5' '#$C6#$A6#$DA#$C9#$DE#$CE#$C9#$C8' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7', '#$CE#$A6#$D6' x1',
    CountBlack(F, 0, 0, FrameW(F), FrameH(F)) > 0);

  { 10. Кадр x2, DrawTextDim: малю╓ менше, н╕ж DrawText, ╕ не валить. }
  FrameInitScaled(F, 60, 14, 2);
  FrameInitScaled(G, 60, 14, 2);
  DrawText(F, X0, Y0, 'A', True);
  DrawTextDim(G, X0, Y0, 'A');
  Check(#$CB#$C1#$C4#$D2' x2: DrawTextDim '#$CD#$C1#$CC#$C0#$A4' '#$CD#$C5#$CE#$DB#$C5'',
    CountBlack(G, 0, 0, FrameW(G), FrameH(G)) <
      CountBlack(F, 0, 0, FrameW(F), FrameH(F)),
    Format('%d vs %d', [CountBlack(G, 0, 0, FrameW(G), FrameH(G)),
      CountBlack(F, 0, 0, FrameW(F), FrameH(F))]));
  Check(#$CB#$C1#$C4#$D2' x2: DrawTextDim '#$CD#$C1#$CC#$C0#$A4' '#$C8#$CF#$DE' '#$DD#$CF#$D3#$D8'',
    CountBlack(G, 0, 0, FrameW(G), FrameH(G)) > 0);
end;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_text_metrics_selftest --selftest');
    Halt(2);
  end;

  TestEmpty;
  TestAscii;
  TestCyrillic;
  TestFourByte;
  TestLong;
  TestBroken;
  TestGlyphTable;
  TestDrawing;

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
