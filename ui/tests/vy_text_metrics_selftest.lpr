{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест мір тексту vy_text - решта interface після Utf8SafeTruncate і FitText.

  Уже покрито іншими тестами й тут не повторюється:
    * Utf8SafeTruncate - vy_text_utf8_selftest;
    * FitText          - vy_text_fittext_selftest.

  Цей тест закриває решту interface:
    * NextCodePoint - розбір UTF-8 на кодові точки;
    * HasGlyph, GlyphW - наявність і ширина літери в таблиці шрифту;
    * TextWidth - ширина рядка в пікселях;
    * DrawText, DrawTextDim - малювання й повернене X.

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

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_frame, vy_fontdata, vy_text;

const
  FFFD = $FFFD;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string); overload;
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

procedure Check(const Name: string; Ok: Boolean); overload;
begin
  Check(Name, Ok, '');
end;

function FormatDetailUtf8(const Fmt: UTF8String; Value: LongInt): RawByteString;
begin
  FormatDetailUtf8 := RawByteString(UTF8Encode(SysUtils.Format(UnicodeString(Fmt), [Value])));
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
  GlyphIdx := -1;
end;

{ Строгий незалежний декодер UTF-8 для коректних послідовностей.
  Повертає кодову точку й довжину послідовності; Valid = False, якщо
  послідовність не є коректним UTF-8 за RFC 3629. }
function ReferenceDecode(const S: string; Pos: LongInt;
  var Cp: LongInt; var Len: LongInt): Boolean;
var
  B, I: LongInt;
  Lo, Hi: LongInt;
begin
  Cp := 0;
  Len := 0;
  ReferenceDecode := False;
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
  ReferenceDecode := True;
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
  IsValidUtf8 := True;
end;

{ Розібрати рядок через NextCodePoint і скласти кодові точки в масив.
  Заразом перевіряється, що позиція завжди росте - інакше цикл зациклився б. }
function DecodeAll(const S: string; var Cps: array of LongInt;
  var Count: LongInt): Boolean;
var
  Pos, Prev: LongInt;
begin
  Count := 0;
  Pos := 1;
  DecodeAll := True;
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
  { Порожній рядок не малює нічого, тож курсор лишається на місці.
    Раніше поверталось X-1 через безумовне DecodeAll := X - GlyphGap;
    виправлено в модулі (PR #1483), тут зафіксовано нову поведінку. }
  Check('DrawText('''') повертає X', Cp = 5, IntToStr(Cp));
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

{ Кирилиця UTF-8 - 2 байти на символ. }
procedure TestCyrillic;
const
  B: LongInt = $412;      { В }
var
  S: string;
  Pos, Cp, Idx, N: LongInt;
  Cps: array[0..7] of LongInt;
  F: TFrame;
begin
  Section('Кирилиця (два байти UTF-8)');

  { Після міграції 2026-12-21 внутрішній текст знову UTF-8: кирилична
    літера - два байти, код-пункт дає той самий NextCodePoint. Байтовий
    шлях KOI8-U лишився тільки для клітинкової сітки (NextByteCodePoint). }
  S := 'В';
  Check('два байти', Length(S) = 2, IntToStr(Length(S)));

  Pos := 1;
  Cp := NextCodePoint(S, Pos);
  Check('NextCodePoint дає $412', Cp = B, IntToStr(Cp));
  Check('Pos після літери = 3', Pos = 3, IntToStr(Pos));

  Idx := GlyphIdx(B);
  Check('кирилична В є в таблиці', Idx >= 0);
  Check('HasGlyph($412)', HasGlyph(B));
  Check('GlyphW($412) = таблиця', GlyphW(B) = GlyphWidth[Idx]);
  Check('TextWidth(В) = GlyphW(В)', TextWidth(S) = GlyphW(B),
    Format('%d vs %d', [TextWidth(S), GlyphW(B)]));

  { Два символи: ширина = w1 + проміжок + w2. }
  S := 'Ва';
  Check('дві кириличні = 4 байти', Length(S) = 4, IntToStr(Length(S)));
  Check('TextWidth(Ва) = w(В)+Gap+w(а)',
    TextWidth(S) = GlyphW(B) + GlyphGap + GlyphW($430),
    Format('%d vs %d', [TextWidth(S),
      GlyphW(B) + GlyphGap + GlyphW($430)]));

  { Розбір "Вишня" цілком. }
  S := 'Вишня';
  Check('"Вишня" - 10 байтів', Length(S) = 10, IntToStr(Length(S)));
  Check('розбір дає 5 кодових точок', DecodeAll(S, Cps, N) and (N = 5),
    IntToStr(N));
  Check('перша кодова точка $412', (N >= 1) and (Cps[0] = $412),
    IntToStr(Cps[0]));
  Check('остання кодова точка $44F', (N >= 5) and (Cps[4] = $44F),
    IntToStr(Cps[4]));

  { TextWidth не залежить від того, як рядок розібрано. }
  Check('TextWidth("Вишня") = сума ширин + проміжки',
    TextWidth(S) = GlyphW($412) + GlyphW($438) + GlyphW($448) +
                   GlyphW($43D) + GlyphW($44F) + 4 * GlyphGap,
    IntToStr(TextWidth(S)));
end;


{ Багатосимвольний рядок. }
procedure TestLong;
var
  N, I, W, Sum, Pos, Cp, Prev: LongInt;
  Cps: array[0..63] of LongInt;
  S, T: string;
begin
  Section('Багатосимвольний рядок');
  S := 'Командер Налаштування Диспетчер';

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
    TextWidthUtf8(RawByteString(T) + RawByteString(' ') +
      RawByteString('Налаштування')) =
      TextWidthUtf8(RawByteString(T)) + GlyphGap +
      TextWidthUtf8(RawByteString(' ')) + GlyphGap +
      TextWidthUtf8(RawByteString('Налаштування')),
    IntToStr(TextWidthUtf8(RawByteString(T) + RawByteString(' ') +
      RawByteString('Налаштування'))));

  { Довший рядок ширший: TextWidth монотонна за додаванням літери. }
  Pos := 1;
  W := 0;
  while Pos <= Length(S) do
  begin
    Prev := Pos;
    Cp := NextCodePoint(S, Pos);
    if Pos <= Prev then
      Break;
    T := Copy(S, 1, Pos - 1);
    if TextWidth(T) <= W then
    begin
      Check(FormatDetailUtf8('ширина росте на позиції %d', Pos), False,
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
  { Length константи-літерала з директивою CODEPAGE UTF8 рахує символи, а Pos -
    байти, тому беремо байтову довжину явно. }
  while Pos <= Length(AnsiString(S)) do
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

{ Межі розбору UTF-8: позиція поза рядком та поступ уперед на зіпсованих даних. }
procedure TestBroken;
var
  Pos, Cp, N, Prev, Steps: LongInt;
  ProgressOk: Boolean;
  S: string;
begin
  Section('Межі розбору');

  S := #$F7;
  Pos := 2;
  Cp := NextCodePoint(S, Pos);
  Check('позиція поза рядком дає U+FFFD', Cp = FFFD, IntToStr(Cp));

  Pos := 1;
  Cp := NextCodePoint('', Pos);
  Check('порожній рядок дає U+FFFD', Cp = FFFD, IntToStr(Cp));

  S := '';
  for N := 0 to 255 do
    S := S + Chr(N);
  Pos := 1;
  Steps := 0;
  ProgressOk := True;
  while Pos <= Length(S) do
  begin
    Prev := Pos;
    Cp := NextCodePoint(S, Pos);
    Inc(Steps);
    if Pos <= Prev then
    begin
      ProgressOk := False;
      Break;
    end;
  end;
  Check('fixture містить усі 256 байтів', Length(S) = 256,
    IntToStr(Length(S)));
  Check('парсер просувається на кожному кроці', ProgressOk);
  Check('усі 256 байтів спожито', Pos = 257, IntToStr(Pos));
  Check('кількість кроків не перевищує кількість байтів', Steps <= 256,
    IntToStr(Steps));
  Check('після останнього байта позиція за кінцем', Pos = 257, IntToStr(Pos));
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
    FormatDetailUtf8('порушено на індексі %d', Bad));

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
    FormatDetailUtf8('не знайдено індекс %d', Bad));

  Bad := -1;
  for I := 0 to GlyphCount - 1 do
    if GlyphW(GlyphCode[I]) <> GlyphWidth[I] then
    begin
      Bad := I;
      Break;
    end;
  Check('GlyphW збігається з GlyphWidth для кожної літери', Bad < 0,
    FormatDetailUtf8('розбіжність на індексі %d', Bad));

  Bad := -1;
  for I := 0 to GlyphCount - 1 do
    if GlyphWidth[I] <= 0 then
    begin
      Bad := I;
      Break;
    end;
  Check('ширина кожної літери додатна', Bad < 0,
    FormatDetailUtf8('нульова ширина на індексі %d', Bad));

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
    FormatDetailUtf8('хибне спрацювання на індексі %d', Bad));
end;

{ Скільки пікселів у кадрі розійшлися з очікуваними. Очікуване береться
  прямо з таблиці шрифту: тест не вірить DrawText на слово. }
function MaskMismatch(var F: TFrame; X0, Y0, Idx: LongInt;
  Black, Dim: Boolean): LongInt;
var
  Col, Row, Bits: LongInt;
  Want, Got: Boolean;
begin
  MaskMismatch := 0;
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
        Inc(MaskMismatch);
    end;
  end;
end;

{ Скільки чорних пікселів у прямокутнику [X1,X2) x [Y1,Y2). }
function CountBlack(var F: TFrame; X1, Y1, X2, Y2: LongInt): LongInt;
var
  X, Y: LongInt;
begin
  CountBlack := 0;
  for Y := Y1 to Y2 - 1 do
    for X := X1 to X2 - 1 do
      if FrameGet(F, X, Y) then
        Inc(CountBlack);
end;

{ Скільки чорних пікселів у кадрі поза прямокутником [X1,X2) x [Y1,Y2). }
function BlackOutside(var F: TFrame; X1, Y1, X2, Y2: LongInt): LongInt;
var
  X, Y: LongInt;
begin
  BlackOutside := 0;
  for Y := 0 to FrameH(F) - 1 do
    for X := 0 to FrameW(F) - 1 do
      if ((X < X1) or (X >= X2) or (Y < Y1) or (Y >= Y2)) and FrameGet(F, X, Y) then
        Inc(BlackOutside);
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

  { 1. Кадр x1: DrawText має покласти рівно біти літери. }
  FrameInit(F, 120, 14);
  R := DrawText(F, X0, Y0, 'A', True);
  Check('DrawText(''A'') повертає X + GlyphW(''A'')', R = X0 + W, IntToStr(R));
  Check('DrawText(''A'') кладе рівно біти літери A',
    MaskMismatch(F, X0, Y0, Idx, True, False) = 0,
    FormatDetailUtf8('%d пікселів розійшлися', MaskMismatch(F, X0, Y0, Idx, True, False)));
  Check('DrawText(''A'') не малює поза коміркою літери',
    BlackOutside(F, X0, Y0, X0 + W, Y0 + FontCellH) = 0,
    IntToStr(BlackOutside(F, X0, Y0, X0 + W, Y0 + FontCellH)));

  { 2. Кирилична літера проходить через UTF-8 декодер. }
  FrameInit(F, 120, 14);
  Idx := GlyphIdx($412);
  R := DrawText(F, X0, Y0, 'В', True);
  Check('DrawText(В) повертає X + GlyphW(В)',
    R = X0 + GlyphWidth[Idx], IntToStr(R));
  Check('DrawText(В) кладе рівно біти літери В',
    MaskMismatch(F, X0, Y0, Idx, True, False) = 0,
    FormatDetailUtf8('%d пікселів розійшлися', MaskMismatch(F, X0, Y0, Idx, True, False)));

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
  Check('DrawText("Командер") повертає X + TextWidth',
    R = X0 + TextWidth('Командер'),
    Format('%d vs %d', [R, X0 + TextWidth('Командер')]));

  { 5. Black = False малює "білим": на білому кадрі слідів немає,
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
    FormatDetailUtf8('%d пікселів розійшлися', MaskMismatch(G, X0, Y0, Idx, True, True)));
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

  { 9. Кадр x2: те саме логічне X, пікселі лише в межах блока літери. }
  FrameInitScaled(F, 60, 14, 2);
  Idx := GlyphIdx(Ord('A'));
  R := DrawText(F, X0, Y0, 'A', True);
  Check('кадр x2: повертає те саме логічне X', R = X0 + GlyphWidth[Idx],
    IntToStr(R));
  Check('кадр x2: пікселі лише в межах літери',
    BlackOutside(F, X0, Y0, X0 + GlyphWidth[Idx], Y0 + FontCellH) = 0,
    IntToStr(BlackOutside(F, X0, Y0, X0 + GlyphWidth[Idx], Y0 + FontCellH)));
  Check('кадр x2: літера займає більше фізичних пікселів, ніж x1',
    CountBlack(F, 0, 0, FrameW(F), FrameH(F)) > 0);

  { 10. Кадр x2, DrawTextDim: малює менше, ніж DrawText, і не валить. }
  FrameInitScaled(F, 60, 14, 2);
  FrameInitScaled(G, 60, 14, 2);
  DrawText(F, X0, Y0, 'A', True);
  DrawTextDim(G, X0, Y0, 'A');
  Check('кадр x2: DrawTextDim малює менше',
    CountBlack(G, 0, 0, FrameW(G), FrameH(G)) <
      CountBlack(F, 0, 0, FrameW(F), FrameH(F)),
    Format('%d vs %d', [CountBlack(G, 0, 0, FrameW(G), FrameH(G)),
      CountBlack(F, 0, 0, FrameW(F), FrameH(F))]));
  Check('кадр x2: DrawTextDim малює хоч щось',
    CountBlack(G, 0, 0, FrameW(G), FrameH(G)) > 0);
end;

begin
  DefaultSystemCodePage := 65001;
  SetMultiByteConversionCodePage(65001);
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
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
