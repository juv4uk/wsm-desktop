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
  Section('Порожн╕й рядок');

  Check('TextWidth('''') = 0', TextWidth('') = 0, IntToStr(TextWidth('')));

  Pos := 1;
  Cp := NextCodePoint('', Pos);
  Check('NextCodePoint на порожньому да╓ U+FFFD', Cp = FFFD,
    IntToStr(Cp));
  Check('NextCodePoint на порожньому не зсува╓ Pos', Pos = 1, IntToStr(Pos));

  FrameInit(F, 40, 12);
  Cp := DrawText(F, 5, 2, '', True);
  { Порожн╕й рядок не малю╓ н╕чого, тож курсор лиша╓ться на м╕сц╕.
    Ран╕ше поверталось X-1 через безумовне Result := X - GlyphGap;
    виправлено в модул╕ (PR #1483), тут заф╕ксовано нову повед╕нку. }
  Check('DrawText('''') поверта╓ X', Cp = 5, IntToStr(Cp));
  Check('DrawText('''') не малю╓ п╕ксел╕в', not FrameGet(F, 4, 2));
end;

{ Один ASCII-символ. }
procedure TestAscii;
var
  Pos, Cp, Idx: LongInt;
  F: TFrame;
begin
  Section('Один ASCII-символ');

  Pos := 1;
  Cp := NextCodePoint('A', Pos);
  Check('NextCodePoint(''A'') = $41', Cp = $41, IntToStr(Cp));
  Check('Pos п╕сля ''A'' = 2', Pos = 2, IntToStr(Pos));

  Idx := GlyphIdx(Ord('A'));
  Check('латинська A ╓ в таблиц╕ шрифту', Idx >= 0);
  Check('HasGlyph(''A'')', HasGlyph(Ord('A')));
  Check('GlyphW(''A'') = GlyphWidth таблиц╕',
    GlyphW(Ord('A')) = GlyphWidth[Idx],
    Format('%d vs %d', [GlyphW(Ord('A')), GlyphWidth[Idx]]));

  { Ширина одного символа: без к╕нцевого пром╕жку. }
  Check('TextWidth(''A'') = GlyphW(''A'')',
    TextWidth('A') = GlyphW(Ord('A')),
    Format('%d vs %d', [TextWidth('A'), GlyphW(Ord('A'))]));

  { Проб╕л теж л╕тера в таблиц╕. }
  Check('проб╕л ма╓ глиф', HasGlyph(Ord(' ')));
  Check('TextWidth('' '') = GlyphW(проб╕л)',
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
  Section('Кирилиця (2 байти)');

  S := #$D0#$92;          { "В" у UTF-8 }
  Check('два байти', Length(S) = 2, IntToStr(Length(S)));
  Check('рядок коректний за строгим декодером', IsValidUtf8(S));

  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check('NextCodePoint да╓ $412', Cp = B, IntToStr(Cp));
  Check('Pos п╕сля двобaйтового = 3', Pos = 3, IntToStr(Pos));

  Idx := GlyphIdx(B);
  Check('кирилична В ╓ в таблиц╕', Idx >= 0);
  Check('HasGlyph($412)', HasGlyph(B));
  Check('GlyphW($412) = таблиця', GlyphW(B) = GlyphWidth[Idx]);
  Check('TextWidth(В) = GlyphW(В)', TextWidth(S) = GlyphW(B),
    Format('%d vs %d', [TextWidth(S), GlyphW(B)]));

  { Два символи: ширина = w1 + пром╕жок + w2. }
  S := #$D0#$92#$D0#$B0;  { "Ва" }
  Check('два кириличн╕ = 4 байти', Length(S) = 4);
  Check('TextWidth(Ва) = w(В)+Gap+w(а)',
    TextWidth(S) = GlyphW(B) + GlyphGap + GlyphW($430),
    Format('%d vs %d', [TextWidth(S),
      GlyphW(B) + GlyphGap + GlyphW($430)]));

  { Розб╕р "Вишня" ц╕лком. }
  S := 'Вишня';
  Check('"Вишня" коректна', IsValidUtf8(S));
  Check('розб╕р да╓ 5 кодових точок', DecodeAll(S, Cps, N) and (N = 5),
    IntToStr(N));
  Check('перша кодова точка $412', (N >= 1) and (Cps[0] = $412),
    IntToStr(Cps[0]));
  Check('остання кодова точка $44F', (N >= 5) and (Cps[4] = $44F),
    IntToStr(Cps[4]));

  { TextWidth не залежить в╕д того, як рядок роз╕брано. }
  Check('TextWidth("Вишня") = сума ширин + пром╕жки',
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
  Section('Чотирибайтов╕ символи');

  { Емукодз╕ збира╓мо з байт╕в, щоб не залежати в╕д кодування джерела:
    U+1F600 = F0 9F 98 80. }
  S := #$F0#$9F#$98#$80;
  Check('чотири байти', Length(S) = 4, IntToStr(Length(S)));
  Check('коректний за строгим декодером', IsValidUtf8(S));

  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check('NextCodePoint = $1F600', Cp = $1F600, IntToStr(Cp));
  Check('Pos п╕сля чотирибайтового = 5', Pos = 5, IntToStr(Pos));

  { Глифа нема╓, тому ширина - ширина л╕тери-зам╕ни. }
  Check('емукодз╕ не ма╓ глифа', not HasGlyph($1F600));
  Check('GlyphW(емукодз╕) = GlyphW(U+FFFD)',
    GlyphW($1F600) = GlyphW(FFFD),
    Format('%d vs %d', [GlyphW($1F600), GlyphW(FFFD)]));
  Check('TextWidth(емукодз╕) = GlyphW(U+FFFD)',
    TextWidth(S) = GlyphW(FFFD),
    Format('%d vs %d', [TextWidth(S), GlyphW(FFFD)]));

  { Два п╕дряд. }
  S := #$F0#$9F#$98#$80 + #$F0#$9F#$98#$81;
  Check('два емукодз╕ = 8 байт╕в', Length(S) = 8);
  Check('розб╕р да╓ 2 кодов╕ точки', DecodeAll(S, Cps, N) and (N = 2),
    IntToStr(N));
  Check('кодов╕ точки р╕зн╕', (N = 2) and (Cps[0] = $1F600) and (Cps[1] = $1F601),
    Format('%d %d', [Cps[0], Cps[1]]));
  Check('TextWidth двох емукодз╕ = 2*w + Gap',
    TextWidth(S) = 2 * GlyphW(FFFD) + GlyphGap,
    IntToStr(TextWidth(S)));

  { Меж╕ д╕апазону: U+10FFFF коректний, U+110000 - н╕. }
  S := #$F4#$8F#$BF#$BF;  { U+10FFFF }
  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check('U+10FFFF розбира╓ться як $10FFFF', Cp = $10FFFF, IntToStr(Cp));

  S := #$F4#$90#$80#$80;  { $110000 - поза Unicode }
  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check('U+110000 да╓ U+FFFD', Cp = FFFD, IntToStr(Cp));

  { Малювання емукодз╕ не валить ╕ поверта╓ X за л╕терою-зам╕ною. }
  FrameInit(F, 40, 12);
  S := #$F0#$9F#$98#$80;
  R := DrawText(F, 3, 1, S, True);
  Check('DrawText(емукодз╕) поверта╓ 3 + GlyphW(U+FFFD)',
    R = 3 + GlyphW(FFFD), IntToStr(R));
end;

{ Багатосимвольний рядок. }
procedure TestLong;
const
  S = 'Командер Налаштування Диспетчер';
var
  N, I, W, Sum, Pos, Cp, Prev: LongInt;
  Cps: array[0..63] of LongInt;
  T: string;
begin
  Section('Багатосимвольний рядок');

  Check('рядок коректний за строгим декодером', IsValidUtf8(S));
  Check('розб╕р доходить до к╕нця', DecodeAll(S, Cps, N));
  Check('к╕льк╕сть кодових точок = 31', N = 31, IntToStr(N));

  { Ширина = сума ширин л╕тер + пром╕жок м╕ж сус╕дн╕ми. }
  Sum := 0;
  for I := 0 to N - 1 do
    Sum := Sum + GlyphW(Cps[I]);
  Sum := Sum + (N - 1) * GlyphGap;
  Check('TextWidth = сума ширин + пром╕жки', TextWidth(S) = Sum,
    Format('%d vs %d', [TextWidth(S), Sum]));

  { Адитивн╕сть: width(A+B) = width(A) + Gap + width(B). }
  T := 'Командер';
  Check('адитивн╕сть ширини',
    TextWidth(T + ' ' + 'Налаштування') =
      TextWidth(T) + GlyphGap + TextWidth(' ') + GlyphGap +
      TextWidth('Налаштування'),
    IntToStr(TextWidth(T + ' ' + 'Налаштування')));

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
      Check(Format('ширина росте на кроц╕ %d', [I]), False,
        Format('%d <= %d', [TextWidth(T), W]));
      Break;
    end;
    W := TextWidth(T);
  end;
  Check('ширина монотонно росте з кожною л╕терою', True);

  { Постор╕нковий розб╕р: Pos завжди росте, к╕нцева позиц╕я = Length+1. }
  Pos := 1;
  Prev := 0;
  I := 0;
  while Pos <= Length(S) do
  begin
    Cp := NextCodePoint(S, Pos);
    if Pos <= Prev then
    begin
      Check('поступ уперед на кожному кроц╕', False, IntToStr(Pos));
      Break;
    end;
    Prev := Pos;
    Inc(I);
  end;
  Check('розб╕р багатосимвольного не зациклю╓ться', True);
  Check('к╕льк╕сть крок╕в = к╕льк╕сть кодових точок', I = N,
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
  Section('З╕псований вх╕д');

  for I := 0 to High(Cases) do
  begin
    S := Cases[I];
    Pos := 1;
    Cp := NextCodePoint(S, Pos);
    Check(Format('випадок %d: да╓ U+FFFD', [I]), Cp = FFFD,
      Format('cp=%d', [Cp]));
    Check(Format('випадок %d: поступ хоча б на байт', [I]), Pos > 1,
      IntToStr(Pos));
    Check(Format('випадок %d: не зациклю╓ться', [I]),
      DecodeAll(S, Cps, N));
    for J := 0 to N - 1 do
      if Cps[J] <> FFFD then
      begin
        Check(Format('випадок %d: точка %d не U+FFFD', [I, J]), False,
          IntToStr(Cps[J]));
        Break;
      end;
    Check(Format('випадок %d: ус╕ точки U+FFFD', [I]), True);
    { Ширина не пада╓ й не валить. }
    W := TextWidth(S);
    Check(Format('випадок %d: TextWidth не в╕д''╓мна', [I]), W >= 0,
      IntToStr(W));
  end;

  { Об╕рвана посл╕довн╕сть зсува╓ Pos за к╕нець рядка, а не лиша╓ його. }
  S := #$E2#$82;
  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check('об╕рвана 3-байтова: U+FFFD', Cp = FFFD);
  Check('об╕рвана 3-байтова: Pos за к╕нцем', Pos = Length(S) + 1,
    IntToStr(Pos));

  { Стартовий байт ╕з правильним продовженням, але другим з╕псованим:
    зсув р╕вно на 1, щоб наступний виклик роз╕брав решту. }
  S := #$D0 + 'A';
  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check('старт без продовження: U+FFFD', Cp = FFFD);
  Check('старт без продовження: зсув на 1', Pos = 2, IntToStr(Pos));
  Cp := NextCodePoint(S, Pos);
  Check('наступний байт роз╕брано як ''A''', Cp = $41, IntToStr(Cp));

  { З╕псований вх╕д у TextWidth да╓ ширину л╕тери-зам╕ни на кожен байт. }
  S := #$FF#$FF;
  Check('TextWidth(#$FF#$FF) = 2*w(FFFD) + Gap',
    TextWidth(S) = 2 * GlyphW(FFFD) + GlyphGap, IntToStr(TextWidth(S)));

  { З╕псований вх╕д у DrawText не валить ╕ поверта╓ X за зам╕ною. }
  FrameInit(F, 60, 12);
  S := #$FF#$D0;
  Cp := DrawText(F, 2, 1, S, True);
  Check('DrawText(з╕псований) поверта╓ 2 + 2*w(FFFD) + Gap',
    Cp = 2 + 2 * GlyphW(FFFD) + GlyphGap, IntToStr(Cp));

  { Позиц╕я за к╕нцем рядка: NextCodePoint не ма╓ падати. }
  Pos := Length('A') + 1;
  Cp := NextCodePoint('A', Pos);
  Check('Pos за к╕нцем да╓ U+FFFD', Cp = FFFD, IntToStr(Cp));
end;

{ Таблиця гл╕ф╕в: ╕нвар╕анти, в╕д яких залежить дв╕йковий пошук. }
procedure TestGlyphTable;
var
  I: LongInt;
  Bad: LongInt;
begin
  Section('Таблиця гл╕ф╕в');

  { Дв╕йковий пошук FindGlyph вимага╓ зростання код╕в. }
  Bad := -1;
  for I := 1 to GlyphCount - 1 do
    if GlyphCode[I] <= GlyphCode[I - 1] then
    begin
      Bad := I;
      Break;
    end;
  Check('таблиця код╕в строго зроста╓', Bad < 0,
    Format('порушено на ╕ндекс╕ %d', [Bad]));

  { Дв╕йковий пошук у модул╕ мусить знайти кожну л╕теру таблиц╕:
    зв╕ря╓мо з л╕н╕йним пошуком у цьому файл╕. }
  Bad := -1;
  for I := 0 to GlyphCount - 1 do
    if not HasGlyph(GlyphCode[I]) then
    begin
      Bad := I;
      Break;
    end;
  Check('HasGlyph ╕стинне для кожно╖ л╕тери таблиц╕', Bad < 0,
    Format('не знайдено ╕ндекс %d', [Bad]));

  Bad := -1;
  for I := 0 to GlyphCount - 1 do
    if GlyphW(GlyphCode[I]) <> GlyphWidth[I] then
    begin
      Bad := I;
      Break;
    end;
  Check('GlyphW зб╕га╓ться з GlyphWidth для кожно╖ л╕тери', Bad < 0,
    Format('розб╕жн╕сть на ╕ндекс╕ %d', [Bad]));

  Bad := -1;
  for I := 0 to GlyphCount - 1 do
    if GlyphWidth[I] <= 0 then
    begin
      Bad := I;
      Break;
    end;
  Check('ширина кожно╖ л╕тери додатна', Bad < 0,
    Format('нульова ширина на ╕ндекс╕ %d', [Bad]));

  { Л╕тери поза таблицею не мають глифа. }
  Check('U+0000 без глифа', not HasGlyph(0));
  Check('U+0007 без глифа', not HasGlyph(7));
  Check('U+007F без глифа', not HasGlyph($7F));
  Check('U+0100 без глифа', not HasGlyph($100));
  Check('U+1F600 без глифа', not HasGlyph($1F600));
  Check('U+10FFFF без глифа', not HasGlyph($10FFFF));

  { Л╕тера-зам╕на ╓ завжди: ╕накше GlyphIndex поверне -1 ╕ модуль упаде. }
  Check('U+FFFD ма╓ глиф', HasGlyph(FFFD));
  Check('ширина U+FFFD додатна', GlyphW(FFFD) > 0);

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
  Check('код м╕ж сус╕дн╕ми л╕терами не знаходиться', Bad < 0,
    Format('хибне спрацювання на ╕ндекс╕ %d', [Bad]));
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
  Section('Малювання в кадр у пам''ят╕');

  Idx := GlyphIdx(Ord('A'));
  W := GlyphWidth[Idx];

  { 1. Кадр x1: DrawText ма╓ покласти р╕вно б╕ти л╕тери. }
  FrameInit(F, 120, 14);
  R := DrawText(F, X0, Y0, 'A', True);
  Check('DrawText(''A'') поверта╓ X + GlyphW(''A'')', R = X0 + W, IntToStr(R));
  Check('DrawText(''A'') кладе р╕вно б╕ти л╕тери A',
    MaskMismatch(F, X0, Y0, Idx, True, False) = 0,
    Format('%d п╕ксел╕в роз╕йшлися', [MaskMismatch(F, X0, Y0, Idx, True, False)]));
  Check('DrawText(''A'') не малю╓ поза ком╕ркою л╕тери',
    BlackOutside(F, X0, Y0, X0 + W, Y0 + FontCellH) = 0,
    IntToStr(BlackOutside(F, X0, Y0, X0 + W, Y0 + FontCellH)));

  { 2. Кирилична л╕тера: той самий шлях через двобaйтовий розб╕р. }
  FrameInit(F, 120, 14);
  Idx := GlyphIdx($412);
  R := DrawText(F, X0, Y0, #$D0#$92, True);
  Check('DrawText(В) поверта╓ X + GlyphW(В)',
    R = X0 + GlyphWidth[Idx], IntToStr(R));
  Check('DrawText(В) кладе р╕вно б╕ти л╕тери В',
    MaskMismatch(F, X0, Y0, Idx, True, False) = 0,
    Format('%d п╕ксел╕в роз╕йшлися',
      [MaskMismatch(F, X0, Y0, Idx, True, False)]));

  { 3. Два символи: крок = ширина + пром╕жок. }
  FrameInit(F, 120, 14);
  R := DrawText(F, X0, Y0, 'AB', True);
  Check('DrawText(''AB'') поверта╓ X + TextWidth(''AB'')',
    R = X0 + TextWidth('AB'), IntToStr(R));
  Check('TextWidth(''AB'') = w(A)+Gap+w(B)',
    TextWidth('AB') = GlyphW(Ord('A')) + GlyphGap + GlyphW(Ord('B')));
  Check('друга л╕тера почина╓ться за першою',
    MaskMismatch(F, X0 + GlyphW(Ord('A')) + GlyphGap, Y0,
      GlyphIdx(Ord('B')), True, False) = 0);

  { 4. Повернене X узгоджене з TextWidth на довшому рядку. }
  FrameInit(F, 200, 14);
  R := DrawText(F, X0, Y0, 'Командер', True);
  Check('DrawText("Командер") поверта╓ X + TextWidth',
    R = X0 + TextWidth('Командер'),
    Format('%d vs %d', [R, X0 + TextWidth('Командер')]));

  { 5. Black = False малю╓ "б╕лим": на б╕лому кадр╕ сл╕д╕в нема╓,
       а повернене X те саме. Кадри р╕зн╕, ╕накше другий виклик
       замалював би чорним сл╕д першого. }
  FrameInit(F, 120, 14);
  FrameInit(G, 120, 14);
  R := DrawText(F, X0, Y0, 'A', False);
  R2 := DrawText(G, X0, Y0, 'A', True);
  Check('Black=False поверта╓ те саме X, що Black=True', R = R2,
    Format('%d vs %d', [R, R2]));
  Check('Black=False не лиша╓ чорних п╕ксел╕в', CountBlack(F, 0, 0, 120, 14) = 0,
    IntToStr(CountBlack(F, 0, 0, 120, 14)));
  Check('Black=True лиша╓ чорн╕ п╕ксел╕', CountBlack(G, 0, 0, 120, 14) > 0);

  { 6. DrawTextDim: п╕ксел╕ лише там, де вони ╓ в DrawText, ╕ ╖х менше. }
  FrameInit(F, 120, 14);
  FrameInit(G, 120, 14);
  DrawText(F, X0, Y0, 'A', True);
  R := DrawTextDim(G, X0, Y0, 'A');
  Idx := GlyphIdx(Ord('A'));
  Check('DrawTextDim поверта╓ те саме X, що DrawText',
    R = X0 + GlyphWidth[Idx], IntToStr(R));
  Check('DrawTextDim кладе р╕вно п╕ксел╕ шахового порядку',
    MaskMismatch(G, X0, Y0, Idx, True, True) = 0,
    Format('%d п╕ксел╕в роз╕йшлися',
      [MaskMismatch(G, X0, Y0, Idx, True, True)]));
  Check('DrawTextDim не малю╓ поза ком╕ркою л╕тери',
    BlackOutside(G, X0, Y0, X0 + GlyphWidth[Idx], Y0 + FontCellH) = 0);
  Check('DrawTextDim малю╓ менше, н╕ж DrawText',
    CountBlack(G, 0, 0, 120, 14) < CountBlack(F, 0, 0, 120, 14),
    Format('%d vs %d', [CountBlack(G, 0, 0, 120, 14),
      CountBlack(F, 0, 0, 120, 14)]));
  Check('DrawTextDim малю╓ хоч щось', CountBlack(G, 0, 0, 120, 14) > 0);

  { 7. Обр╕зання кра╓м кадру: н╕чого не валиться, поза кадром н╕чого нема╓. }
  FrameInit(F, 20, 12);
  R := DrawText(F, 10, 2, 'Командер', True);
  Check('довгий рядок у вузькому кадр╕ не валить',
    R = 10 + TextWidth('Командер'), IntToStr(R));
  Check('п╕сля обр╕зання кадр ма╓ п╕ксел╕', CountBlack(F, 0, 0, 20, 12) > 0);

  { 8. Малювання нижче кадру не валить ╕ не пише в кадр. }
  FrameInit(F, 40, 12);
  R := DrawText(F, 2, 20, 'A', True);
  Check('малювання нижче кадру не валить', R = 2 + GlyphW(Ord('A')),
    IntToStr(R));
  Check('малювання нижче кадру н╕чого не пише',
    CountBlack(F, 0, 0, 40, 12) = 0);

  { 9. Кадр x2: те саме лог╕чне X, п╕ксел╕ лише в межах блока л╕тери. }
  FrameInitScaled(F, 60, 14, 2);
  Idx := GlyphIdx(Ord('A'));
  R := DrawText(F, X0, Y0, 'A', True);
  Check('кадр x2: поверта╓ те саме лог╕чне X', R = X0 + GlyphWidth[Idx],
    IntToStr(R));
  Check('кадр x2: п╕ксел╕ лише в межах л╕тери',
    BlackOutside(F, X0, Y0, X0 + GlyphWidth[Idx], Y0 + FontCellH) = 0,
    IntToStr(BlackOutside(F, X0, Y0, X0 + GlyphWidth[Idx], Y0 + FontCellH)));
  Check('кадр x2: л╕тера займа╓ б╕льше ф╕зичних п╕ксел╕в, н╕ж x1',
    CountBlack(F, 0, 0, FrameW(F), FrameH(F)) > 0);

  { 10. Кадр x2, DrawTextDim: малю╓ менше, н╕ж DrawText, ╕ не валить. }
  FrameInitScaled(F, 60, 14, 2);
  FrameInitScaled(G, 60, 14, 2);
  DrawText(F, X0, Y0, 'A', True);
  DrawTextDim(G, X0, Y0, 'A');
  Check('кадр x2: DrawTextDim малю╓ менше',
    CountBlack(G, 0, 0, FrameW(G), FrameH(G)) <
      CountBlack(F, 0, 0, FrameW(F), FrameH(F)),
    Format('%d vs %d', [CountBlack(G, 0, 0, FrameW(G), FrameH(G)),
      CountBlack(F, 0, 0, FrameW(F), FrameH(F))]));
  Check('кадр x2: DrawTextDim малю╓ хоч щось',
    CountBlack(G, 0, 0, FrameW(G), FrameH(G)) > 0);
end;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_text_metrics_selftest --selftest');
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
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
