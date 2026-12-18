{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
unit koi8_u;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

const
  KOI8_U_ID = 'koi8-u';
  KOI8_U_NAME = 'KOI8-U';
  KOI8_U_CODEPAGE = 21866;
  KOI8_U_MIBENUM = 2088;

type
  TKoi8UStatus = (
    koi8UOK,
    koi8UInvalidUtf8,
    koi8UUnrepresentable
  );

{ KOI8-U is a complete 256-byte mapping. These functions expose the
  byte/scalar mapping and strict UTF-8 adapters for external boundaries. }
function Koi8UCodePointForByte(AByte: Byte;
  out ACodePoint: Cardinal): Boolean;
function Koi8UByteForCodePoint(ACodePoint: Cardinal;
  out AByte: Byte): Boolean;
function Koi8UEncode(const ASource: RawByteString;
  out ADest: RawByteString): TKoi8UStatus;
function Koi8UDecode(const ASource: RawByteString;
  out ADest: RawByteString): TKoi8UStatus;
function Koi8UStatusText(AStatus: TKoi8UStatus): ShortString;

implementation

const
  { RFC 2319, section "Specification of the upper part of KOI8-U codepage".
    Index 0 is byte $80; each following entry is the Unicode scalar for
    the next byte. The lower half $00..$7F is the ASCII identity mapping. }
  Koi8UHigh: array[0..127] of Cardinal = (
    { $80..$8F }
    $2500, $2502, $250C, $2510, $2514, $2518, $251C, $2524,
    $252C, $2534, $253C, $2580, $2584, $2588, $258C, $2590,
    { $90..$9F }
    $2591, $2592, $2593, $2320, $25A0, $2219, $221A, $2248,
    $2264, $2265, $00A0, $2321, $00B0, $00B2, $00B7, $00F7,
    { $A0..$AF }
    $2550, $2551, $2552, $0451, $0454, $2554, $0456, $0457,
    $2557, $2558, $2559, $255A, $255B, $0491, $255D, $255E,
    { $B0..$BF }
    $255F, $2560, $2561, $0401, $0404, $2563, $0406, $0407,
    $2566, $2567, $2568, $2569, $256A, $0490, $256C, $00A9,
    { $C0..$CF }
    $044E, $0430, $0431, $0446, $0434, $0435, $0444, $0433,
    $0445, $0438, $0439, $043A, $043B, $043C, $043D, $043E,
    { $D0..$DF }
    $043F, $044F, $0440, $0441, $0442, $0443, $0436, $0432,
    $044C, $044B, $0437, $0448, $044D, $0449, $0447, $044A,
    { $E0..$EF }
    $042E, $0410, $0411, $0426, $0414, $0415, $0424, $0413,
    $0425, $0418, $0419, $041A, $041B, $041C, $041D, $041E,
    { $F0..$FF }
    $041F, $042F, $0420, $0421, $0422, $0423, $0416, $0412,
    $042C, $042B, $0417, $0428, $042D, $0429, $0427, $042A
  );

function Koi8UCodePointForByte(AByte: Byte;
  out ACodePoint: Cardinal): Boolean;
begin
  if AByte < $80 then
    ACodePoint := AByte
  else
    ACodePoint := Koi8UHigh[AByte - $80];
  Result := True;
end;

function Koi8UByteForCodePoint(ACodePoint: Cardinal;
  out AByte: Byte): Boolean;
var
  I: SizeInt;
begin
  if ACodePoint < $80 then
  begin
    AByte := Byte(ACodePoint);
    Result := True;
    Exit;
  end;

  for I := Low(Koi8UHigh) to High(Koi8UHigh) do
    if Koi8UHigh[I] = ACodePoint then
    begin
      AByte := Byte(I + $80);
      Result := True;
      Exit;
    end;

  AByte := 0;
  Result := False;
end;

function IsUtf8Continuation(AByte: Byte): Boolean;
begin
  Result := (AByte and $C0) = $80;
end;

function NextUtf8CodePoint(const ASource: RawByteString;
  var APosition: SizeInt; out ACodePoint: Cardinal): Boolean;
var
  B0, B1, B2, B3: Byte;
  L: SizeInt;
begin
  Result := False;
  ACodePoint := 0;
  L := Length(ASource);
  if (APosition < 1) or (APosition > L) then
    Exit;

  B0 := Ord(ASource[APosition]);
  if B0 < $80 then
  begin
    ACodePoint := B0;
    Inc(APosition);
    Result := True;
    Exit;
  end;

  if (B0 >= $C2) and (B0 <= $DF) then
  begin
    if APosition + 1 > L then
      Exit;
    B1 := Ord(ASource[APosition + 1]);
    if not IsUtf8Continuation(B1) then
      Exit;
    ACodePoint := (Cardinal(B0 and $1F) shl 6) or
      Cardinal(B1 and $3F);
    Inc(APosition, 2);
    Result := True;
    Exit;
  end;

  if (B0 >= $E0) and (B0 <= $EF) then
  begin
    if APosition + 2 > L then
      Exit;
    B1 := Ord(ASource[APosition + 1]);
    B2 := Ord(ASource[APosition + 2]);
    if (not IsUtf8Continuation(B1)) or
      (not IsUtf8Continuation(B2)) then
      Exit;
    if (B0 = $E0) and (B1 < $A0) then
      Exit;
    if (B0 = $ED) and (B1 >= $A0) then
      Exit;
    ACodePoint := (Cardinal(B0 and $0F) shl 12) or
      (Cardinal(B1 and $3F) shl 6) or
      Cardinal(B2 and $3F);
    Inc(APosition, 3);
    Result := True;
    Exit;
  end;

  if (B0 >= $F0) and (B0 <= $F4) then
  begin
    if APosition + 3 > L then
      Exit;
    B1 := Ord(ASource[APosition + 1]);
    B2 := Ord(ASource[APosition + 2]);
    B3 := Ord(ASource[APosition + 3]);
    if (not IsUtf8Continuation(B1)) or
      (not IsUtf8Continuation(B2)) or
      (not IsUtf8Continuation(B3)) then
      Exit;
    if (B0 = $F0) and (B1 < $90) then
      Exit;
    if (B0 = $F4) and (B1 > $8F) then
      Exit;
    ACodePoint := (Cardinal(B0 and $07) shl 18) or
      (Cardinal(B1 and $3F) shl 12) or
      (Cardinal(B2 and $3F) shl 6) or
      Cardinal(B3 and $3F);
    Inc(APosition, 4);
    Result := True;
    Exit;
  end;
end;

procedure AppendUtf8CodePoint(var ADest: RawByteString;
  ACodePoint: Cardinal);
begin
  if ACodePoint <= $7F then
    ADest := ADest + Chr(Byte(ACodePoint))
  else if ACodePoint <= $7FF then
  begin
    ADest := ADest + Chr(Byte($C0 or (ACodePoint shr 6)));
    ADest := ADest + Chr(Byte($80 or (ACodePoint and $3F)));
  end
  else if ACodePoint <= $FFFF then
  begin
    ADest := ADest + Chr(Byte($E0 or (ACodePoint shr 12)));
    ADest := ADest + Chr(Byte($80 or ((ACodePoint shr 6) and $3F)));
    ADest := ADest + Chr(Byte($80 or (ACodePoint and $3F)));
  end
  else
  begin
    ADest := ADest + Chr(Byte($F0 or (ACodePoint shr 18)));
    ADest := ADest + Chr(Byte($80 or ((ACodePoint shr 12) and $3F)));
    ADest := ADest + Chr(Byte($80 or ((ACodePoint shr 6) and $3F)));
    ADest := ADest + Chr(Byte($80 or (ACodePoint and $3F)));
  end;
end;

function Koi8UEncode(const ASource: RawByteString;
  out ADest: RawByteString): TKoi8UStatus;
var
  Position: SizeInt;
  CodePoint: Cardinal;
  EncodedByte: Byte;
  Temp: RawByteString;
begin
  ADest := '';
  Temp := '';
  Position := 1;
  while Position <= Length(ASource) do
  begin
    if not NextUtf8CodePoint(ASource, Position, CodePoint) then
    begin
      Result := koi8UInvalidUtf8;
      Exit;
    end;

    if not Koi8UByteForCodePoint(CodePoint, EncodedByte) then
    begin
      Result := koi8UUnrepresentable;
      Exit;
    end;
    Temp := Temp + Chr(EncodedByte);
  end;

  ADest := Temp;
  Result := koi8UOK;
end;

function Koi8UDecode(const ASource: RawByteString;
  out ADest: RawByteString): TKoi8UStatus;
var
  I: SizeInt;
  CodePoint: Cardinal;
  Temp: RawByteString;
begin
  ADest := '';
  Temp := '';
  for I := 1 to Length(ASource) do
  begin
    Koi8UCodePointForByte(Byte(Ord(ASource[I])), CodePoint);
    AppendUtf8CodePoint(Temp, CodePoint);
  end;

  ADest := Temp;
  Result := koi8UOK;
end;

function Koi8UStatusText(AStatus: TKoi8UStatus): ShortString;
begin
  case AStatus of
    koi8UOK: Result := 'OK';
    koi8UInvalidUtf8: Result := 'invalid UTF-8 input';
    koi8UUnrepresentable: Result := 'Unicode scalar is not in KOI8-U';
  else
    Result := 'unknown KOI8-U status';
  end;
end;

end.
