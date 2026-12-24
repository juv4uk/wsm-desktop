{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Рідний текст WSM тепер UTF-8 (перекодовано 837 файлів). Стандартні
  функції нижче декодують UTF-8: одна кодова точка - один гліф. Функції з
  суфіксом Utf8 лишаються для явно позначених RawByteString-даних і йдуть
  тим самим шляхом. Байтовий шлях KOI8-U (NextByteCodePoint, DrawTextBytes,
  DrawTextDimBytes, Koi8uChar) лишається тільки на межі клітинкової сітки:
  там байт - це формат обміну, а не текст.

  Непредставні у шрифті символи малюються гліфом-заміною.
}
unit vy_text;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_frame, vy_fontparse;

const
  GlyphGap = 1;   { порожніх пікселів між літерами }

{ Байт KOI8-U -> кодова точка Unicode. Нижня половина - ASCII identity. }
function Koi8UToUnicode(B: LongInt): LongInt;
{ Зворотне: код-пункт -> байт KOI8-U. Потрібне там, де клітинка
  екрана тримає код-пункт, а малювати треба байтом. }
function UnicodeToKoi8U(Cp: LongInt): Byte;
{ Один байт KOI8-U як рядок із кодовою сторінкою 0 (сирі байти).
  Потрібно там, де рядок збирають для малювання: Chr() віддає рядок
  із системною кодовою сторінкою, і диспетчер у NextCodePoint читав би
  його як UTF-8. }
function Koi8uChar(Cp: LongInt): string;

{ Наступна кодова точка рядка. Після перекодування дерева в UTF-8
  текстовий шар декодує UTF-8: кирилична літера - це два або три байти,
  тож байтовий диспетчер малював по два гліфи на літеру. }
function NextCodePoint(const S: string; var Pos: LongInt): LongInt;
{ Те саме, але один байт = один символ KOI8-U. Лишається тільки для межі
  клітинкової сітки: vy_cells тримає кодову точку, а малює байтом KOI8-U
  (див. Koi8uChar). У решті дерева байти вже UTF-8. }
function NextByteCodePoint(const S: RawByteString; var Pos: LongInt): LongInt;
{ Є ли в шрифті ця літера. }
function HasGlyph(Code: LongInt): Boolean;
{ Ширина літери в пікселях (для відсутньої це ширина літери-заміни). }
function GlyphW(Code: LongInt): LongInt;
{ Ширина рядка в пікселях без кінцевого проміжку. }
function TextWidth(const S: string): LongInt;
function TextWidthUtf8(const S: RawByteString): LongInt;
{ Малює рядок; повертає X за останньою літерою (без кінцевого проміжку).
  Black = False малює "білим" (для інверсного тла). Обрізання робить кліп кадру. }
function DrawText(var F: TFrame; X, Y: LongInt; const S: string; Black: Boolean): LongInt;
function DrawTextUtf8(var F: TFrame; X, Y: LongInt; const S: RawByteString; Black: Boolean): LongInt;
{ Те саме, але "притемненим": світяться лише пікселі шахового порядку (для вимкнених пунктів). }
function DrawTextDim(var F: TFrame; X, Y: LongInt; const S: string): LongInt;
{ Байтові двійники для рядків із кодовою сторінкою 0 (Koi8uChar). Їх кличе
  лише клітинкова сітка: там байт KOI8-U це формат, а не текст. }
function DrawTextBytes(var F: TFrame; X, Y: LongInt; const S: string; Black: Boolean): LongInt;
function DrawTextDimBytes(var F: TFrame; X, Y: LongInt; const S: string): LongInt;
{ Обрізає рядок так, щоб він вмістився в MaxW пікселів, кінчаючи "..." якщо
  довелося різати (три крапки, бо окремої літери "..." немає). }
{ Обрізає рядок до MaxCells СИМВОЛІВ, додаючи "...".

  Навіщо окремо від FitText: той міряє пікселі, а сітка (GridText ->
  GridPut) мовчки відкидає все за межами Cols. Піксельний бюджет не
  вміє сказати "не більше N символів", коли ширина гліфів різна: у
  Cols*CellW пікселів влізає до 112 вузьких символів, а сітка тримає
  80 - і хвіст зникає БЕЗ трикрапки. }
function FitTextCells(const S: string; MaxCells: LongInt): string;

function FitText(const S: string; MaxW: LongInt): string;
function FitTextUtf8(const S: RawByteString; MaxW: LongInt): RawByteString;


{ Обрізає рядок до MaxBytes, не розриваючи UTF-8 символ. }
function Utf8SafeTruncate(const S: string; MaxBytes: LongInt): string;

{ Шрифт теми: його літери мають перевагу, відсутні беруться з "Вишневої". G мусить бути
  впорядкований за кодом (так його повертає FontParse). Порожній масив повертає "Вишневу". }
procedure SetThemeFont(const G: TGlyphs);

implementation

uses
  Math, vy_fontdata, vy_utf8;

{ Обрізає рядок до MaxBytes, не розриваючи UTF-8 символ навпіл.
  ShortString на кшталт string[127] ріже на байті й лишає в рядку
  половину кириличної літери. }
function Utf8SafeTruncate(const S: string; MaxBytes: LongInt): string;
var
  K: LongInt;
begin
  if Length(S) <= MaxBytes then
    Exit(S);
  K := MaxBytes;
  { Відступаємо, поки наступний байт є продовженням UTF-8: тоді
    межа ріже символ навпіл і її треба зсунути ліворуч. }
  while (K > 0) and ((Ord(S[K + 1]) and $C0) = $80) do
    Dec(K);
  Result := Copy(S, 1, K);
end;

{ KOI8-U (RFC 2319, CP21866): таблиця верхньої половини байтів.
  Згенерована не з голови: джерело - штатний пакет FPC, unit cpkoi8_u (RTL,
  кодова сторінка 21866). Кожне значення прогнано через SetCodePage(S, 21866)
  і UnicodeString та звірено з кодеком koi8_u (Python, RFC 2319): 256 з 256
  збігів. Нижня половина - ASCII identity, тож у таблиці 128 входів, а
  індекс - Ord(B) - $80.

  Кодова сторінка 2088 (IANA MIBenum) у FPC НЕ зареєстрована: SetCodePage(S,
  2088, ...) мовчки не перетворює нічого. Тому в коді саме 21866. }
const
  Koi8UHigh: array[0..127] of LongWord = (
    $2500, $2502, $250C, $2510, $2514, $2518, $251C, $2524,
    $252C, $2534, $253C, $2580, $2584, $2588, $258C, $2590,
    $2591, $2592, $2593, $2320, $25A0, $2219, $221A, $2248,
    $2264, $2265, $00A0, $2321, $00B0, $00B2, $00B7, $00F7,
    $2550, $2551, $2552, $0451, $0454, $2554, $0456, $0457,
    $2557, $2558, $2559, $255A, $255B, $0491, $255D, $255E,
    $255F, $2560, $2561, $0401, $0404, $2563, $0406, $0407,
    $2566, $2567, $2568, $2569, $256A, $0490, $256C, $00A9,
    $044E, $0430, $0431, $0446, $0434, $0435, $0444, $0433,
    $0445, $0438, $0439, $043A, $043B, $043C, $043D, $043E,
    $043F, $044F, $0440, $0441, $0442, $0443, $0436, $0432,
    $044C, $044B, $0437, $0448, $044D, $0449, $0447, $044A,
    $042E, $0410, $0411, $0426, $0414, $0415, $0424, $0413,
    $0425, $0418, $0419, $041A, $041B, $041C, $041D, $041E,
    $041F, $042F, $0420, $0421, $0422, $0423, $0416, $0412,
    $042C, $042B, $0417, $0428, $042D, $0429, $0427, $042A
  );

function Koi8UToUnicode(B: LongInt): LongInt;
begin
  if (B < 0) or (B > 255) then
    Exit($FFFD);
  if B < $80 then
    Exit(B);
  Result := LongInt(Koi8UHigh[B - $80]);
end;

function UnicodeToKoi8U(Cp: LongInt): Byte;
var
  I: LongInt;
begin
  if (Cp >= 0) and (Cp < $80) then
    Exit(Byte(Cp));
  for I := 0 to 127 do
    if LongInt(Koi8UHigh[I]) = Cp then
      Exit(Byte(I + $80));
  { Друкарські знаки, яких нема в KOI8-U: найближчий простий замість "?". }
  case Cp of
    $AB, $BB, $201C, $201D, $201E: Result := Ord('"');
    $2018, $2019, $02BC: Result := Ord('''');
    $2013, $2014: Result := Ord('-');
  else
    Result := Ord('?');
  end;
end;

function Koi8uChar(Cp: LongInt): string;
var
  B: Byte;
begin
  B := UnicodeToKoi8U(Cp);
  SetLength(Result, 1);
  Result[1] := AnsiChar(B);
  SetCodePage(RawByteString(Result), 0, False);
end;

function NextCodePoint(const S: string; var Pos: LongInt): LongInt;
{ Текстовий шар тепер UTF-8. Межі рядка й заміну $FFFD дає та сама
  реалізація, що й у NextUtf8CodePoint, тож на зіпсованому байті обидва
  шляхи поводяться однаково. }
begin
  Result := NextUtf8CodePoint(RawByteString(S), Pos);
end;

function NextByteCodePoint(const S: RawByteString; var Pos: LongInt): LongInt;
{ Один байт = один символ KOI8-U. Тільки для межі клітинкової сітки.
  Параметр RawByteString, щоб RTL не перекодовував байти KOI8-U в UTF-8:
  Koi8uChar віддає рядок із кодовою сторінкою 0, і конверсія CP_NONE ->
  CP_UTF8 перетворила б кожен байт $80..$FF на заміну. }
begin
  if (Pos < 1) or (Pos > Length(S)) then
  begin
    Pos := Length(S) + 1;
    Exit($FFFD);
  end;
  Result := Koi8UToUnicode(Ord(S[Pos]));
  Inc(Pos);
end;

var
  { Літери теми; їхні номери йдуть після вбудованих: GlyphCount + i. }
  Over: TGlyphs;

{ Номер літери або -1: двійковий пошук у відсортованих таблицях, спершу в темі. }
function FindGlyph(Code: LongInt): LongInt;
var
  Lo, Hi, Mid: LongInt;
begin
  Lo := 0;
  Hi := High(Over);
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if Over[Mid].Code = Code then
      Exit(GlyphCount + Mid);
    if Over[Mid].Code < Code then
      Lo := Mid + 1
    else
      Hi := Mid - 1;
  end;
  Lo := 0;
  Hi := GlyphCount - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if GlyphCode[Mid] = Code then
      Exit(Mid);
    if GlyphCode[Mid] < Code then
      Lo := Mid + 1
    else
      Hi := Mid - 1;
  end;
  Result := -1;
end;

function HasGlyph(Code: LongInt): Boolean;
begin
  Result := FindGlyph(Code) >= 0;
end;

function GlyphIndex(Code: LongInt): LongInt;
begin
  Result := FindGlyph(Code);
  if Result < 0 then
    Result := FindGlyph($FFFD);
  { Якщо в таблиці немає навіть U+FFFD, FindGlyph поверне -1, і
    GlyphWidth[-1] вийде за межі масиву. Беремо нульовий глиф:
    вигляд буде неправильний, але програма не впаде. }
  if Result < 0 then
    Result := 0;
end;

function WidthOf(G: LongInt): LongInt;
begin
  if G < GlyphCount then
    Result := GlyphWidth[G]
  else
    Result := Over[G - GlyphCount].Width;
end;

{ Рядок R літери G, старший біт це лівий піксель. }
function RowOf(G, R: LongInt): Byte;
begin
  if G < GlyphCount then
    Result := GlyphBits[G * FontCellH + R]
  else
    Result := Over[G - GlyphCount].Data[R];
end;

function GlyphW(Code: LongInt): LongInt;
begin
  Result := WidthOf(GlyphIndex(Code));
end;

function TextWidth(const S: string): LongInt;
var
  Pos: LongInt;
begin
  Result := 0;
  Pos := 1;
  while Pos <= Length(S) do
    Result := Result + GlyphW(NextCodePoint(S, Pos)) + GlyphGap;
  if Result > 0 then
    Dec(Result, GlyphGap);
end;

function TextWidthUtf8(const S: RawByteString): LongInt;
var
  P: LongInt;
begin
  Result := 0;
  P := 1;
  while P <= Length(S) do
    Result := Result + GlyphW(NextUtf8CodePoint(S, P)) + GlyphGap;
  if Result > 0 then
    Dec(Result, GlyphGap);
end;

{ Великі літери для кадру з Scale > 1. Малюнок літери 5x7 це лінія товщиною в піксель; тут
  кожен чорний піксель стає точкою в центрі свого блоку, сусідні точки з'єднуються
  товстим штрихом із округлими кінцями (три чверті блоку), а діагональ не перетинає
  кут, де вже є прямий зв'язок. Контур виходить плавним і тоншим за збільшену піксельну
  літеру. Малюнок рахується один раз для кожного гліфа й масштабу. }
type
  THiGlyph = record
    Scale: LongInt;           { 0: ще не пораховано }
    W, H: LongInt;
    Ink: array of Boolean;
  end;

var
  HiCache: array of THiGlyph;   { за номером літери: вбудовані, далі тема }

procedure SetThemeFont(const G: TGlyphs);
begin
  Over := Copy(G, 0, Length(G));
  SetLength(HiCache, 0);
  SetLength(HiCache, GlyphCount + Length(Over));
end;

function GlyphOn(G, C, R: LongInt): Boolean;
begin
  if (C < 0) or (R < 0) or (C >= WidthOf(G)) or (R >= FontCellH) then
    Exit(False);
  Result := (RowOf(G, R) and ($80 shr C)) <> 0;
end;

procedure BuildHi(G, Scale: LongInt);
var
  Wd, Ht: LongInt;
  Rad: Double;
  Ink: array of Boolean;

  procedure Stroke(AX, AY, BX, BY: Double);
  var
    X0, X1, Y0, Y1, PX, PY: LongInt;
    DX, DY, L2, T, QX, QY: Double;
  begin
    X0 := Trunc(Min(AX, BX) - Rad - 1);
    X1 := Trunc(Max(AX, BX) + Rad + 1);
    Y0 := Trunc(Min(AY, BY) - Rad - 1);
    Y1 := Trunc(Max(AY, BY) + Rad + 1);
    if X0 < 0 then X0 := 0;
    if Y0 < 0 then Y0 := 0;
    if X1 >= Wd then X1 := Wd - 1;
    if Y1 >= Ht then Y1 := Ht - 1;
    DX := BX - AX;
    DY := BY - AY;
    L2 := DX * DX + DY * DY;
    for PY := Y0 to Y1 do
      for PX := X0 to X1 do
      begin
        if L2 = 0 then
          T := 0
        else
        begin
          T := ((PX + 0.5 - AX) * DX + (PY + 0.5 - AY) * DY) / L2;
          if T < 0 then T := 0;
          if T > 1 then T := 1;
        end;
        QX := AX + T * DX - (PX + 0.5);
        QY := AY + T * DY - (PY + 0.5);
        if QX * QX + QY * QY <= Rad * Rad then
          Ink[PY * Wd + PX] := True;
      end;
  end;

var
  C, R: LongInt;
  CX, CY, H: Double;
begin
  Wd := WidthOf(G) * Scale;
  Ht := FontCellH * Scale;
  SetLength(Ink, Wd * Ht);
  FillChar(Ink[0], Length(Ink), 0);
  Rad := Scale * 0.375;
  H := Scale / 2;
  for R := 0 to FontCellH - 1 do
    for C := 0 to WidthOf(G) - 1 do
    begin
      if not GlyphOn(G, C, R) then
        Continue;
      CX := C * Scale + H;
      CY := R * Scale + H;
      Stroke(CX, CY, CX, CY);
      if GlyphOn(G, C + 1, R) then
        Stroke(CX, CY, CX + Scale, CY);
      if GlyphOn(G, C, R + 1) then
        Stroke(CX, CY, CX, CY + Scale);
      if GlyphOn(G, C + 1, R + 1) and (not GlyphOn(G, C + 1, R)) and (not GlyphOn(G, C, R + 1)) then
        Stroke(CX, CY, CX + Scale, CY + Scale);
      if GlyphOn(G, C - 1, R + 1) and (not GlyphOn(G, C - 1, R)) and (not GlyphOn(G, C, R + 1)) then
        Stroke(CX, CY, CX - Scale, CY + Scale);
    end;
  HiCache[G].Scale := Scale;
  HiCache[G].W := Wd;
  HiCache[G].H := Ht;
  HiCache[G].Ink := Ink;
end;

{ Малює велику літеру у фізичних пікселях; Dim: частина пікселів пропущена. }
procedure DrawHi(var F: TFrame; X, Y, G: LongInt; Black, Dim: Boolean);
var
  PX, PY, BX, BY: LongInt;
begin
  if HiCache[G].Scale <> F.Scale then
    BuildHi(G, F.Scale);
  for PY := 0 to HiCache[G].H - 1 do
    for PX := 0 to HiCache[G].W - 1 do
      if HiCache[G].Ink[PY * HiCache[G].W + PX] then
      begin
        BX := X * F.Scale + PX;
        BY := Y * F.Scale + PY;
        if Dim and (((BX + 2 * BY) and 3) = 0) then
          Continue;
        FrameSetPhys(F, BX, BY, Black);
      end;
end;

{ Один гліф: малює й повертає X за ним (з проміжком). Спільне тіло для
  байтового, UTF-8 і KOI8-U шляхів, щоб геометрія не розходилась. }
function DrawGlyphAt(var F: TFrame; X, Y, Code: LongInt;
  Black, Dim: Boolean): LongInt;
var
  G, Row, Col, W: LongInt;
  Bits: Byte;
begin
  G := GlyphIndex(Code);
  W := WidthOf(G);
  if F.Scale > 1 then
  begin
    DrawHi(F, X, Y, G, Black, Dim);
    Exit(X + W + GlyphGap);
  end;
  for Row := 0 to FontCellH - 1 do
  begin
    Bits := RowOf(G, Row);
    if Bits = 0 then
      Continue;
    for Col := 0 to W - 1 do
      if (Bits and ($80 shr Col)) <> 0 then
      begin
        if Dim then
        begin
          if ((X + Col + 2 * (Y + Row)) and 3) <> 0 then
            FrameSet(F, X + Col, Y + Row, True);
        end
        else
          FrameSet(F, X + Col, Y + Row, Black);
      end;
  end;
  Result := X + W + GlyphGap;
end;

{ Спільний цикл малювання: Bytes вибирає, як читати рядок. Параметр
  RawByteString, щоб UTF-8-двійник не перекодовував вхід удруге. }
function DrawTextWith(var F: TFrame; X, Y: LongInt; const S: RawByteString;
  Black, Dim, Bytes: Boolean): LongInt;
var
  Pos, Cp: LongInt;
begin
  Pos := 1;
  while Pos <= Length(S) do
  begin
    if Bytes then
      Cp := NextByteCodePoint(S, Pos)
    else
      Cp := NextUtf8CodePoint(S, Pos);
    X := DrawGlyphAt(F, X, Y, Cp, Black, Dim);
  end;
  { Порожній рядок не малює нічого, тож курсор лишається на місці.
    Раніше тут стояло безумовне X - GlyphGap і мертва перевірка
    "if Result < X - GlyphGap", яка ніколи не спрацьовувала. }
  if S = '' then
    Result := X
  else
    Result := X - GlyphGap;
end;

function DrawText(var F: TFrame; X, Y: LongInt; const S: string; Black: Boolean): LongInt;
begin
  Result := DrawTextWith(F, X, Y, S, Black, False, False);
end;

function DrawTextUtf8(var F: TFrame; X, Y: LongInt;
  const S: RawByteString; Black: Boolean): LongInt;
begin
  Result := DrawTextWith(F, X, Y, S, Black, False, False);
end;

function DrawTextDim(var F: TFrame; X, Y: LongInt; const S: string): LongInt;
begin
  Result := DrawTextWith(F, X, Y, S, True, True, False);
end;

function DrawTextBytes(var F: TFrame; X, Y: LongInt; const S: string; Black: Boolean): LongInt;
begin
  Result := DrawTextWith(F, X, Y, S, Black, False, True);
end;

function DrawTextDimBytes(var F: TFrame; X, Y: LongInt; const S: string): LongInt;
begin
  Result := DrawTextWith(F, X, Y, S, True, True, True);
end;

function FitTextCells(const S: string; MaxCells: LongInt): string;
var P, N, Cut, I, Cp: LongInt;
begin
  Result := '';
  if MaxCells <= 0 then Exit;
  N := 0; P := 1;
  while P <= Length(S) do begin Cp := NextCodePoint(S, P); if Cp < 0 then Break; Inc(N); end;
  if N <= MaxCells then Exit(S);
  if MaxCells <= 3 then
  begin
    { Три крапки самі займають три клітинки. Якщо бюджет менший -
      вони не влізуть, тож віддаємо рівно MaxCells символів без них. }
    Cut := 1; P := 1;
    for I := 1 to MaxCells do
    begin
      if P > Length(S) then Break;
      Cp := NextCodePoint(S, P);
      if Cp < 0 then Break;
      Cut := P;
    end;
    Exit(Copy(S, 1, Cut - 1));
  end;
  Cut := 1; P := 1;
  for I := 1 to MaxCells - 3 do
  begin
    if P > Length(S) then Break;
    Cp := NextCodePoint(S, P);
    if Cp < 0 then Break;
    Cut := P;
  end;
  Result := Copy(S, 1, Cut - 1) + '...';
end;

function FitText(const S: string; MaxW: LongInt): string;
var
  Pos, W, DotsW: LongInt;
  Cp: LongInt;
  Cut: string;
begin
  if TextWidth(S) <= MaxW then
    Exit(S);
  DotsW := 3 * GlyphW(Ord('.')) + 2 * GlyphGap;
  Result := '';
  Cut := '';
  W := 0;
  Pos := 1;
  while Pos <= Length(S) do
  begin
    Cp := NextCodePoint(S, Pos);
    if W + GlyphW(Cp) + DotsW + GlyphGap > MaxW then
      Break;
    Cut := Copy(S, 1, Pos - 1);
    W := W + GlyphW(Cp) + GlyphGap;
  end;
  if (Cut = '') and (DotsW > MaxW) then
    Exit('');
  Result := Cut + '...';
end;

function FitTextUtf8(const S: RawByteString; MaxW: LongInt): RawByteString;
var
  P, W, DotsW, Cp: LongInt;
  Cut: RawByteString;
begin
  if TextWidthUtf8(S) <= MaxW then
    Exit(S);
  DotsW := 3 * GlyphW(Ord('.')) + 2 * GlyphGap;
  Result := '';
  Cut := '';
  W := 0;
  P := 1;
  while P <= Length(S) do
  begin
    Cp := NextUtf8CodePoint(S, P);
    if W + GlyphW(Cp) + DotsW + GlyphGap > MaxW then
      Break;
    Cut := Copy(S, 1, P - 1);
    W := W + GlyphW(Cp) + GlyphGap;
  end;
  if (Cut = '') and (DotsW > MaxW) then
    Exit('');
  Result := Cut + '...';
end;

initialization
  SetLength(HiCache, GlyphCount);
end.
