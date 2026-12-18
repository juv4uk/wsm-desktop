{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ KOI8-U (RFC 2319, CP21866) — таблиця й суворі перетворення на межах.

  Це стандартне кодування, не власний варіант: таблиця відповідає RFC 2319
  (стандартна таблиця RFC 2319: кирилиця плюс українські літери
  0xA4/0xA6/0xA7/0xAD та 0xB4/0xB6/0xB7/0xBD,
  а також 0xAE/0xBE у KOI8-U для короткого ў). Жодного іншого варіанта
  кодування тут немає.

  Одиниця призначена і для образу системи, тому в ній немає керованих рядків,
  класів і RTL: лише Byte/LongWord/PByte і явні буфери з довжинами.
  UTF-8 лишається тільки на межах (зовнішні формати, протоколи, обмін з
  хостом); перетворення строгі й fail-closed. }
unit koi8u;

{$mode objfpc}{$H+}

interface

const
  { KOI8-U: байт -> кодова точка Unicode. }
  Koi8uCodepoints: array[0..255] of LongWord = (
    $0000, $0001, $0002, $0003, $0004, $0005, $0006, $0007,
    $0008, $0009, $000A, $000B, $000C, $000D, $000E, $000F,
    $0010, $0011, $0012, $0013, $0014, $0015, $0016, $0017,
    $0018, $0019, $001A, $001B, $001C, $001D, $001E, $001F,
    $0020, $0021, $0022, $0023, $0024, $0025, $0026, $0027,
    $0028, $0029, $002A, $002B, $002C, $002D, $002E, $002F,
    $0030, $0031, $0032, $0033, $0034, $0035, $0036, $0037,
    $0038, $0039, $003A, $003B, $003C, $003D, $003E, $003F,
    $0040, $0041, $0042, $0043, $0044, $0045, $0046, $0047,
    $0048, $0049, $004A, $004B, $004C, $004D, $004E, $004F,
    $0050, $0051, $0052, $0053, $0054, $0055, $0056, $0057,
    $0058, $0059, $005A, $005B, $005C, $005D, $005E, $005F,
    $0060, $0061, $0062, $0063, $0064, $0065, $0066, $0067,
    $0068, $0069, $006A, $006B, $006C, $006D, $006E, $006F,
    $0070, $0071, $0072, $0073, $0074, $0075, $0076, $0077,
    $0078, $0079, $007A, $007B, $007C, $007D, $007E, $007F,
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
  Result := Koi8uCodepoints[B];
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
    if Koi8uCodepoints[I] = Cp then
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
    Cp := Koi8uCodepoints[Src[I]];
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
