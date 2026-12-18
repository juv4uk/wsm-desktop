{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
unit koi8_ua;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

const
  KOI8_UA_ID = 'koi8-ua';
  KOI8_UA_LETTER_COUNT = 66;

type
  TKoi8UAStatus = (
    koi8UAOK,
    koi8UAInvalidUtf8,
    koi8UAUnrepresentable,
    koi8UAUnassignedByte
  );

{ Strict conversion between UTF-8 and the KOI8-UA byte profile.
  ASCII bytes 00..7F pass through unchanged. The upper half accepts only
  the 66 modern Ukrainian alphabet characters. }
function Koi8UAEncode(const ASource: RawByteString;
  out ADest: RawByteString): TKoi8UAStatus;
function Koi8UADecode(const ASource: RawByteString;
  out ADest: RawByteString): TKoi8UAStatus;

{ Explicit historical KOI 7-bit shadow projection. ASCII passes through;
  each Ukrainian KOI8-UA letter maps to its documented printable ASCII
  projection. Unassigned upper bytes are rejected. This is not a reversible
  transliteration of a mixed ASCII/Ukrainian stream. }
function Koi8UAProject7(const ASource: RawByteString;
  out ADest: RawByteString): TKoi8UAStatus;

function Koi8UAByteForCodePoint(ACodePoint: Cardinal;
  out AByte: Byte): Boolean;
function Koi8UACodePointForByte(AByte: Byte;
  out ACodePoint: Cardinal): Boolean;
function Koi8UAStatusText(AStatus: TKoi8UAStatus): ShortString;

implementation

type
  TLetterMapEntry = record
    CodePoint: Cardinal;
    ByteValue: Byte;
    Projection: Char;
  end;

const
  { The byte positions are the KOI8-U positions already assigned to the
    modern Ukrainian alphabet. No other upper-half KOI8-U symbol is kept. }
  LetterMap: array[0..65] of TLetterMapEntry = (
    (CodePoint: $0454; ByteValue: $A4; Projection: '$'),  { є }
    (CodePoint: $0456; ByteValue: $A6; Projection: '&'),  { і }
    (CodePoint: $0457; ByteValue: $A7; Projection: #39),  { ї }
    (CodePoint: $0491; ByteValue: $AD; Projection: '-'),  { ґ }
    (CodePoint: $0404; ByteValue: $B4; Projection: '4'),  { Є }
    (CodePoint: $0406; ByteValue: $B6; Projection: '6'),  { І }
    (CodePoint: $0407; ByteValue: $B7; Projection: '7'),  { Ї }
    (CodePoint: $0490; ByteValue: $BD; Projection: '='),  { Ґ }

    (CodePoint: $044E; ByteValue: $C0; Projection: '@'),  { ю }
    (CodePoint: $0430; ByteValue: $C1; Projection: 'A'),  { а }
    (CodePoint: $0431; ByteValue: $C2; Projection: 'B'),  { б }
    (CodePoint: $0446; ByteValue: $C3; Projection: 'C'),  { ц }
    (CodePoint: $0434; ByteValue: $C4; Projection: 'D'),  { д }
    (CodePoint: $0435; ByteValue: $C5; Projection: 'E'),  { е }
    (CodePoint: $0444; ByteValue: $C6; Projection: 'F'),  { ф }
    (CodePoint: $0433; ByteValue: $C7; Projection: 'G'),  { г }
    (CodePoint: $0445; ByteValue: $C8; Projection: 'H'),  { х }
    (CodePoint: $0438; ByteValue: $C9; Projection: 'I'),  { и }
    (CodePoint: $0439; ByteValue: $CA; Projection: 'J'),  { й }
    (CodePoint: $043A; ByteValue: $CB; Projection: 'K'),  { к }
    (CodePoint: $043B; ByteValue: $CC; Projection: 'L'),  { л }
    (CodePoint: $043C; ByteValue: $CD; Projection: 'M'),  { м }
    (CodePoint: $043D; ByteValue: $CE; Projection: 'N'),  { н }
    (CodePoint: $043E; ByteValue: $CF; Projection: 'O'),  { о }
    (CodePoint: $043F; ByteValue: $D0; Projection: 'P'),  { п }
    (CodePoint: $044F; ByteValue: $D1; Projection: 'Q'),  { я }
    (CodePoint: $0440; ByteValue: $D2; Projection: 'R'),  { р }
    (CodePoint: $0441; ByteValue: $D3; Projection: 'S'),  { с }
    (CodePoint: $0442; ByteValue: $D4; Projection: 'T'),  { т }
    (CodePoint: $0443; ByteValue: $D5; Projection: 'U'),  { у }
    (CodePoint: $0436; ByteValue: $D6; Projection: 'V'),  { ж }
    (CodePoint: $0432; ByteValue: $D7; Projection: 'W'),  { в }
    (CodePoint: $044C; ByteValue: $D8; Projection: 'X'),  { ь }
    (CodePoint: $0437; ByteValue: $DA; Projection: 'Z'),  { з }
    (CodePoint: $0448; ByteValue: $DB; Projection: '['),  { ш }
    (CodePoint: $0449; ByteValue: $DD; Projection: ']'),  { щ }
    (CodePoint: $0447; ByteValue: $DE; Projection: '^'),  { ч }

    (CodePoint: $042E; ByteValue: $E0; Projection: '`'), { Ю }
    (CodePoint: $0410; ByteValue: $E1; Projection: 'a'),  { А }
    (CodePoint: $0411; ByteValue: $E2; Projection: 'b'),  { Б }
    (CodePoint: $0426; ByteValue: $E3; Projection: 'c'),  { Ц }
    (CodePoint: $0414; ByteValue: $E4; Projection: 'd'),  { Д }
    (CodePoint: $0415; ByteValue: $E5; Projection: 'e'),  { Е }
    (CodePoint: $0424; ByteValue: $E6; Projection: 'f'),  { Ф }
    (CodePoint: $0413; ByteValue: $E7; Projection: 'g'),  { Г }
    (CodePoint: $0425; ByteValue: $E8; Projection: 'h'),  { Х }
    (CodePoint: $0418; ByteValue: $E9; Projection: 'i'),  { И }
    (CodePoint: $0419; ByteValue: $EA; Projection: 'j'),  { Й }
    (CodePoint: $041A; ByteValue: $EB; Projection: 'k'),  { К }
    (CodePoint: $041B; ByteValue: $EC; Projection: 'l'),  { Л }
    (CodePoint: $041C; ByteValue: $ED; Projection: 'm'),  { М }
    (CodePoint: $041D; ByteValue: $EE; Projection: 'n'),  { Н }
    (CodePoint: $041E; ByteValue: $EF; Projection: 'o'),  { О }
    (CodePoint: $041F; ByteValue: $F0; Projection: 'p'),  { П }
    (CodePoint: $042F; ByteValue: $F1; Projection: 'q'),  { Я }
    (CodePoint: $0420; ByteValue: $F2; Projection: 'r'),  { Р }
    (CodePoint: $0421; ByteValue: $F3; Projection: 's'),  { С }
    (CodePoint: $0422; ByteValue: $F4; Projection: 't'),  { Т }
    (CodePoint: $0423; ByteValue: $F5; Projection: 'u'),  { У }
    (CodePoint: $0416; ByteValue: $F6; Projection: 'v'),  { Ж }
    (CodePoint: $0412; ByteValue: $F7; Projection: 'w'),  { В }
    (CodePoint: $042C; ByteValue: $F8; Projection: 'x'),  { Ь }
    (CodePoint: $0417; ByteValue: $FA; Projection: 'z'),  { З }
    (CodePoint: $0428; ByteValue: $FB; Projection: '{'),  { Ш }
    (CodePoint: $0429; ByteValue: $FD; Projection: '}'),  { Щ }
    (CodePoint: $0427; ByteValue: $FE; Projection: '~')   { Ч }
  );

function FindByByte(AByte: Byte; out AEntry: TLetterMapEntry): Boolean;
var
  I: SizeInt;
begin
  Result := False;
  AEntry.CodePoint := 0;
  AEntry.ByteValue := 0;
  AEntry.Projection := #0;
  for I := Low(LetterMap) to High(LetterMap) do
    if LetterMap[I].ByteValue = AByte then
    begin
      AEntry := LetterMap[I];
      Result := True;
      Exit;
    end;
end;

function Koi8UAByteForCodePoint(ACodePoint: Cardinal;
  out AByte: Byte): Boolean;
var
  I: SizeInt;
begin
  Result := False;
  AByte := 0;
  for I := Low(LetterMap) to High(LetterMap) do
    if LetterMap[I].CodePoint = ACodePoint then
    begin
      AByte := LetterMap[I].ByteValue;
      Result := True;
      Exit;
    end;
end;

function Koi8UACodePointForByte(AByte: Byte;
  out ACodePoint: Cardinal): Boolean;
var
  Entry: TLetterMapEntry;
begin
  Result := FindByByte(AByte, Entry);
  if Result then
    ACodePoint := Entry.CodePoint
  else
    ACodePoint := 0;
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

function Koi8UAEncode(const ASource: RawByteString;
  out ADest: RawByteString): TKoi8UAStatus;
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
      Result := koi8UAInvalidUtf8;
      Exit;
    end;

    if CodePoint <= $7F then
      Temp := Temp + Chr(Byte(CodePoint))
    else if Koi8UAByteForCodePoint(CodePoint, EncodedByte) then
      Temp := Temp + Chr(EncodedByte)
    else
    begin
      Result := koi8UAUnrepresentable;
      Exit;
    end;
  end;

  ADest := Temp;
  Result := koi8UAOK;
end;

function Koi8UADecode(const ASource: RawByteString;
  out ADest: RawByteString): TKoi8UAStatus;
var
  I: SizeInt;
  AByte: Byte;
  CodePoint: Cardinal;
  Temp: RawByteString;
begin
  ADest := '';
  Temp := '';
  for I := 1 to Length(ASource) do
  begin
    AByte := Ord(ASource[I]);
    if AByte < $80 then
      AppendUtf8CodePoint(Temp, AByte)
    else if Koi8UACodePointForByte(AByte, CodePoint) then
      AppendUtf8CodePoint(Temp, CodePoint)
    else
    begin
      Result := koi8UAUnassignedByte;
      Exit;
    end;
  end;

  ADest := Temp;
  Result := koi8UAOK;
end;

function Koi8UAProject7(const ASource: RawByteString;
  out ADest: RawByteString): TKoi8UAStatus;
var
  I: SizeInt;
  AByte: Byte;
  Entry: TLetterMapEntry;
  Temp: RawByteString;
begin
  ADest := '';
  Temp := '';
  for I := 1 to Length(ASource) do
  begin
    AByte := Ord(ASource[I]);
    if AByte < $80 then
      Temp := Temp + Chr(AByte)
    else if FindByByte(AByte, Entry) then
      Temp := Temp + Entry.Projection
    else
    begin
      Result := koi8UAUnassignedByte;
      Exit;
    end;
  end;

  ADest := Temp;
  Result := koi8UAOK;
end;

function Koi8UAStatusText(AStatus: TKoi8UAStatus): ShortString;
begin
  case AStatus of
    koi8UAOK: Result := 'OK';
    koi8UAInvalidUtf8: Result := 'invalid UTF-8 input';
    koi8UAUnrepresentable: Result := 'Unicode character is not in KOI8-UA';
    koi8UAUnassignedByte: Result := 'unassigned KOI8-UA byte';
  else
    Result := 'unknown KOI8-UA status';
  end;
end;

end.
