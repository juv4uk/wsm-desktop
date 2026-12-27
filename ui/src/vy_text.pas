{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Рідний текст WSM тепер UTF-8 (перекодовано 837 файлів). Стандартні
  функції нижче декодують UTF-8: одна кодова точка - один гліф. Функції з
  суфіксом Utf8 лишаються для явно позначених RawByteString-даних і йдуть
  тим самим шляхом.

  Непредставні у шрифті символи малюються гліфом-заміною.
}
unit vy_text;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_frame, vy_fontparse;

const
  GlyphGap = 1;   { порожніх пікселів між літерами }

{ Наступна кодова точка рядка. Після перекодування дерева в UTF-8
  текстовий шар декодує UTF-8: кирилична літера - це два або три байти,
  тож байтовий диспетчер малював по два гліфи на літеру. }
function NextCodePoint(const S: string; var Pos: LongInt): LongInt;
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
  vy_fontdata, vy_utf8;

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
  Utf8SafeTruncate := Copy(S, 1, K);
end;

function NextCodePoint(const S: string; var Pos: LongInt): LongInt;
{ Текстовий шар тепер UTF-8. Межі рядка й заміну $FFFD дає та сама
  реалізація, що й у NextUtf8CodePoint, тож на зіпсованому байті обидва
  шляхи поводяться однаково. }
begin
  NextCodePoint := NextUtf8CodePoint(RawByteString(S), Pos);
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
  FindGlyph := -1;
end;

function HasGlyph(Code: LongInt): Boolean;
begin
  HasGlyph := FindGlyph(Code) >= 0;
end;

function GlyphIndex(Code: LongInt): LongInt;
begin
  GlyphIndex := FindGlyph(Code);
  if GlyphIndex < 0 then
    GlyphIndex := FindGlyph($FFFD);
  { Якщо в таблиці немає навіть U+FFFD, FindGlyph поверне -1, і
    GlyphWidth[-1] вийде за межі масиву. Беремо нульовий глиф:
    вигляд буде неправильний, але програма не впаде. }
  if GlyphIndex < 0 then
    GlyphIndex := 0;
end;

function WidthOf(G: LongInt): LongInt;
begin
  if G < GlyphCount then
    WidthOf := GlyphWidth[G]
  else
    WidthOf := Over[G - GlyphCount].Width;
end;

{ Рядок R літери G, старший біт це лівий піксель. }
function RowOf(G, R: LongInt): Byte;
begin
  if G < GlyphCount then
    RowOf := GlyphBits[G * FontCellH + R]
  else
    RowOf := Over[G - GlyphCount].Data[R];
end;

function GlyphW(Code: LongInt): LongInt;
begin
  GlyphW := WidthOf(GlyphIndex(Code));
end;

function TextWidth(const S: string): LongInt;
var
  Pos: LongInt;
begin
  TextWidth := 0;
  Pos := 1;
  while Pos <= Length(S) do
    TextWidth := TextWidth + GlyphW(NextCodePoint(S, Pos)) + GlyphGap;
  if TextWidth > 0 then
    Dec(TextWidth, GlyphGap);
end;

function TextWidthUtf8(const S: RawByteString): LongInt;
var
  P: LongInt;
begin
  TextWidthUtf8 := 0;
  P := 1;
  while P <= Length(S) do
    TextWidthUtf8 := TextWidthUtf8 + GlyphW(NextUtf8CodePoint(S, P)) + GlyphGap;
  if TextWidthUtf8 > 0 then
    Dec(TextWidthUtf8, GlyphGap);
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
  GlyphOn := (RowOf(G, R) and ($80 shr C)) <> 0;
end;

procedure BuildHi(G, Scale: LongInt);
var
  Wd, Ht, Rad: LongInt;
  Ink: array of Boolean;

  { Без дробових чисел: координати у восьмих частках точки, тож радіус 3/8
    логічної точки, центри клітинок і центри точок цілі. }
  procedure Stroke(AX, AY, BX, BY: LongInt);
  var
    X0, X1, Y0, Y1, PX, PY, DX, DY, VX, VY: LongInt;
    L2, Dot, Cross, Limit: Int64;
    Inside: Boolean;
  begin
    if AX < BX then
    begin
      X0 := AX; X1 := BX;
    end
    else
    begin
      X0 := BX; X1 := AX;
    end;
    if AY < BY then
    begin
      Y0 := AY; Y1 := BY;
    end
    else
    begin
      Y0 := BY; Y1 := AY;
    end;
    X0 := (X0 - Rad) div 8 - 1;
    X1 := (X1 + Rad) div 8 + 1;
    Y0 := (Y0 - Rad) div 8 - 1;
    Y1 := (Y1 + Rad) div 8 + 1;
    if X0 < 0 then X0 := 0;
    if Y0 < 0 then Y0 := 0;
    if X1 >= Wd then X1 := Wd - 1;
    if Y1 >= Ht then Y1 := Ht - 1;
    DX := BX - AX;
    DY := BY - AY;
    L2 := Int64(DX) * DX + Int64(DY) * DY;
    Limit := Int64(Rad) * Rad;
    for PY := Y0 to Y1 do
      for PX := X0 to X1 do
      begin
        VX := 8 * PX + 4 - AX;
        VY := 8 * PY + 4 - AY;
        Dot := Int64(VX) * DX + Int64(VY) * DY;
        if Dot <= 0 then
          Inside := Int64(VX) * VX + Int64(VY) * VY <= Limit
        else if Dot >= L2 then
          Inside := Int64(VX - DX) * (VX - DX) + Int64(VY - DY) * (VY - DY) <= Limit
        else
        begin
          Cross := Int64(VX) * DY - Int64(VY) * DX;
          Inside := Cross * Cross <= Limit * L2;
        end;
        if Inside then
          Ink[PY * Wd + PX] := True;
      end;
  end;

var
  C, R, CX, CY, Step: LongInt;
begin
  Wd := WidthOf(G) * Scale;
  Ht := FontCellH * Scale;
  SetLength(Ink, Wd * Ht);
  FillChar(Ink[0], Length(Ink), 0);
  Rad := Scale * 3;
  Step := Scale * 8;
  for R := 0 to FontCellH - 1 do
    for C := 0 to WidthOf(G) - 1 do
    begin
      if not GlyphOn(G, C, R) then
        Continue;
      CX := C * Step + Scale * 4;
      CY := R * Step + Scale * 4;
      Stroke(CX, CY, CX, CY);
      if GlyphOn(G, C + 1, R) then
        Stroke(CX, CY, CX + Step, CY);
      if GlyphOn(G, C, R + 1) then
        Stroke(CX, CY, CX, CY + Step);
      if GlyphOn(G, C + 1, R + 1) and (not GlyphOn(G, C + 1, R)) and (not GlyphOn(G, C, R + 1)) then
        Stroke(CX, CY, CX + Step, CY + Step);
      if GlyphOn(G, C - 1, R + 1) and (not GlyphOn(G, C - 1, R)) and (not GlyphOn(G, C, R + 1)) then
        Stroke(CX, CY, CX - Step, CY + Step);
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
  DrawGlyphAt := X + W + GlyphGap;
end;

{ Спільний цикл малювання: Bytes вибирає, як читати рядок. Параметр
  RawByteString, щоб UTF-8-двійник не перекодовував вхід удруге. }
function DrawTextWith(var F: TFrame; X, Y: LongInt; const S: RawByteString;
  Black, Dim: Boolean): LongInt;
var
  Pos, Cp: LongInt;
begin
  Pos := 1;
  while Pos <= Length(S) do
  begin
    Cp := NextUtf8CodePoint(S, Pos);
    X := DrawGlyphAt(F, X, Y, Cp, Black, Dim);
  end;
  { Порожній рядок не малює нічого, тож курсор лишається на місці.
    Раніше тут стояло безумовне X - GlyphGap і мертва перевірка
    "if DrawTextWith < X - GlyphGap", яка ніколи не спрацьовувала. }
  if S = '' then
    DrawTextWith := X
  else
    DrawTextWith := X - GlyphGap;
end;

function DrawText(var F: TFrame; X, Y: LongInt; const S: string; Black: Boolean): LongInt;
begin
  DrawText := DrawTextWith(F, X, Y, S, Black, False);
end;

function DrawTextUtf8(var F: TFrame; X, Y: LongInt;
  const S: RawByteString; Black: Boolean): LongInt;
begin
  DrawTextUtf8 := DrawTextWith(F, X, Y, S, Black, False);
end;

function DrawTextDim(var F: TFrame; X, Y: LongInt; const S: string): LongInt;
begin
  DrawTextDim := DrawTextWith(F, X, Y, S, True, True);
end;

function FitTextCells(const S: string; MaxCells: LongInt): string;
var P, N, Cut, I, Cp: LongInt;
begin
  FitTextCells := '';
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
  FitTextCells := Copy(S, 1, Cut - 1) + '...';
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
  FitText := '';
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
  FitText := Cut + '...';
end;

function FitTextUtf8(const S: RawByteString; MaxW: LongInt): RawByteString;
var
  P, W, DotsW, Cp: LongInt;
  Cut: RawByteString;
begin
  if TextWidthUtf8(S) <= MaxW then
    Exit(S);
  DotsW := 3 * GlyphW(Ord('.')) + 2 * GlyphGap;
  FitTextUtf8 := '';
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
  FitTextUtf8 := Cut + '...';
end;

initialization
  SetLength(HiCache, GlyphCount);
end.
