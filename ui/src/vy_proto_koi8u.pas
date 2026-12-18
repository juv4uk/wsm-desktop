{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Explicit boundary between internal KOI8-U bytes and the UTF-8 surface wire
  protocol. The code page mapping and conversions are provided by Free Pascal
  RTL units cpkoi8_u and fpwidestring; this unit contains no mapping table.

  Inputs are byte pointers with explicit lengths. Dest is changed only after
  the complete conversion and reverse validation have succeeded.
}
unit vy_proto_koi8u;

{$mode objfpc}{$H+}{$codepage UTF8}

interface

const
  Koi8UCodePage = 21866;

type
  TKoi8UProtoStatus = (
    kupsOk,
    kupsInvalidArgument,
    kupsInvalidUtf8,
    kupsNotRepresentable
  );

{ Convert CP 21866 bytes to UTF-8 wire bytes. Dest is returned as RawByteString
  with CP_NONE metadata; embedded NUL bytes are preserved. }
function Koi8UToWireUtf8(Source: PByte; SourceLength: SizeInt;
  var Dest: RawByteString): TKoi8UProtoStatus;

{ Validate UTF-8 wire bytes and convert them to CP 21866. Invalid UTF-8 and
  Unicode scalars not representable in KOI8-U have distinct statuses. }
function WireUtf8ToKoi8U(Source: PByte; SourceLength: SizeInt;
  var Dest: RawByteString): TKoi8UProtoStatus;

implementation

uses
  fpwidestring,
  cpkoi8_u;

type
  TKoi8UString = type AnsiString(21866);

function IsContinuation(Value: Byte): Boolean;
begin
  Result := (Value and $C0) = $80;
end;

function IsValidUtf8(Data: PByte; DataLength: SizeInt): Boolean;
var
  I: SizeInt;
  Lead, Second, Third, Fourth: Byte;
begin
  Result := False;
  if DataLength < 0 then
    Exit;
  if (Data = nil) and (DataLength <> 0) then
    Exit;

  I := 0;
  while I < DataLength do
  begin
    Lead := Data[I];

    if Lead <= $7F then
      Inc(I)
    else if (Lead >= $C2) and (Lead <= $DF) then
    begin
      if (DataLength - I) < 2 then
        Exit;
      Second := Data[I + 1];
      if not IsContinuation(Second) then
        Exit;
      Inc(I, 2);
    end
    else if (Lead >= $E0) and (Lead <= $EF) then
    begin
      if (DataLength - I) < 3 then
        Exit;
      Second := Data[I + 1];
      Third := Data[I + 2];
      if not IsContinuation(Second) or not IsContinuation(Third) then
        Exit;
      if ((Lead = $E0) and (Second < $A0)) or
         ((Lead = $ED) and (Second >= $A0)) then
        Exit;
      Inc(I, 3);
    end
    else if (Lead >= $F0) and (Lead <= $F4) then
    begin
      if (DataLength - I) < 4 then
        Exit;
      Second := Data[I + 1];
      Third := Data[I + 2];
      Fourth := Data[I + 3];
      if not IsContinuation(Second) or
         not IsContinuation(Third) or
         not IsContinuation(Fourth) then
        Exit;
      if ((Lead = $F0) and (Second < $90)) or
         ((Lead = $F4) and (Second > $8F)) then
        Exit;
      Inc(I, 4);
    end
    else
      Exit;
  end;

  Result := True;
end;

function SameBytes(Left, Right: PByte; Count: SizeInt): Boolean;
var
  I: SizeInt;
begin
  Result := False;
  if Count < 0 then
    Exit;
  if Count = 0 then
  begin
    Result := True;
    Exit;
  end;
  if (Left = nil) or (Right = nil) then
    Exit;

  for I := 0 to Count - 1 do
    if Left[I] <> Right[I] then
      Exit;
  Result := True;
end;

function Koi8UData(const Value: TKoi8UString): PByte;
begin
  if Length(Value) = 0 then
    Result := nil
  else
    Result := PByte(@Value[1]);
end;

function Utf8Data(const Value: UTF8String): PByte;
begin
  if Length(Value) = 0 then
    Result := nil
  else
    Result := PByte(@Value[1]);
end;

function Koi8UToWireUtf8(Source: PByte; SourceLength: SizeInt;
  var Dest: RawByteString): TKoi8UProtoStatus;
var
  KoiText, RoundTrip: TKoi8UString;
  WireText: UTF8String;
  Temporary: RawByteString;
begin
  Result := kupsInvalidArgument;
  if (SourceLength < 0) or ((Source = nil) and (SourceLength <> 0)) then
    Exit;

  SetLength(KoiText, SourceLength);
  if SourceLength > 0 then
    Move(Source^, KoiText[1], SourceLength);

  { The typed assignment delegates KOI8-U decoding and UTF-8 encoding to FPC. }
  WireText := KoiText;
  if not IsValidUtf8(Utf8Data(WireText), Length(WireText)) then
  begin
    Result := kupsNotRepresentable;
    Exit;
  end;

  { Prove that the FPC conversion preserved every source byte. }
  RoundTrip := WireText;
  if (Length(RoundTrip) <> SourceLength) or
     not SameBytes(Koi8UData(KoiText), Koi8UData(RoundTrip), SourceLength) then
  begin
    Result := kupsNotRepresentable;
    Exit;
  end;

  Temporary := WireText;
  SetCodePage(Temporary, CP_NONE, False);
  Dest := Temporary;
  Result := kupsOk;
end;

function WireUtf8ToKoi8U(Source: PByte; SourceLength: SizeInt;
  var Dest: RawByteString): TKoi8UProtoStatus;
var
  WireText, VerifiedWire: UTF8String;
  KoiText: TKoi8UString;
  Temporary: RawByteString;
begin
  Result := kupsInvalidArgument;
  if (SourceLength < 0) or ((Source = nil) and (SourceLength <> 0)) then
    Exit;

  if not IsValidUtf8(Source, SourceLength) then
  begin
    Result := kupsInvalidUtf8;
    Exit;
  end;

  SetLength(WireText, SourceLength);
  if SourceLength > 0 then
    Move(Source^, WireText[1], SourceLength);

  { The typed assignment delegates UTF-8 decoding and KOI8-U encoding to FPC. }
  KoiText := WireText;

  { Unrepresentable scalars are commonly replaced by a default byte. A
    round-trip comparison detects that loss and rejects the whole operation. }
  VerifiedWire := KoiText;
  if (Length(VerifiedWire) <> SourceLength) or
     not SameBytes(Utf8Data(WireText), Utf8Data(VerifiedWire), SourceLength) then
  begin
    Result := kupsNotRepresentable;
    Exit;
  end;

  Temporary := KoiText;
  SetCodePage(Temporary, CP_NONE, False);
  Dest := Temporary;
  Result := kupsOk;
end;

end.
