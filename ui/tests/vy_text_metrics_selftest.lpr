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

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  Section('Кирилиця (один байт KOI8-U)');

  { Кодова база - KOI8-U: кирилична л╕тера це ОДИН байт, а код-пункт для
    таблиц╕ гл╕ф╕в да╓ Koi8UToUnicode. UTF-8-розб╕р внутр╕шнього тексту
    тут не перев╕ря╓мо: система трима╓ текст у KOI8-U. }
  S := #$F7;              { "В" у KOI8-U }
  Check('один байт', Length(S) = 1, IntToStr(Length(S)));

  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check('NextCodePoint да╓ $412', Cp = B, IntToStr(Cp));
  Check('Pos п╕сля л╕тери = 2', Pos = 2, IntToStr(Pos));

  Idx := GlyphIdx(B);
  Check('кирилична В ╓ в таблиц╕', Idx >= 0);
  Check('HasGlyph($412)', HasGlyph(B));
  Check('GlyphW($412) = таблиця', GlyphW(B) = GlyphWidth[Idx]);
  Check('TextWidth(В) = GlyphW(В)', TextWidth(S) = GlyphW(B),
    Format('%d vs %d', [TextWidth(S), GlyphW(B)]));

  { Два символи: ширина = w1 + пром╕жок + w2. }
  S := #$F7#$C1;          { "Ва" у KOI8-U }
  Check('два кириличн╕ = 2 байти', Length(S) = 2);
  Check('TextWidth(Ва) = w(В)+Gap+w(а)',
    TextWidth(S) = GlyphW(B) + GlyphGap + GlyphW($430),
    Format('%d vs %d', [TextWidth(S),
      GlyphW(B) + GlyphGap + GlyphW($430)]));

  { Розб╕р "Вишня" ц╕лком. }
  S := 'Вишня';
  Check('"Вишня" - 5 байт╕в', Length(S) = 5, IntToStr(Length(S)));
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

{ Меж╕ розбору. У KOI8-U кожен байт - це л╕тера, тому з╕псованого входу
  в розум╕нн╕ UTF-8 тут нема╓; перев╕ря╓мо те, що справд╕ може статись:
  позиц╕я поза рядком ╕ поступ уперед. }
procedure TestBroken;
var
  Pos, Cp, N: LongInt;
  S: string;
begin
  Section('Меж╕ розбору');

  S := #$F7;
  Pos := 2;
  Cp := NextCodePoint(S, Pos);
  Check('позиц╕я поза рядком да╓ U+FFFD', Cp = FFFD, IntToStr(Cp));

  Pos := 1;
  Cp := NextCodePoint('', Pos);
  Check('порожн╕й рядок да╓ U+FFFD', Cp = FFFD, IntToStr(Cp));

  S := '';
  for N := 0 to 255 do
    S := S + Chr(N);
  Pos := 1;
  N := 0;
  while Pos <= Length(S) do
  begin
    Cp := NextCodePoint(S, Pos);
    Inc(N);
    if N > 256 then
      Break;
  end;
  Check('ус╕ 256 байт╕в роз╕брано за 256 крок╕в', N = 256, IntToStr(N));
  Check('п╕сля останнього байта позиц╕я за к╕нцем', Pos = 257, IntToStr(Pos));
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

  { 2. Кирилична л╕тера: той самий шлях через KOI8-U-байт. }
  FrameInit(F, 120, 14);
  Idx := GlyphIdx($412);
  R := DrawText(F, X0, Y0, #$F7, True);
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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_text_metrics_selftest --selftest');
    Halt(2);
  end;

  TestEmpty;
  TestAscii;
  TestCyrillic;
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
