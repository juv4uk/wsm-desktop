{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
unit vy_utf8;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

{ Explicit UTF-8 operations. Call only at a boundary whose contract says
  that the input bytes are UTF-8. No encoding guessing from byte patterns
  or StringCodePage: FPC can tag raw KOI8-U literals with CP65001. }
function NextUtf8CodePoint(const S: RawByteString; var Pos: LongInt): LongInt;
{ Truncate an explicitly UTF-8 byte string without splitting a code point.
  The input and result remain RawByteString; no UnicodeString conversion. }
function Utf8SafeTruncateBytes(const S: RawByteString; MaxBytes: LongInt): RawByteString;

implementation

function NextUtf8CodePoint(const S: RawByteString; var Pos: LongInt): LongInt;
var
  B, Need, I, Cp, Minimum: LongInt;
begin
  if (Pos < 1) or (Pos > Length(S)) then
  begin
    Pos := Length(S) + 1;
    Exit($FFFD);
  end;

  B := Ord(S[Pos]);
  if B < $80 then
  begin
    Inc(Pos);
    Exit(B);
  end;

  if (B >= $C2) and (B <= $DF) then
  begin
    Need := 1;
    Cp := B and $1F;
    Minimum := $80;
  end
  else if (B >= $E0) and (B <= $EF) then
  begin
    Need := 2;
    Cp := B and $0F;
    Minimum := $800;
  end
  else if (B >= $F0) and (B <= $F4) then
  begin
    Need := 3;
    Cp := B and $07;
    Minimum := $10000;
  end
  else
  begin
    Inc(Pos);
    Exit($FFFD);
  end;

  if Pos + Need > Length(S) then
  begin
    Pos := Length(S) + 1;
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
  if (Cp < Minimum) or (Cp > $10FFFF) or
     ((Cp >= $D800) and (Cp <= $DFFF)) then
    Exit($FFFD);

  Result := Cp;
end;

function Utf8SafeTruncateBytes(const S: RawByteString; MaxBytes: LongInt): RawByteString;
var
  K: LongInt;
begin
  if MaxBytes <= 0 then
    Exit('');
  if Length(S) <= MaxBytes then
    Exit(S);

  K := MaxBytes;
  while (K > 0) and ((Ord(S[K + 1]) and $C0) = $80) do
    Dec(K);
  Result := Copy(S, 1, K);
end;

end.
