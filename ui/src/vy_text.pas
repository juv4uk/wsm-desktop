{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Текст п╕ксельним шрифтом "Вишнева" (в╕ха M3, #948).

  Рядки це UTF-8. Нев╕домий або з╕псований символ малю╓ться л╕терою-зам╕ною
  (U+FFFD), а не губиться й не валить програму. Шрифт пропорц╕йний: крок л╕тери
  це ╖╖ ширина плюс один п╕ксель.

  Y у DrawText це верхн╕й рядок ком╕рки л╕тери: велик╕ л╕тери лежать у рядках
  0..6, базова л╕н╕я в рядку 6, виносн╕ елементи (р, у, ц, щ, g) у 7..8.
}
unit vy_text;

{$mode objfpc}{$H+}

interface

uses
  vy_frame, vy_fontparse;

const
  GlyphGap = 1;   { порожн╕х п╕ксел╕в м╕ж л╕терами }

{ Чита╓ один символ UTF-8 з S, починаючи з Pos; Pos зсува╓ться за нього.
  З╕псована посл╕довн╕сть да╓ U+FFFD й зсува╓ Pos хоча б на 1 байт. }
{ Байт KOI8-U -> кодова точка Unicode. Нижня половина - ASCII identity. }
function Koi8UToUnicode(B: LongInt): LongInt;
{ Зворотне: код-пункт -> байт KOI8-U. Потр╕бне там, де кл╕тинка
  екрана трима╓ код-пункт, а малювати треба байтом. }
function UnicodeToKoi8U(Cp: LongInt): Byte;

function NextCodePoint(const S: string; var Pos: LongInt): LongInt;
{ ╢ ли в шрифт╕ ця л╕тера. }
function HasGlyph(Code: LongInt): Boolean;
{ Ширина л╕тери в п╕кселях (для в╕дсутньо╖ це ширина л╕тери-зам╕ни). }
function GlyphW(Code: LongInt): LongInt;
{ Ширина рядка в п╕кселях без к╕нцевого пром╕жку. }
function TextWidth(const S: string): LongInt;
{ Малю╓ рядок; поверта╓ X за останньою л╕терою (без к╕нцевого пром╕жку).
  Black = False малю╓ "б╕лим" (для ╕нверсного тла). Обр╕зання робить кл╕п кадру. }
function DrawText(var F: TFrame; X, Y: LongInt; const S: string; Black: Boolean): LongInt;
{ Те саме, але "притемненим": св╕тяться лише п╕ксел╕ шахового порядку (для вимкнених пункт╕в). }
function DrawTextDim(var F: TFrame; X, Y: LongInt; const S: string): LongInt;
{ Обр╕за╓ рядок так, щоб в╕н вм╕стився в MaxW п╕ксел╕в, к╕нчаючи "..." якщо
  довелося р╕зати (три крапки, бо окремо╖ л╕тери "..." нема╓). }
{ Обр╕за╓ рядок до MaxCells СИМВОЛ╤В, додаючи "...".

  Нав╕що окремо в╕д FitText: той м╕ря╓ п╕ксел╕, а с╕тка (GridText ->
  GridPut) мовчки в╕дкида╓ все за межами Cols. П╕ксельний бюджет не
  вм╕╓ сказати "не б╕льше N символ╕в", коли ширина гл╕ф╕в р╕зна: у
  Cols*CellW п╕ксел╕в вл╕за╓ до 112 вузьких символ╕в, а с╕тка трима╓
  80 - ╕ хв╕ст зника╓ БЕЗ трикрапки. }
function FitTextCells(const S: string; MaxCells: LongInt): string;

function FitText(const S: string; MaxW: LongInt): string;


{ Обр╕за╓ рядок до MaxBytes, не розриваючи UTF-8 символ. }
function Utf8SafeTruncate(const S: string; MaxBytes: LongInt): string;

{ Шрифт теми: його л╕тери мають перевагу, в╕дсутн╕ беруться з "Вишнево╖". G мусить бути
  впорядкований за кодом (так його поверта╓ FontParse). Порожн╕й масив поверта╓ "Вишневу". }
procedure SetThemeFont(const G: TGlyphs);

implementation

uses
  Math, vy_fontdata;

{ Обр╕за╓ рядок до MaxBytes, не розриваючи UTF-8 символ навп╕л.
  ShortString на кшталт string[127] р╕же на байт╕ й лиша╓ в рядку
  половину кирилично╖ л╕тери. }
function Utf8SafeTruncate(const S: string; MaxBytes: LongInt): string;
var
  K: LongInt;
begin
  if Length(S) <= MaxBytes then
    Exit(S);
  K := MaxBytes;
  { В╕дступа╓мо, поки наступний байт ╓ продовженням UTF-8: тод╕
    межа р╕же символ навп╕л ╕ ╖╖ треба зсунути л╕воруч. }
  while (K > 0) and ((Ord(S[K + 1]) and $C0) = $80) do
    Dec(K);
  Result := Copy(S, 1, K);
end;

{ KOI8-U (RFC 2319, CP21866): таблиця верхньо╖ половини байт╕в.
  Згенерована не з голови: джерело - штатний пакет FPC, unit cpkoi8_u (RTL,
  кодова стор╕нка 21866). Кожне значення прогнано через SetCodePage(S, 21866)
  ╕ UnicodeString та зв╕рено з кодеком koi8_u (Python, RFC 2319): 256 з 256
  зб╕г╕в. Нижня половина - ASCII identity, тож у таблиц╕ 128 вход╕в, а
  ╕ндекс - Ord(B) - $80.

  Кодова стор╕нка 2088 (IANA MIBenum) у FPC НЕ заре╓стрована: SetCodePage(S,
  2088, ...) мовчки не перетворю╓ н╕чого. Тому в код╕ саме 21866. }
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
  Result := Ord('?');
end;

function NextCodePoint(const S: string; var Pos: LongInt): LongInt;
{ Кодова база - KOI8-U: один байт = один символ. Але там, де в текст
  справд╕ потрапля╓ Unicode (емодз╕, символи поза BMP), байти складають
  коректну UTF-8-посл╕довн╕сть, ╕ тод╕ ╖╖ треба роз╕брати як одну.

  Щоб не сплутати з кирилицею, UTF-8 прийма╓мо лише для 4-байтових
  посл╕довностей (площина 1 ╕ дал╕ - емодз╕) ╕ для 3-байтових, чий
  код-пункт лежить у д╕апазон╕ символ╕в/пунктуац╕╖ ($2000..$2BFF), а не
  в кирилиц╕. Кирилична л╕тера KOI8-U - це один байт $C0..$FF, тож
  укра╖нський текст завжди чита╓ться як один символ. }
var
  B, B2, B3, B4, Cp: LongInt;
begin
  if (Pos < 1) or (Pos > Length(S)) then
  begin
    Pos := Length(S) + 1;
    Exit($FFFD);
  end;
  B := Ord(S[Pos]);

  { 4 байти: F0..F4 + три продовження -> площина 1 ╕ дал╕. }
  if (B >= $F0) and (B <= $F4) and (Pos + 3 <= Length(S)) then
  begin
    B2 := Ord(S[Pos + 1]); B3 := Ord(S[Pos + 2]); B4 := Ord(S[Pos + 3]);
    if ((B2 and $C0) = $80) and ((B3 and $C0) = $80) and ((B4 and $C0) = $80) then
    begin
      Cp := ((B and $07) shl 18) or ((B2 and $3F) shl 12) or
            ((B3 and $3F) shl 6) or (B4 and $3F);
      if (Cp >= $10000) and (Cp <= $10FFFF) then
      begin
        Inc(Pos, 4);
        Exit(Cp);
      end;
    end;
  end;

  { Об╕рвана 4-байтова посл╕довн╕сть або байт поза UTF-8 ($F5..$FF):
    це неодм╕нно Unicode-см╕ття, а не кирилична л╕тера. }
  if (B >= $F5) and (B <= $FF) and (Pos + 3 <= Length(S)) then
  begin
    B2 := Ord(S[Pos + 1]);
    if (B2 and $C0) = $80 then
    begin
      Inc(Pos, 4);
      Exit($FFFD);
    end;
  end;
  if (B >= $F0) and (B <= $F4) and (Pos + 3 > Length(S)) and
     (Pos + 1 <= Length(S)) and ((Ord(S[Pos + 1]) and $C0) = $80) then
  begin
    Pos := Length(S) + 1;
    Exit($FFFD);
  end;

  { 3 байти: E0..EF + два продовження, ╕ код-пункт поза кирилицею. }
  if (B >= $E0) and (B <= $EF) and (Pos + 2 <= Length(S)) then
  begin
    B2 := Ord(S[Pos + 1]); B3 := Ord(S[Pos + 2]);
    if ((B2 and $C0) = $80) and ((B3 and $C0) = $80) then
    begin
      Cp := ((B and $0F) shl 12) or ((B2 and $3F) shl 6) or (B3 and $3F);
      { Сурогат у UTF-8 заборонений - це з╕псований вх╕д, не кирилиця. }
      if (Cp >= $D800) and (Cp <= $DFFF) then
      begin
        Inc(Pos, 3);
        Exit($FFFD);
      end;
      if (Cp >= $2000) and (Cp <= $2BFF) then
      begin
        Inc(Pos, 3);
        Exit(Cp);
      end;
    end;
  end;

  Result := Koi8UToUnicode(B);
  Inc(Pos);
end;

var
  { Л╕тери теми; ╖хн╕ номери йдуть п╕сля вбудованих: GlyphCount + i. }
  Over: TGlyphs;

{ Номер л╕тери або -1: дв╕йковий пошук у в╕дсортованих таблицях, спершу в тем╕. }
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
  { Якщо в таблиц╕ нема╓ нав╕ть U+FFFD, FindGlyph поверне -1, ╕
    GlyphWidth[-1] вийде за меж╕ масиву. Беремо нульовий глиф:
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

{ Рядок R л╕тери G, старший б╕т це л╕вий п╕ксель. }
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

{ Велик╕ л╕тери для кадру з Scale > 1. Малюнок л╕тери 5x7 це л╕н╕я товщиною в п╕ксель; тут
  кожен чорний п╕ксель ста╓ точкою в центр╕ свого блоку, сус╕дн╕ точки з'╓днуються
  товстим штрихом ╕з округлими к╕нцями (три чверт╕ блоку), а д╕агональ не перетина╓
  кут, де вже ╓ прямий зв'язок. Контур виходить плавним ╕ тоншим за зб╕льшену п╕ксельну
  л╕теру. Малюнок раху╓ться один раз для кожного гл╕фа й масштабу. }
type
  THiGlyph = record
    Scale: LongInt;           { 0: ще не пораховано }
    W, H: LongInt;
    Ink: array of Boolean;
  end;

var
  HiCache: array of THiGlyph;   { за номером л╕тери: вбудован╕, дал╕ тема }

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

{ Малю╓ велику л╕теру у ф╕зичних п╕кселях; Dim: частина п╕ксел╕в пропущена. }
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

function DrawText(var F: TFrame; X, Y: LongInt; const S: string; Black: Boolean): LongInt;
var
  Pos, G, Row, Col, W: LongInt;
  Bits: Byte;
begin
  Pos := 1;
  while Pos <= Length(S) do
  begin
    G := GlyphIndex(NextCodePoint(S, Pos));
    W := WidthOf(G);
    if F.Scale > 1 then
    begin
      DrawHi(F, X, Y, G, Black, False);
      Inc(X, W + GlyphGap);
      Continue;
    end;
    for Row := 0 to FontCellH - 1 do
    begin
      Bits := RowOf(G, Row);
      if Bits = 0 then
        Continue;
      for Col := 0 to W - 1 do
        if (Bits and ($80 shr Col)) <> 0 then
          FrameSet(F, X + Col, Y + Row, Black);
    end;
    Inc(X, W + GlyphGap);
  end;
  { Порожн╕й рядок не малю╓ н╕чого, тож курсор лиша╓ться на м╕сц╕.
    Ран╕ше тут стояло безумовне X - GlyphGap ╕ мертва перев╕рка
    "if Result < X - GlyphGap", яка н╕коли не спрацьовувала. }
  if S = '' then
    Result := X
  else
    Result := X - GlyphGap;
end;

function DrawTextDim(var F: TFrame; X, Y: LongInt; const S: string): LongInt;
var
  Pos, G, Row, Col, W: LongInt;
  Bits: Byte;
begin
  Pos := 1;
  while Pos <= Length(S) do
  begin
    G := GlyphIndex(NextCodePoint(S, Pos));
    W := WidthOf(G);
    if F.Scale > 1 then
    begin
      DrawHi(F, X, Y, G, True, True);
      Inc(X, W + GlyphGap);
      Continue;
    end;
    for Row := 0 to FontCellH - 1 do
    begin
      Bits := RowOf(G, Row);
      for Col := 0 to W - 1 do
        if ((Bits and ($80 shr Col)) <> 0) and (((X + Col + 2 * (Y + Row)) and 3) <> 0) then
          FrameSet(F, X + Col, Y + Row, True);
    end;
    Inc(X, W + GlyphGap);
  end;
  { Порожн╕й рядок не малю╓ н╕чого - курсор лиша╓ться на м╕сц╕.
    Те саме виправлення, що й у DrawText (PR #1483). }
  if S = '' then
    Result := X
  else
    Result := X - GlyphGap;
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
    { Три крапки сам╕ займають три кл╕тинки. Якщо бюджет менший -
      вони не вл╕зуть, тож в╕дда╓мо р╕вно MaxCells символ╕в без них. }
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

initialization
  SetLength(HiCache, GlyphCount);
end.
