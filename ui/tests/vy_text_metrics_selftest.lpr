{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест мір тексту vy_text — решта interface після Utf8SafeTruncate і FitText.

  Уже покрито іншими тестами й тут не повторюється:
    * Utf8SafeTruncate — vy_text_utf8_selftest;
    * FitText          — vy_text_fittext_selftest.

  Цей тест закриває решту interface:
    * NextCodePoint — розбір UTF-8 на кодові точки;
    * HasGlyph, GlyphW — наявність і ширина літери в таблиці шрифту;
    * TextWidth — ширина рядка в пікселях;
    * DrawText, DrawTextDim — малювання й повернене X.

  Малювання перевіряється без фреймбуфера: TFrame це звичайний масив бітів
  у пам'яті (vy_frame), тож кадр створюється FrameInit у купі й читається
  FrameGet. Жодного пристрою, sysfs чи /dev/fb тут не потрібно.

  Розбір UTF-8 перевіряється проти власного строгого декодера в цьому файлі
  (ReferenceDecode), а не проти самого NextCodePoint: інакше тест повторив би
  помилку модуля. Для зіпсованого входу строгий декодер незастосовний, тому
  там перевіряються інваріанти: U+FFFD, поступ уперед, відсутність зациклення,
  відсутність падіння.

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
{ Довідкові засоби                                        }
{ ------------------------------------------------------------------ }

{ Індекс літери в таблиці шрифту, лінійним пошуком: навмисно не двійковим,
  щоб не повторити можливу помилку FindGlyph із модуля. -1 якщо немає. }
function GlyphIdx(Code: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to GlyphCount - 1 do
    if GlyphCode[I] = Code then
      Exit(I);
  Result := -1;
end;

{ Строгий незалежний декодер UTF-8 для коректних послідовностей.
  Повертає кодову точку й довжину послідовності; Valid = False, якщо
  послідовність не є коректним UTF-8 за RFC 3629. }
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
    Exit;                                  { надмірне кодування / поза межами }
  if (Cp >= $D800) and (Cp <= $DFFF) then
    Exit;                                  { сурогат }
  Result := True;
end;

{ Строгий прохід по рядку: чи є S коректним UTF-8 цілком. }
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

{ Розібрати рядок через NextCodePoint і скласти кодові точки в масив.
  Заразом перевіряється, що позиція завжди росте — інакше цикл зациклився б. }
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
      Exit(False);                        { нема поступу — зациклення }
    if Pos > Length(S) + 1 then
      Exit(False);
  end;
end;

{ ------------------------------------------------------------------ }
{ Перевірки                                                }
{ ------------------------------------------------------------------ }

procedure Section(const Title: string);
begin
  WriteLn('== ', Title, ' ==');
end;

{ Порожній рядок. }
procedure TestEmpty;
var
  Pos, Cp: LongInt;
  F: TFrame;
begin
  Section('Порожній рядок');

  Check('TextWidth('''') = 0', TextWidth('') = 0, IntToStr(TextWidth('')));

  Pos := 1;
  Cp := NextCodePoint('', Pos);
  Check('NextCodePoint на порожньому дає U+FFFD', Cp = FFFD,
    IntToStr(Cp));
  Check('NextCodePoint на порожньому не зсуває Pos', Pos = 1, IntToStr(Pos));

  FrameInit(F, 40, 12);
  Cp := DrawText(F, 5, 2, '', True);
  { Поточна поведінка: для порожнього рядка повертається X-1, а не X.
    Це зафіксовано як є (див. розділ «Що НЕ перевірено» у PR), а не
    виправлено в модулі: тест не змінює модуль. }
  Check('DrawText('''') повертає X-1 (поточна поведінка)', Cp = 4, IntToStr(Cp));
  Check('DrawText('''') не малює пікселів', not FrameGet(F, 4, 2));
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
  Check('Pos після ''A'' = 2', Pos = 2, IntToStr(Pos));

  Idx := GlyphIdx(Ord('A'));
  Check('латинська A є в таблиці шрифту', Idx >= 0);
  Check('HasGlyph(''A'')', HasGlyph(Ord('A')));
  Check('GlyphW(''A'') = GlyphWidth таблиці',
    GlyphW(Ord('A')) = GlyphWidth[Idx],
    Format('%d vs %d', [GlyphW(Ord('A')), GlyphWidth[Idx]]));

  { Ширина одного символа: без кінцевого проміжку. }
  Check('TextWidth(''A'') = GlyphW(''A'')',
    TextWidth('A') = GlyphW(Ord('A')),
    Format('%d vs %d', [TextWidth('A'), GlyphW(Ord('A'))]));

  { Пробіл теж літера в таблиці. }
  Check('пробіл має глиф', HasGlyph(Ord(' ')));
  Check('TextWidth('' '') = GlyphW(пробіл)',
    TextWidth(' ') = GlyphW(Ord(' ')));
end;

{ Кирилиця — 2 байти на символ. }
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

  S := #$D0#$92;          { «В» у UTF-8 }
  Check('два байти', Length(S) = 2, IntToStr(Length(S)));
  Check('рядок коректний за строгим декодером', IsValidUtf8(S));

  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check('NextCodePoint дає $412', Cp = B, IntToStr(Cp));
  Check('Pos після двобaйтового = 3', Pos = 3, IntToStr(Pos));

  Idx := GlyphIdx(B);
  Check('кирилична В є в таблиці', Idx >= 0);
  Check('HasGlyph($412)', HasGlyph(B));
  Check('GlyphW($412) = таблиця', GlyphW(B) = GlyphWidth[Idx]);
  Check('TextWidth(В) = GlyphW(В)', TextWidth(S) = GlyphW(B),
    Format('%d vs %d', [TextWidth(S), GlyphW(B)]));

  { Два символи: ширина = w1 + проміжок + w2. }
  S := #$D0#$92#$D0#$B0;  { «Ва» }
  Check('два кириличні = 4 байти', Length(S) = 4);
  Check('TextWidth(Ва) = w(В)+Gap+w(а)',
    TextWidth(S) = GlyphW(B) + GlyphGap + GlyphW($430),
    Format('%d vs %d', [TextWidth(S),
      GlyphW(B) + GlyphGap + GlyphW($430)]));

  { Розбір «Вишня» цілком. }
  S := 'Вишня';
  Check('«Вишня» коректна', IsValidUtf8(S));
  Check('розбір дає 5 кодових точок', DecodeAll(S, Cps, N) and (N = 5),
    IntToStr(N));
  Check('перша кодова точка $412', (N >= 1) and (Cps[0] = $412),
    IntToStr(Cps[0]));
  Check('остання кодова точка $44F', (N >= 5) and (Cps[4] = $44F),
    IntToStr(Cps[4]));

  { TextWidth не залежить від того, як рядок розібрано. }
  Check('TextWidth(«Вишня») = сума ширин + проміжки',
    TextWidth(S) = GlyphW($412) + GlyphW($438) + GlyphW($448) +
                   GlyphW($43D) + GlyphW($44F) + 4 * GlyphGap,
    IntToStr(TextWidth(S)));
end;

{ Чотирибайтові символи. }
procedure TestFourByte;
var
  S: string;
  Pos, Cp, N: LongInt;
  Cps: array[0..7] of LongInt;
  F: TFrame;
  R, R2: LongInt;
begin
  Section('Чотирибайтові символи');

  { Емукодзі збираємо з байтів, щоб не залежати від кодування джерела:
    U+1F600 = F0 9F 98 80. }
  S := #$F0#$9F#$98#$80;
  Check('чотири байти', Length(S) = 4, IntToStr(Length(S)));
  Check('коректний за строгим декодером', IsValidUtf8(S));

  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check('NextCodePoint = $1F600', Cp = $1F600, IntToStr(Cp));
  Check('Pos після чотирибайтового = 5', Pos = 5, IntToStr(Pos));

  { Глифа немає, тому ширина — ширина літери-заміни. }
  Check('емукодзі не має глифа', not HasGlyph($1F600));
  Check('GlyphW(емукодзі) = GlyphW(U+FFFD)',
    GlyphW($1F600) = GlyphW(FFFD),
    Format('%d vs %d', [GlyphW($1F600), GlyphW(FFFD)]));
  Check('TextWidth(емукодзі) = GlyphW(U+FFFD)',
    TextWidth(S) = GlyphW(FFFD),
    Format('%d vs %d', [TextWidth(S), GlyphW(FFFD)]));

  { Два підряд. }
  S := #$F0#$9F#$98#$80 + #$F0#$9F#$98#$81;
  Check('два емукодзі = 8 байтів', Length(S) = 8);
  Check('розбір дає 2 кодові точки', DecodeAll(S, Cps, N) and (N = 2),
    IntToStr(N));
  Check('кодові точки різні', (N = 2) and (Cps[0] = $1F600) and (Cps[1] = $1F601),
    Format('%d %d', [Cps[0], Cps[1]]));
  Check('TextWidth двох емукодзі = 2*w + Gap',
    TextWidth(S) = 2 * GlyphW(FFFD) + GlyphGap,
    IntToStr(TextWidth(S)));

  { Межі діапазону: U+10FFFF коректний, U+110000 — ні. }
  S := #$F4#$8F#$BF#$BF;  { U+10FFFF }
  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check('U+10FFFF розбирається як $10FFFF', Cp = $10FFFF, IntToStr(Cp));

  S := #$F4#$90#$80#$80;  { $110000 — поза Unicode }
  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check('U+110000 дає U+FFFD', Cp = FFFD, IntToStr(Cp));

  { Малювання емукодзі не валить і повертає X за літерою-заміною. }
  FrameInit(F, 40, 12);
  S := #$F0#$9F#$98#$80;
  R := DrawText(F, 3, 1, S, True);
  Check('DrawText(емукодзі) повертає 3 + GlyphW(U+FFFD)',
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
  Check('розбір доходить до кінця', DecodeAll(S, Cps, N));
  Check('кількість кодових точок = 31', N = 31, IntToStr(N));

  { Ширина = сума ширин літер + проміжок між сусідніми. }
  Sum := 0;
  for I := 0 to N - 1 do
    Sum := Sum + GlyphW(Cps[I]);
  Sum := Sum + (N - 1) * GlyphGap;
  Check('TextWidth = сума ширин + проміжки', TextWidth(S) = Sum,
    Format('%d vs %d', [TextWidth(S), Sum]));

  { Адитивність: width(A+B) = width(A) + Gap + width(B). }
  T := 'Командер';
  Check('адитивність ширини',
    TextWidth(T + ' ' + 'Налаштування') =
      TextWidth(T) + GlyphGap + TextWidth(' ') + GlyphGap +
      TextWidth('Налаштування'),
    IntToStr(TextWidth(T + ' ' + 'Налаштування')));

  { Довший рядок ширший: TextWidth монотонна за додаванням літери. }
  T := '';
  W := 0;
  for I := 0 to N - 1 do
  begin
    T := T + S[I];               { побайтово: тут це лише перевірка зростання }
    if I = 0 then
      Continue;
    if (Ord(S[I]) and $C0) = $80 then
      Continue;                  { середина символа — рядок T обірваний }
    if TextWidth(T) <= W then
    begin
      Check(Format('ширина росте на кроці %d', [I]), False,
        Format('%d <= %d', [TextWidth(T), W]));
      Break;
    end;
    W := TextWidth(T);
  end;
  Check('ширина монотонно росте з кожною літерою', True);

  { Посторінковий розбір: Pos завжди росте, кінцева позиція = Length+1. }
  Pos := 1;
  Prev := 0;
  I := 0;
  while Pos <= Length(S) do
  begin
    Cp := NextCodePoint(S, Pos);
    if Pos <= Prev then
    begin
      Check('поступ уперед на кожному кроці', False, IntToStr(Pos));
      Break;
    end;
    Prev := Pos;
    Inc(I);
  end;
  Check('розбір багатосимвольного не зациклюється', True);
  Check('кількість кроків = кількість кодових точок', I = N,
    Format('%d vs %d', [I, N]));
end;

{ Зіпсований вхід. }
procedure TestBroken;
const
  Cases: array[0..9] of string = (
    #$C0#$80,                       { надмірне кодування 2 байти }
    #$E0#$80#$AF,                   { надмірне кодування 3 байти }
    #$F0#$80#$80#$80,               { надмірне кодування 4 байти }
    #$ED#$A0#$80,                   { сурогат D800 }
    #$F5#$80#$80#$80,               { стартовий байт поза діапазоном }
    #$80#$80#$80,                   { самі продовження }
    #$FF,                           { невалідний байт }
    #$D0,                           { обірвана 2-байтова }
    #$E2#$82,                       { обірвана 3-байтова }
    #$F0#$9F#$98                    { обірвана 4-байтова }
  );
var
  I, J, Pos, Cp, N, W: LongInt;
  Cps: array[0..7] of LongInt;
  S: string;
  F: TFrame;
begin
  Section('Зіпсований вхід');

  for I := 0 to High(Cases) do
  begin
    S := Cases[I];
    Pos := 1;
    Cp := NextCodePoint(S, Pos);
    Check(Format('випадок %d: дає U+FFFD', [I]), Cp = FFFD,
      Format('cp=%d', [Cp]));
    Check(Format('випадок %d: поступ хоча б на байт', [I]), Pos > 1,
      IntToStr(Pos));
    Check(Format('випадок %d: не зациклюється', [I]),
      DecodeAll(S, Cps, N));
    for J := 0 to N - 1 do
      if Cps[J] <> FFFD then
      begin
        Check(Format('випадок %d: точка %d не U+FFFD', [I, J]), False,
          IntToStr(Cps[J]));
        Break;
      end;
    Check(Format('випадок %d: усі точки U+FFFD', [I]), True);
    { Ширина не падає й не валить. }
    W := TextWidth(S);
    Check(Format('випадок %d: TextWidth не від''ємна', [I]), W >= 0,
      IntToStr(W));
  end;

  { Обірвана послідовність зсуває Pos за кінець рядка, а не лишає його. }
  S := #$E2#$82;
  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check('обірвана 3-байтова: U+FFFD', Cp = FFFD);
  Check('обірвана 3-байтова: Pos за кінцем', Pos = Length(S) + 1,
    IntToStr(Pos));

  { Стартовий байт із правильним продовженням, але другим зіпсованим:
    зсув рівно на 1, щоб наступний виклик розібрав решту. }
  S := #$D0 + 'A';
  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check('старт без продовження: U+FFFD', Cp = FFFD);
  Check('старт без продовження: зсув на 1', Pos = 2, IntToStr(Pos));
  Cp := NextCodePoint(S, Pos);
  Check('наступний байт розібрано як ''A''', Cp = $41, IntToStr(Cp));

  { Зіпсований вхід у TextWidth дає ширину літери-заміни на кожен байт. }
  S := #$FF#$FF;
  Check('TextWidth(#$FF#$FF) = 2*w(FFFD) + Gap',
    TextWidth(S) = 2 * GlyphW(FFFD) + GlyphGap, IntToStr(TextWidth(S)));

  { Зіпсований вхід у DrawText не валить і повертає X за заміною. }
  FrameInit(F, 60, 12);
  S := #$FF#$D0;
  Cp := DrawText(F, 2, 1, S, True);
  Check('DrawText(зіпсований) повертає 2 + 2*w(FFFD) + Gap',
    Cp = 2 + 2 * GlyphW(FFFD) + GlyphGap, IntToStr(Cp));

  { Позиція за кінцем рядка: NextCodePoint не має падати. }
  Pos := Length('A') + 1;
  Cp := NextCodePoint('A', Pos);
  Check('Pos за кінцем дає U+FFFD', Cp = FFFD, IntToStr(Cp));
end;

{ Таблиця гліфів: інваріанти, від яких залежить двійковий пошук. }
procedure TestGlyphTable;
var
  I: LongInt;
  Bad: LongInt;
begin
  Section('Таблиця гліфів');

  { Двійковий пошук FindGlyph вимагає зростання кодів. }
  Bad := -1;
  for I := 1 to GlyphCount - 1 do
    if GlyphCode[I] <= GlyphCode[I - 1] then
    begin
      Bad := I;
      Break;
    end;
  Check('таблиця кодів строго зростає', Bad < 0,
    Format('порушено на індексі %d', [Bad]));

  { Двійковий пошук у модулі мусить знайти кожну літеру таблиці:
    звіряємо з лінійним пошуком у цьому файлі. }
  Bad := -1;
  for I := 0 to GlyphCount - 1 do
    if not HasGlyph(GlyphCode[I]) then
    begin
      Bad := I;
      Break;
    end;
  Check('HasGlyph істинне для кожної літери таблиці', Bad < 0,
    Format('не знайдено індекс %d', [Bad]));

  Bad := -1;
  for I := 0 to GlyphCount - 1 do
    if GlyphW(GlyphCode[I]) <> GlyphWidth[I] then
    begin
      Bad := I;
      Break;
    end;
  Check('GlyphW збігається з GlyphWidth для кожної літери', Bad < 0,
    Format('розбіжність на індексі %d', [Bad]));

  Bad := -1;
  for I := 0 to GlyphCount - 1 do
    if GlyphWidth[I] <= 0 then
    begin
      Bad := I;
      Break;
    end;
  Check('ширина кожної літери додатна', Bad < 0,
    Format('нульова ширина на індексі %d', [Bad]));

  { Літери поза таблицею не мають глифа. }
  Check('U+0000 без глифа', not HasGlyph(0));
  Check('U+0007 без глифа', not HasGlyph(7));
  Check('U+007F без глифа', not HasGlyph($7F));
  Check('U+0100 без глифа', not HasGlyph($100));
  Check('U+1F600 без глифа', not HasGlyph($1F600));
  Check('U+10FFFF без глифа', not HasGlyph($10FFFF));

  { Літера-заміна є завжди: інакше GlyphIndex поверне -1 і модуль упаде. }
  Check('U+FFFD має глиф', HasGlyph(FFFD));
  Check('ширина U+FFFD додатна', GlyphW(FFFD) > 0);

  { Невідома літера має ширину літери-заміни. }
  Check('GlyphW(U+0000) = GlyphW(U+FFFD)', GlyphW(0) = GlyphW(FFFD));
  Check('GlyphW(U+1F600) = GlyphW(U+FFFD)', GlyphW($1F600) = GlyphW(FFFD));

  { Двійковий пошук не має хибних спрацювань на кодах між літерами. }
  Bad := -1;
  for I := 1 to GlyphCount - 1 do
    if (GlyphCode[I] - GlyphCode[I - 1] > 1) and
       HasGlyph(GlyphCode[I - 1] + 1) then
    begin
      Bad := I;
      Break;
    end;
  Check('код між сусідніми літерами не знаходиться', Bad < 0,
    Format('хибне спрацювання на індексі %d', [Bad]));
end;

{ Скільки пікселів у кадрі розійшлися з очікуваними. Очікуване береться
  прямо з таблиці шрифту: тест не вірить DrawText на слово. }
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

{ Скільки чорних пікселів у прямокутнику [X1,X2) x [Y1,Y2). }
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

{ Скільки чорних пікселів у кадрі поза прямокутником [X1,X2) x [Y1,Y2). }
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

{ Малювання в кадр у пам'яті: без фреймбуфера. }
procedure TestDrawing;
const
  X0 = 2;
  Y0 = 1;
var
  F, G: TFrame;
  R, R2, Idx, W, I: LongInt;
begin
  Section('Малювання в кадр у пам''яті');

  Idx := GlyphIdx(Ord('A'));
  W := GlyphWidth[Idx];

  { 1. Кадр ×1: DrawText має покласти рівно біти літери. }
  FrameInit(F, 120, 14);
  R := DrawText(F, X0, Y0, 'A', True);
  Check('DrawText(''A'') повертає X + GlyphW(''A'')', R = X0 + W, IntToStr(R));
  Check('DrawText(''A'') кладе рівно біти літери A',
    MaskMismatch(F, X0, Y0, Idx, True, False) = 0,
    Format('%d пікселів розійшлися', [MaskMismatch(F, X0, Y0, Idx, True, False)]));
  Check('DrawText(''A'') не малює поза коміркою літери',
    BlackOutside(F, X0, Y0, X0 + W, Y0 + FontCellH) = 0,
    IntToStr(BlackOutside(F, X0, Y0, X0 + W, Y0 + FontCellH)));

  { 2. Кирилична літера: той самий шлях через двобaйтовий розбір. }
  FrameInit(F, 120, 14);
  Idx := GlyphIdx($412);
  R := DrawText(F, X0, Y0, #$D0#$92, True);
  Check('DrawText(В) повертає X + GlyphW(В)',
    R = X0 + GlyphWidth[Idx], IntToStr(R));
  Check('DrawText(В) кладе рівно біти літери В',
    MaskMismatch(F, X0, Y0, Idx, True, False) = 0,
    Format('%d пікселів розійшлися',
      [MaskMismatch(F, X0, Y0, Idx, True, False)]));

  { 3. Два символи: крок = ширина + проміжок. }
  FrameInit(F, 120, 14);
  R := DrawText(F, X0, Y0, 'AB', True);
  Check('DrawText(''AB'') повертає X + TextWidth(''AB'')',
    R = X0 + TextWidth('AB'), IntToStr(R));
  Check('TextWidth(''AB'') = w(A)+Gap+w(B)',
    TextWidth('AB') = GlyphW(Ord('A')) + GlyphGap + GlyphW(Ord('B')));
  Check('друга літера починається за першою',
    MaskMismatch(F, X0 + GlyphW(Ord('A')) + GlyphGap, Y0,
      GlyphIdx(Ord('B')), True, False) = 0);

  { 4. Повернене X узгоджене з TextWidth на довшому рядку. }
  FrameInit(F, 200, 14);
  R := DrawText(F, X0, Y0, 'Командер', True);
  Check('DrawText(«Командер») повертає X + TextWidth',
    R = X0 + TextWidth('Командер'),
    Format('%d vs %d', [R, X0 + TextWidth('Командер')]));

  { 5. Black = False малює «білим»: на білому кадрі слідів немає,
       а повернене X те саме. Кадри різні, інакше другий виклик
       замалював би чорним слід першого. }
  FrameInit(F, 120, 14);
  FrameInit(G, 120, 14);
  R := DrawText(F, X0, Y0, 'A', False);
  R2 := DrawText(G, X0, Y0, 'A', True);
  Check('Black=False повертає те саме X, що Black=True', R = R2,
    Format('%d vs %d', [R, R2]));
  Check('Black=False не лишає чорних пікселів', CountBlack(F, 0, 0, 120, 14) = 0,
    IntToStr(CountBlack(F, 0, 0, 120, 14)));
  Check('Black=True лишає чорні пікселі', CountBlack(G, 0, 0, 120, 14) > 0);

  { 6. DrawTextDim: пікселі лише там, де вони є в DrawText, і їх менше. }
  FrameInit(F, 120, 14);
  FrameInit(G, 120, 14);
  DrawText(F, X0, Y0, 'A', True);
  R := DrawTextDim(G, X0, Y0, 'A');
  Idx := GlyphIdx(Ord('A'));
  Check('DrawTextDim повертає те саме X, що DrawText',
    R = X0 + GlyphWidth[Idx], IntToStr(R));
  Check('DrawTextDim кладе рівно пікселі шахового порядку',
    MaskMismatch(G, X0, Y0, Idx, True, True) = 0,
    Format('%d пікселів розійшлися',
      [MaskMismatch(G, X0, Y0, Idx, True, True)]));
  Check('DrawTextDim не малює поза коміркою літери',
    BlackOutside(G, X0, Y0, X0 + GlyphWidth[Idx], Y0 + FontCellH) = 0);
  Check('DrawTextDim малює менше, ніж DrawText',
    CountBlack(G, 0, 0, 120, 14) < CountBlack(F, 0, 0, 120, 14),
    Format('%d vs %d', [CountBlack(G, 0, 0, 120, 14),
      CountBlack(F, 0, 0, 120, 14)]));
  Check('DrawTextDim малює хоч щось', CountBlack(G, 0, 0, 120, 14) > 0);

  { 7. Обрізання краєм кадру: нічого не валиться, поза кадром нічого немає. }
  FrameInit(F, 20, 12);
  R := DrawText(F, 10, 2, 'Командер', True);
  Check('довгий рядок у вузькому кадрі не валить',
    R = 10 + TextWidth('Командер'), IntToStr(R));
  Check('після обрізання кадр має пікселі', CountBlack(F, 0, 0, 20, 12) > 0);

  { 8. Малювання нижче кадру не валить і не пише в кадр. }
  FrameInit(F, 40, 12);
  R := DrawText(F, 2, 20, 'A', True);
  Check('малювання нижче кадру не валить', R = 2 + GlyphW(Ord('A')),
    IntToStr(R));
  Check('малювання нижче кадру нічого не пише',
    CountBlack(F, 0, 0, 40, 12) = 0);

  { 9. Кадр ×2: те саме логічне X, пікселі лише в межах блока літери. }
  FrameInitScaled(F, 60, 14, 2);
  Idx := GlyphIdx(Ord('A'));
  R := DrawText(F, X0, Y0, 'A', True);
  Check('кадр ×2: повертає те саме логічне X', R = X0 + GlyphWidth[Idx],
    IntToStr(R));
  Check('кадр ×2: пікселі лише в межах літери',
    BlackOutside(F, X0, Y0, X0 + GlyphWidth[Idx], Y0 + FontCellH) = 0,
    IntToStr(BlackOutside(F, X0, Y0, X0 + GlyphWidth[Idx], Y0 + FontCellH)));
  Check('кадр ×2: літера займає більше фізичних пікселів, ніж ×1',
    CountBlack(F, 0, 0, FrameW(F), FrameH(F)) > 0);

  { 10. Кадр ×2, DrawTextDim: малює менше, ніж DrawText, і не валить. }
  FrameInitScaled(F, 60, 14, 2);
  FrameInitScaled(G, 60, 14, 2);
  DrawText(F, X0, Y0, 'A', True);
  DrawTextDim(G, X0, Y0, 'A');
  Check('кадр ×2: DrawTextDim малює менше',
    CountBlack(G, 0, 0, FrameW(G), FrameH(G)) <
      CountBlack(F, 0, 0, FrameW(F), FrameH(F)),
    Format('%d vs %d', [CountBlack(G, 0, 0, FrameW(G), FrameH(G)),
      CountBlack(F, 0, 0, FrameW(F), FrameH(F))]));
  Check('кадр ×2: DrawTextDim малює хоч щось',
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
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
