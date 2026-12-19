unit vy_utf8;
{$mode objfpc}{$H+}

interface

{ Decode an explicitly tagged UTF-8 byte sequence.
  Inputs not marked with code page 65001 are rejected as U+FFFD.
  Invalid sequences return U+FFFD and always advance by at least one byte. }
function NextUtf8CodePoint(const S: RawByteString; var Pos: LongInt): LongInt;

implementation

uses
  SysUtils;

function NextUtf8CodePoint(const S: RawByteString; var Pos: LongInt): LongInt;
var
  B, Need, I, Cp, Minimum: LongInt;
begin
  if (Pos < 1) or (Pos > Length(S)) then
  begin
    Pos := Length(S) + 1;
    Exit($FFFD);
  end;

  if StringCodePage(S) <> 65001 then
  begin
    Inc(Pos);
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

end.
