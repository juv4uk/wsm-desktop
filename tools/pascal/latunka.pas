{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
unit latunka;

{$mode fpc}{$H+}
{$codepage utf8}

interface

type
  TLatunkaStatus = (
    latunkaOK,
    latunkaInvalidUtf8,
    latunkaInvalidLatin,
    latunkaInvalidEscape
  );

function LatunkaEncode(const ASource: RawByteString;
  var ADest: RawByteString): TLatunkaStatus;
function LatunkaDecode(const ASource: RawByteString;
  var ADest: RawByteString): TLatunkaStatus;
function LatunkaStatusText(AStatus: TLatunkaStatus): ShortString;

implementation

type
  TMapEntry = record
    CodePoint: Cardinal;
    Token: ShortString;
  end;

const
  HexDigits: ShortString = '0123456789ABCDEF';
  Maps: array[0..32] of TMapEntry = (
    (CodePoint: $0430; Token: 'a'),    { а }
    (CodePoint: $0431; Token: 'b'),    { б }
    (CodePoint: $0432; Token: 'v'),    { в }
    (CodePoint: $0433; Token: 'g'),    { г }
    (CodePoint: $0491; Token: 'gg'),   { ґ }
    (CodePoint: $0434; Token: 'd'),    { д }
    (CodePoint: $0435; Token: 'e'),    { е }
    (CodePoint: $0454; Token: 'je'),   { є }
    (CodePoint: $0436; Token: 'zh'),   { ж }
    (CodePoint: $0437; Token: 'z'),    { з }
    (CodePoint: $0438; Token: 'u'),    { и }
    (CodePoint: $0456; Token: 'i'),    { і }
    (CodePoint: $0457; Token: 'ji'),   { ї }
    (CodePoint: $0439; Token: 'j'),    { й }
    (CodePoint: $043A; Token: 'k'),    { к }
    (CodePoint: $043B; Token: 'l'),    { л }
    (CodePoint: $043C; Token: 'm'),    { м }
    (CodePoint: $043D; Token: 'n'),    { н }
    (CodePoint: $043E; Token: 'o'),    { о }
    (CodePoint: $043F; Token: 'p'),    { п }
    (CodePoint: $0440; Token: 'r'),    { р }
    (CodePoint: $0441; Token: 's'),    { с }
    (CodePoint: $0442; Token: 't'),    { т }
    (CodePoint: $0443; Token: 'y'),    { у }
    (CodePoint: $0444; Token: 'f'),    { ф }
    (CodePoint: $0445; Token: 'x'),    { х }
    (CodePoint: $0446; Token: 'c'),    { ц }
    (CodePoint: $0447; Token: 'ch'),   { ч }
    (CodePoint: $0448; Token: 'sh'),   { ш }
    (CodePoint: $0449; Token: 'shch'), { щ }
    (CodePoint: $044C; Token: ''''),   { ь }
    (CodePoint: $044E; Token: 'jy'),   { ю }
    (CodePoint: $044F; Token: 'ja')    { я }
  );

  ApostrophePrefixes: array[0..18] of ShortString = (
    'z', 's', 'pid', 'vid', 'nad', 'pered', 'roz', 'bez', 'ob',
    'miz', 'ponad', 'v', 'od', 'in', 'kon', 'syb', 'ad', 'dyt', 'pan'
  );

function IsAsciiUpper(C: Char): Boolean;
begin
  IsAsciiUpper := (C >= 'A') and (C <= 'Z');
end;

function IsAsciiLower(C: Char): Boolean;
begin
  IsAsciiLower := (C >= 'a') and (C <= 'z');
end;

function IsAsciiLetter(C: Char): Boolean;
begin
  IsAsciiLetter := IsAsciiUpper(C) or IsAsciiLower(C);
end;

function AsciiLower(C: Char): Char;
begin
  if IsAsciiUpper(C) then
    AsciiLower := Chr(Ord(C) + 32)
  else
    AsciiLower := C;
end;

function IsContinuation(B: Byte): Boolean;
begin
  IsContinuation := (B and $C0) = $80;
end;

function NextUtf8(const S: RawByteString; var Pos: SizeInt;
  var CodePoint: Cardinal): Boolean;
var
  B0, B1, B2, B3: Byte;
  L: SizeInt;
begin
  NextUtf8 := False;
  CodePoint := 0;
  L := Length(S);
  if (Pos < 1) or (Pos > L) then Exit;

  B0 := Ord(S[Pos]);
  if B0 < $80 then
  begin
    CodePoint := B0;
    Inc(Pos);
    Exit(True);
  end;

  if (B0 >= $C2) and (B0 <= $DF) then
  begin
    if Pos + 1 > L then Exit;
    B1 := Ord(S[Pos + 1]);
    if not IsContinuation(B1) then Exit;
    CodePoint := (Cardinal(B0 and $1F) shl 6) or Cardinal(B1 and $3F);
    Inc(Pos, 2);
    Exit(True);
  end;

  if (B0 >= $E0) and (B0 <= $EF) then
  begin
    if Pos + 2 > L then Exit;
    B1 := Ord(S[Pos + 1]);
    B2 := Ord(S[Pos + 2]);
    if (not IsContinuation(B1)) or (not IsContinuation(B2)) then Exit;
    if (B0 = $E0) and (B1 < $A0) then Exit;
    if (B0 = $ED) and (B1 >= $A0) then Exit;
    CodePoint := (Cardinal(B0 and $0F) shl 12) or
      (Cardinal(B1 and $3F) shl 6) or Cardinal(B2 and $3F);
    Inc(Pos, 3);
    Exit(True);
  end;

  if (B0 >= $F0) and (B0 <= $F4) then
  begin
    if Pos + 3 > L then Exit;
    B1 := Ord(S[Pos + 1]);
    B2 := Ord(S[Pos + 2]);
    B3 := Ord(S[Pos + 3]);
    if (not IsContinuation(B1)) or (not IsContinuation(B2)) or
      (not IsContinuation(B3)) then Exit;
    if (B0 = $F0) and (B1 < $90) then Exit;
    if (B0 = $F4) and (B1 > $8F) then Exit;
    CodePoint := (Cardinal(B0 and $07) shl 18) or
      (Cardinal(B1 and $3F) shl 12) or
      (Cardinal(B2 and $3F) shl 6) or Cardinal(B3 and $3F);
    Inc(Pos, 4);
    Exit(True);
  end;
end;

procedure AppendUtf8(var S: RawByteString; CodePoint: Cardinal);
begin
  if CodePoint <= $7F then
    S := S + Chr(Byte(CodePoint))
  else if CodePoint <= $7FF then
  begin
    S := S + Chr(Byte($C0 or (CodePoint shr 6)));
    S := S + Chr(Byte($80 or (CodePoint and $3F)));
  end
  else if CodePoint <= $FFFF then
  begin
    S := S + Chr(Byte($E0 or (CodePoint shr 12)));
    S := S + Chr(Byte($80 or ((CodePoint shr 6) and $3F)));
    S := S + Chr(Byte($80 or (CodePoint and $3F)));
  end
  else
  begin
    S := S + Chr(Byte($F0 or (CodePoint shr 18)));
    S := S + Chr(Byte($80 or ((CodePoint shr 12) and $3F)));
    S := S + Chr(Byte($80 or ((CodePoint shr 6) and $3F)));
    S := S + Chr(Byte($80 or (CodePoint and $3F)));
  end;
end;

function LowerCyrillicCodePoint(CodePoint: Cardinal): Cardinal;
begin
  LowerCyrillicCodePoint := CodePoint;
  if (CodePoint >= $0410) and (CodePoint <= $042F) then
    LowerCyrillicCodePoint := CodePoint + 32
  else
    case CodePoint of
      $0404: LowerCyrillicCodePoint := $0454;
      $0406: LowerCyrillicCodePoint := $0456;
      $0407: LowerCyrillicCodePoint := $0457;
      $0490: LowerCyrillicCodePoint := $0491;
    end;
end;

function UpperCyrillicCodePoint(CodePoint: Cardinal): Cardinal;
begin
  UpperCyrillicCodePoint := CodePoint;
  if (CodePoint >= $0430) and (CodePoint <= $044F) then
    UpperCyrillicCodePoint := CodePoint - 32
  else
    case CodePoint of
      $0454: UpperCyrillicCodePoint := $0404;
      $0456: UpperCyrillicCodePoint := $0406;
      $0457: UpperCyrillicCodePoint := $0407;
      $0491: UpperCyrillicCodePoint := $0490;
    end;
end;

function IsUpperCyrillic(CodePoint: Cardinal): Boolean;
begin
  IsUpperCyrillic := LowerCyrillicCodePoint(CodePoint) <> CodePoint;
end;

function MapCyrillic(CodePoint: Cardinal; var Token: ShortString): Boolean;
var
  I: SizeInt;
  LowerCP: Cardinal;
  IsUpper: Boolean;
begin
  LowerCP := LowerCyrillicCodePoint(CodePoint);
  IsUpper := LowerCP <> CodePoint;
  MapCyrillic := False;
  Token := '';
  for I := Low(Maps) to High(Maps) do
    if Maps[I].CodePoint = LowerCP then
    begin
      Token := Maps[I].Token;
      { Апостроф як знак м'якості не має регістру. }
      if IsUpper and (Length(Token) > 0) and (Token[1] <> '''') then
        Token[1] := Chr(Ord(Token[1]) - 32);
      MapCyrillic := True;
      Exit;
    end;
end;

procedure AppendByteEscape(var Dest: RawByteString; B: Byte);
begin
  Dest := Dest + '~' + HexDigits[(B shr 4) + 1] + HexDigits[(B and $0F) + 1];
end;

procedure AppendEscapedRange(var Dest: RawByteString;
  const Source: RawByteString; FirstPos, AfterLastPos: SizeInt);
var
  I: SizeInt;
begin
  for I := FirstPos to AfterLastPos - 1 do
    AppendByteEscape(Dest, Ord(Source[I]));
end;

function IsLabialOrR(CodePoint: Cardinal): Boolean;
var
  CP: Cardinal;
begin
  CP := LowerCyrillicCodePoint(CodePoint);
  IsLabialOrR := (CP = $0431) or (CP = $043F) or (CP = $0432) or
    (CP = $043C) or (CP = $0444) or (CP = $0440);
end;

function IsYotatedCodePoint(CodePoint: Cardinal): Boolean;
var
  CP: Cardinal;
begin
  CP := LowerCyrillicCodePoint(CodePoint);
  IsYotatedCodePoint := (CP = $044F) or (CP = $044E) or
    (CP = $0454) or (CP = $0457);
end;

function PrefixEquals(const S: RawByteString; const Prefix: ShortString): Boolean;
var
  I: SizeInt;
begin
  PrefixEquals := Length(S) = Length(Prefix);
  if not PrefixEquals then Exit;
  for I := 1 to Length(Prefix) do
    if AsciiLower(S[I]) <> Prefix[I] then
      Exit(False);
end;

function IsKnownPrefix(const Prefix: RawByteString): Boolean;
var
  I: SizeInt;
begin
  for I := Low(ApostrophePrefixes) to High(ApostrophePrefixes) do
    if PrefixEquals(Prefix, ApostrophePrefixes[I]) then
      Exit(True);
  IsKnownPrefix := False;
end;

function IsHardApostrophe(PreviousCodePoint, NextCodePoint: Cardinal;
  const EncodedWordPrefix: RawByteString): Boolean;
begin
  IsHardApostrophe := IsYotatedCodePoint(NextCodePoint) and
    (IsLabialOrR(PreviousCodePoint) or IsKnownPrefix(EncodedWordPrefix));
end;

function PeekUtf8(const S: RawByteString; Pos: SizeInt;
  var CodePoint: Cardinal): Boolean;
begin
  PeekUtf8 := NextUtf8(S, Pos, CodePoint);
end;

function HexValue(C: Char): LongInt;
begin
  if (C >= '0') and (C <= '9') then
    HexValue := Ord(C) - Ord('0')
  else if (C >= 'A') and (C <= 'F') then
    HexValue := Ord(C) - Ord('A') + 10
  else if (C >= 'a') and (C <= 'f') then
    HexValue := Ord(C) - Ord('a') + 10
  else
    HexValue := -1;
end;

function MatchToken(const S: RawByteString; Pos: SizeInt;
  const LowerToken: ShortString; var IsUpper: Boolean): Boolean;
var
  I, TokenLen: SizeInt;
  AllLower, AllUpper, TitleCase: Boolean;
begin
  MatchToken := False;
  IsUpper := False;
  TokenLen := Length(LowerToken);
  if (TokenLen = 0) or (Pos + TokenLen - 1 > Length(S)) then Exit;

  for I := 1 to TokenLen do
    if AsciiLower(S[Pos + I - 1]) <> LowerToken[I] then
      Exit;

  AllLower := True;
  AllUpper := True;
  for I := 1 to TokenLen do
  begin
    if not IsAsciiLower(S[Pos + I - 1]) then AllLower := False;
    if not IsAsciiUpper(S[Pos + I - 1]) then AllUpper := False;
  end;
  TitleCase := IsAsciiUpper(S[Pos]) and (TokenLen > 1);
  if TitleCase then
    for I := 2 to TokenLen do
      if not IsAsciiLower(S[Pos + I - 1]) then
        TitleCase := False;

  if AllLower then
    MatchToken := True
  else if AllUpper or TitleCase or ((TokenLen = 1) and IsAsciiUpper(S[Pos])) then
  begin
    IsUpper := True;
    MatchToken := True;
  end;
end;

function IsNextYotatedToken(const S: RawByteString; Pos: SizeInt): Boolean;
var
  A, B: Char;
begin
  IsNextYotatedToken := False;
  if Pos + 1 > Length(S) then Exit;
  A := AsciiLower(S[Pos]);
  B := AsciiLower(S[Pos + 1]);
  IsNextYotatedToken := (A = 'j') and ((B = 'a') or (B = 'e') or
    (B = 'i') or (B = 'y'));
end;

function FindLatinToken(const S: RawByteString; Pos: SizeInt;
  var CodePoint: Cardinal; var TokenLen: SizeInt;
  var IsUpper: Boolean): Boolean;
var
  I, BestLen: SizeInt;
  Upper: Boolean;
begin
  FindLatinToken := False;
  CodePoint := 0;
  TokenLen := 0;
  IsUpper := False;
  BestLen := 0;

  for I := Low(Maps) to High(Maps) do
  begin
    if Maps[I].Token = '''' then Continue;
    if Length(Maps[I].Token) <= BestLen then Continue;
    if MatchToken(S, Pos, Maps[I].Token, Upper) then
    begin
      BestLen := Length(Maps[I].Token);
      CodePoint := Maps[I].CodePoint;
      TokenLen := BestLen;
      IsUpper := Upper;
      FindLatinToken := True;
    end;
  end;
end;

function LatunkaEncode(const ASource: RawByteString;
  var ADest: RawByteString): TLatunkaStatus;
var
  P, StartPos, NextPos, WordStart: SizeInt;
  CP, NextCP, PreviousCP: Cardinal;
  Token: ShortString;
  Prefix: RawByteString;
begin
  ADest := '';
  LatunkaEncode := latunkaOK;
  P := 1;
  PreviousCP := 0;
  WordStart := 1;

  while P <= Length(ASource) do
  begin
    StartPos := P;
    if not NextUtf8(ASource, P, CP) then
    begin
      ADest := '';
      Exit(latunkaInvalidUtf8);
    end;

    if MapCyrillic(CP, Token) then
    begin
      ADest := ADest + Token;
      PreviousCP := CP;
      Continue;
    end;

    if (CP = $0027) or (CP = $02BC) or (CP = $2019) then
    begin
      NextPos := P;
      Prefix := Copy(ADest, WordStart, Length(ADest) - WordStart + 1);
      if PeekUtf8(ASource, NextPos, NextCP) then
        if IsHardApostrophe(PreviousCP, NextCP, Prefix) then
        begin
          ADest := ADest + '''';
          PreviousCP := CP;
          Continue;
        end;
      AppendEscapedRange(ADest, ASource, StartPos, P);
      PreviousCP := 0;
      WordStart := Length(ADest) + 1;
      Continue;
    end;

    if (CP < $80) and IsAsciiLetter(Chr(Byte(CP))) then
    begin
      AppendEscapedRange(ADest, ASource, StartPos, P);
      PreviousCP := 0;
      WordStart := Length(ADest) + 1;
      Continue;
    end;

    if (CP < $80) and (CP <> Ord('~')) then
    begin
      ADest := ADest + Chr(Byte(CP));
      PreviousCP := 0;
      WordStart := Length(ADest) + 1;
      Continue;
    end;

    AppendEscapedRange(ADest, ASource, StartPos, P);
    PreviousCP := 0;
    WordStart := Length(ADest) + 1;
  end;
end;

function LatunkaDecode(const ASource: RawByteString;
  var ADest: RawByteString): TLatunkaStatus;
var
  P, TokenLen, WordStart, H1, H2: SizeInt;
  CP, LastCP: Cardinal;
  IsUpper, TokenMatched: Boolean;
  Prefix: RawByteString;
begin
  ADest := '';
  LatunkaDecode := latunkaOK;
  P := 1;
  WordStart := 1;
  LastCP := 0;

  while P <= Length(ASource) do
  begin
    if Ord(ASource[P]) > $7F then
    begin
      ADest := '';
      Exit(latunkaInvalidLatin);
    end;

    if ASource[P] = '~' then
    begin
      if P + 2 > Length(ASource) then
      begin
        ADest := '';
        Exit(latunkaInvalidEscape);
      end;
      H1 := HexValue(ASource[P + 1]);
      H2 := HexValue(ASource[P + 2]);
      if (H1 < 0) or (H2 < 0) then
      begin
        ADest := '';
        Exit(latunkaInvalidEscape);
      end;
      ADest := ADest + Chr((H1 shl 4) or H2);
      Inc(P, 3);
      LastCP := 0;
      WordStart := P;
      Continue;
    end;

    if ASource[P] = '''' then
    begin
      Prefix := Copy(ASource, WordStart, P - WordStart);
      if IsNextYotatedToken(ASource, P + 1) and
        (IsLabialOrR(LastCP) or IsKnownPrefix(Prefix)) then
      begin
        AppendUtf8(ADest, $0027);
        LastCP := $0027;
      end
      else
      begin
        if IsUpperCyrillic(LastCP) then
          AppendUtf8(ADest, $042C)
        else
          AppendUtf8(ADest, $044C);
        LastCP := $044C;
      end;
      Inc(P);
      Continue;
    end;

    TokenMatched := FindLatinToken(ASource, P, CP, TokenLen, IsUpper);
    if TokenMatched then
    begin
      if IsUpper then
        CP := UpperCyrillicCodePoint(CP);
      AppendUtf8(ADest, CP);
      LastCP := CP;
      Inc(P, TokenLen);
      Continue;
    end;

    if not IsAsciiLetter(ASource[P]) then
    begin
      ADest := ADest + ASource[P];
      LastCP := 0;
      WordStart := P + 1;
      Inc(P);
      Continue;
    end;

    ADest := '';
    Exit(latunkaInvalidLatin);
  end;

  P := 1;
  while P <= Length(ADest) do
    if not NextUtf8(ADest, P, CP) then
    begin
      ADest := '';
      Exit(latunkaInvalidUtf8);
    end;
end;

function LatunkaStatusText(AStatus: TLatunkaStatus): ShortString;
begin
  case AStatus of
    latunkaOK: LatunkaStatusText := 'OK';
    latunkaInvalidUtf8: LatunkaStatusText := 'Input is not valid UTF-8';
    latunkaInvalidLatin: LatunkaStatusText := 'Invalid or unsupported Latunka sequence';
    latunkaInvalidEscape: LatunkaStatusText := 'Invalid ~HH byte escape';
  end;
end;

end.
