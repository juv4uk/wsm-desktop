{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Текст піксельним шрифтом «Вишнева» (віха M3, #948).

  Рядки це UTF-8. Невідомий або зіпсований символ малюється літерою-заміною
  (U+FFFD), а не губиться й не валить програму. Шрифт пропорційний: крок літери
  це її ширина плюс один піксель.

  Y у DrawText це верхній рядок комірки літери: великі літери лежать у рядках
  0..6, базова лінія в рядку 6, виносні елементи (р, у, ц, щ, g) у 7..8.
}
unit vy_text;

{$mode objfpc}{$H+}

interface

uses
  vy_frame;

const
  GlyphGap = 1;   { порожніх пікселів між літерами }

{ Читає один символ UTF-8 з S, починаючи з Pos; Pos зсувається за нього.
  Зіпсована послідовність дає U+FFFD й зсуває Pos хоча б на 1 байт. }
function NextCodePoint(const S: string; var Pos: LongInt): LongInt;
{ Є ли в шрифті ця літера. }
function HasGlyph(Code: LongInt): Boolean;
{ Ширина літери в пікселях (для відсутньої це ширина літери-заміни). }
function GlyphW(Code: LongInt): LongInt;
{ Ширина рядка в пікселях без кінцевого проміжку. }
function TextWidth(const S: string): LongInt;
{ Малює рядок; повертає X за останньою літерою (без кінцевого проміжку).
  Black = False малює «білим» (для інверсного тла). Обрізання робить кліп кадру. }
function DrawText(var F: TFrame; X, Y: LongInt; const S: string; Black: Boolean): LongInt;
{ Те саме, але «притемненим»: світяться лише пікселі шахового порядку (для вимкнених пунктів). }
function DrawTextDim(var F: TFrame; X, Y: LongInt; const S: string): LongInt;
{ Обрізає рядок так, щоб він вмістився в MaxW пікселів, кінчаючи «…» якщо
  довелося різати (три крапки, бо окремої літери «…» немає). }
function FitText(const S: string; MaxW: LongInt): string;

implementation

uses
  vy_fontdata;

function NextCodePoint(const S: string; var Pos: LongInt): LongInt;
var
  B, Need, I, Cp, Min: LongInt;
begin
  if Pos > Length(S) then
    Exit($FFFD);
  B := Ord(S[Pos]);
  if B < $80 then
  begin
    Inc(Pos);
    Exit(B);
  end;
  if (B >= $C2) and (B <= $DF) then begin Need := 1; Cp := B and $1F; Min := $80; end
  else if (B >= $E0) and (B <= $EF) then begin Need := 2; Cp := B and $0F; Min := $800; end
  else if (B >= $F0) and (B <= $F4) then begin Need := 3; Cp := B and $07; Min := $10000; end
  else begin Inc(Pos); Exit($FFFD); end;
  if Pos + Need > Length(S) then
  begin
    Pos := Length(S) + 1;   { обірвана послідовність }
    Exit($FFFD);
  end;
  for I := 1 to Need do
  begin
    B := Ord(S[Pos + I]);
    if (B and $C0) <> $80 then
    begin
      Inc(Pos);
      Exit($FFFD);
    end;
    Cp := (Cp shl 6) or (B and $3F);
  end;
  Inc(Pos, Need + 1);
  if (Cp < Min) or (Cp > $10FFFF) or ((Cp >= $D800) and (Cp <= $DFFF)) then
    Exit($FFFD);   { надмірне кодування, поза діапазоном, сурогат }
  Result := Cp;
end;

{ Індекс літери або -1: двійковий пошук у відсортованій таблиці. }
function FindGlyph(Code: LongInt): LongInt;
var
  Lo, Hi, Mid: LongInt;
begin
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
end;

function GlyphW(Code: LongInt): LongInt;
begin
  Result := GlyphWidth[GlyphIndex(Code)];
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

{ Згладжений гліф для кадру з Scale > 1: бітова карта літери подвоюється алгоритмом Scale2x
  (кути між двома сусідніми пікселями заокруглюються) стільки разів, скільки подвоєнь вміщає
  масштаб; решта множиться блоками. }
type
  THiGlyph = array[0..63, 0..63] of Boolean;

procedure SmoothGlyph(G, Scale: LongInt; out H: THiGlyph; out HW, HH, K: LongInt);
var
  Cur, Nxt: THiGlyph;
  CW, CH, X, Y: LongInt;
  A, B, C, D, P: Boolean;

  function At(const M: THiGlyph; PX, PY: LongInt): Boolean;
  begin
    if (PX < 0) or (PY < 0) or (PX >= CW) or (PY >= CH) then
      Result := False
    else
      Result := M[PY, PX];
  end;
begin
  FillChar(Cur, SizeOf(Cur), 0);
  CW := GlyphWidth[G];
  CH := FontCellH;
  for Y := 0 to CH - 1 do
    for X := 0 to CW - 1 do
      Cur[Y, X] := (GlyphBits[G * FontCellH + Y] and ($80 shr X)) <> 0;
  K := 1;
  while (K * 2 <= Scale) and (CW * 2 <= 63) and (CH * 2 <= 63) do
  begin
    FillChar(Nxt, SizeOf(Nxt), 0);
    for Y := 0 to CH - 1 do
      for X := 0 to CW - 1 do
      begin
        P := At(Cur, X, Y);
        A := At(Cur, X, Y - 1);
        B := At(Cur, X + 1, Y);
        C := At(Cur, X - 1, Y);
        D := At(Cur, X, Y + 1);
        Nxt[2 * Y, 2 * X] := P;
        Nxt[2 * Y, 2 * X + 1] := P;
        Nxt[2 * Y + 1, 2 * X] := P;
        Nxt[2 * Y + 1, 2 * X + 1] := P;
        if (C = A) and (C <> D) and (A <> B) then Nxt[2 * Y, 2 * X] := A;
        if (A = B) and (A <> C) and (B <> D) then Nxt[2 * Y, 2 * X + 1] := B;
        if (D = C) and (D <> B) and (C <> A) then Nxt[2 * Y + 1, 2 * X] := C;
        if (B = D) and (B <> A) and (D <> C) then Nxt[2 * Y + 1, 2 * X + 1] := D;
      end;
    Cur := Nxt;
    CW := CW * 2;
    CH := CH * 2;
    K := K * 2;
  end;
  H := Cur;
  HW := CW;
  HH := CH;
end;

{ Малює згладжений гліф у фізичних пікселях; Dim: частина пікселів пропущена. }
procedure DrawHi(var F: TFrame; X, Y, G: LongInt; Black, Dim: Boolean);
var
  H: THiGlyph;
  HW, HH, K, PX, PY, Rest, DX, DY, BX, BY: LongInt;
begin
  SmoothGlyph(G, F.Scale, H, HW, HH, K);
  Rest := F.Scale div K;      { доважок блоками, якщо масштаб не степінь двійки }
  if Rest < 1 then Rest := 1;
  for PY := 0 to HH - 1 do
    for PX := 0 to HW - 1 do
      if H[PY, PX] then
        for DY := 0 to Rest - 1 do
          for DX := 0 to Rest - 1 do
          begin
            BX := X * F.Scale + PX * Rest + DX;
            BY := Y * F.Scale + PY * Rest + DY;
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
    W := GlyphWidth[G];
    if F.Scale > 1 then
    begin
      DrawHi(F, X, Y, G, Black, False);
      Inc(X, W + GlyphGap);
      Continue;
    end;
    for Row := 0 to FontCellH - 1 do
    begin
      Bits := GlyphBits[G * FontCellH + Row];
      if Bits = 0 then
        Continue;
      for Col := 0 to W - 1 do
        if (Bits and ($80 shr Col)) <> 0 then
          FrameSet(F, X + Col, Y + Row, Black);
    end;
    Inc(X, W + GlyphGap);
  end;
  Result := X - GlyphGap;
  if Result < X - GlyphGap then
    Result := X;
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
    W := GlyphWidth[G];
    if F.Scale > 1 then
    begin
      DrawHi(F, X, Y, G, True, True);
      Inc(X, W + GlyphGap);
      Continue;
    end;
    for Row := 0 to FontCellH - 1 do
    begin
      Bits := GlyphBits[G * FontCellH + Row];
      for Col := 0 to W - 1 do
        if ((Bits and ($80 shr Col)) <> 0) and (((X + Col + 2 * (Y + Row)) and 3) <> 0) then
          FrameSet(F, X + Col, Y + Row, True);
    end;
    Inc(X, W + GlyphGap);
  end;
  Result := X - GlyphGap;
end;

function FitText(const S: string; MaxW: LongInt): string;
var
  Pos, Prev, W, DotsW: LongInt;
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
    Prev := Pos;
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

end.
