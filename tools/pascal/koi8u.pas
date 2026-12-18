{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ KOI8-U (RFC 2319, CP21866) — таблиця й суворі перетворення на межах.

  Це стандартне кодування, не власний варіант: таблиця відповідає RFC 2319
  (KOI8-R плюс українські літери 0xA4/0xA6/0xA7/0xAD та 0xB4/0xB6/0xB7/0xBD,
  а також 0xAE/0xBE у KOI8-U для короткого ў). Жодного іншого варіанта
  кодування тут немає.

  Одиниця призначена і для образу системи, тому в ній немає керованих рядків,
  класів і RTL: лише Byte/LongWord/PByte і явні буфери з довжинами.
  UTF-8 лишається тільки на межах (зовнішні формати, протоколи, обмін з
  хостом); перетворення строгі й fail-closed. }
unit koi8u;

{$mode objfpc}{$H+}

interface

uses
  koi8_u_table;

const
  { Скільки байтів займає кодова точка в UTF-8 (1..4); 0 — поза Unicode. }
  Koi8uMaxUtf8Bytes = 4;

{ Кодова точка для байта KOI8-U. Усі 256 байтів визначені. }
function Koi8uToCodepoint(B: Byte): LongWord;

{ Байт KOI8-U для кодової точки. False — символу немає в KOI8-U (fail-closed). }
function CodepointToKoi8u(Cp: LongWord; out B: Byte): Boolean;

{ Строге KOI8-U -> UTF-8. False — не вистачило місця або некоректний аргумент;
  у цьому разі Dst вважається недописаним і Written = 0. }
function Koi8uToUtf8(const Src: PByte; SrcLen: LongInt;
  Dst: PByte; DstCap: LongInt; out Written: LongInt): Boolean;

{ Строге UTF-8 -> KOI8-U. False — некоректний UTF-8, символ поза KOI8-U
  або не вистачило місця; Written = 0. }
function Utf8ToKoi8u(const Src: PByte; SrcLen: LongInt;
  Dst: PByte; DstCap: LongInt; out Written: LongInt): Boolean;

{ Довжина UTF-8 подання кодової точки; 0 — некоректна точка (сурогат,
  більше за U+10FFFF). }
function Utf8Length(Cp: LongWord): LongInt;

implementation

function Koi8uToCodepoint(B: Byte): LongWord;
begin
  Result := Koi8uCodepoint[B];
end;

function Utf8Length(Cp: LongWord): LongInt;
begin
  if (Cp > $10FFFF) or ((Cp >= $D800) and (Cp <= $DFFF)) then
    Result := 0
  else if Cp < $80 then
    Result := 1
  else if Cp < $800 then
    Result := 2
  else if Cp < $10000 then
    Result := 3
  else
    Result := 4;
end;

function CodepointToKoi8u(Cp: LongWord; out B: Byte): Boolean;
var
  I: LongInt;
begin
  B := 0;
  Result := False;
  for I := 0 to 255 do
    if Koi8uCodepoint[I] = Cp then
    begin
      B := Byte(I);
      Result := True;
      Exit;
    end;
end;

function Koi8uToUtf8(const Src: PByte; SrcLen: LongInt;
  Dst: PByte; DstCap: LongInt; out Written: LongInt): Boolean;
var
  I, N, Need: LongInt;
  Cp: LongWord;
begin
  Written := 0;
  Result := False;
  if (SrcLen < 0) or (DstCap < 0) then
    Exit;
  if (SrcLen > 0) and ((Src = nil) or (Dst = nil)) then
    Exit;
  N := 0;
  for I := 0 to SrcLen - 1 do
  begin
    Cp := Koi8uCodepoint[Src[I]];
    Need := Utf8Length(Cp);
    if Need = 0 then
      Exit;
    if N + Need > DstCap then
      Exit;
    case Need of
      1: begin
           Dst[N] := Byte(Cp);
         end;
      2: begin
           Dst[N] := Byte($C0 or (Cp shr 6));
           Dst[N + 1] := Byte($80 or (Cp and $3F));
         end;
      3: begin
           Dst[N] := Byte($E0 or (Cp shr 12));
           Dst[N + 1] := Byte($80 or ((Cp shr 6) and $3F));
           Dst[N + 2] := Byte($80 or (Cp and $3F));
         end;
      4: begin
           Dst[N] := Byte($F0 or (Cp shr 18));
           Dst[N + 1] := Byte($80 or ((Cp shr 12) and $3F));
           Dst[N + 2] := Byte($80 or ((Cp shr 6) and $3F));
           Dst[N + 3] := Byte($80 or (Cp and $3F));
         end;
    end;
    Inc(N, Need);
  end;
  Written := N;
  Result := True;
end;

function Utf8ToKoi8u(const Src: PByte; SrcLen: LongInt;
  Dst: PByte; DstCap: LongInt; out Written: LongInt): Boolean;
var
  I, N, Extra, K: LongInt;
  Cp: LongWord;
  B: Byte;
  Lo, Hi: Byte;
begin
  Written := 0;
  Result := False;
  if (SrcLen < 0) or (DstCap < 0) then
    Exit;
  if (SrcLen > 0) and ((Src = nil) or (Dst = nil)) then
    Exit;
  N := 0;
  I := 0;
  while I < SrcLen do
  begin
    B := Src[I];
    if B < $80 then
    begin
      Cp := B;
      Extra := 0;
    end
    else if (B and $E0) = $C0 then
    begin
      Cp := B and $1F;
      Extra := 1;
      Lo := $80; Hi := $BF;
    end
    else if (B and $F0) = $E0 then
    begin
      Cp := B and $0F;
      Extra := 2;
      Lo := $80; Hi := $BF;
    end
    else if (B and $F8) = $F0 then
    begin
      Cp := B and $07;
      Extra := 3;
      Lo := $80; Hi := $BF;
    end
    else
      Exit;
    if I + Extra >= SrcLen then
      Exit;
    for K := 1 to Extra do
    begin
      B := Src[I + K];
      if (B < Lo) or (B > Hi) then
        Exit;
      Cp := (Cp shl 6) or (B and $3F);
      { Після першого продовження межі звужуються, щоб не пропустити
        overlong-форми. }
      if Extra = 1 then
      begin
        Lo := $80;
        Hi := $BF;
      end;
    end;
    if Utf8Length(Cp) <> Extra + 1 then
      Exit;
    if not CodepointToKoi8u(Cp, B) then
      Exit;
    if N + 1 > DstCap then
      Exit;
    Dst[N] := B;
    Inc(N);
    Inc(I, Extra + 1);
  end;
  Written := N;
  Result := True;
end;

end.
