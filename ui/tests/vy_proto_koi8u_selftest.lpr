{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Runtime tests for the explicit KOI8-U <-> UTF-8 surface protocol boundary.
  This test exercises FPC's cpkoi8_u + fpwidestring conversion path; it does
  not compare UTF-8 source bytes directly with KOI8-U bytes.
}
program vy_proto_koi8u_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  SysUtils,
  fpwidestring,
  cpkoi8_u,
  vy_proto_koi8u;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name);
  end;
end;

procedure SetKeep(var Value: RawByteString);
begin
  Value := 'KEEP';
  SetCodePage(Value, CP_NONE, False);
end;

function IsKeep(const Value: RawByteString): Boolean;
begin
  Result := (Length(Value) = 4) and
    (Ord(Value[1]) = Ord('K')) and
    (Ord(Value[2]) = Ord('E')) and
    (Ord(Value[3]) = Ord('E')) and
    (Ord(Value[4]) = Ord('P'));
end;

procedure CheckForwardVector(const Name: string; SourceByte,
  ExpectedFirst, ExpectedSecond: Byte; ExpectedLength: LongInt);
var
  Source: Byte;
  Wire: RawByteString;
  Ok: Boolean;
begin
  Source := SourceByte;
  Wire := '';
  Ok := Koi8UToWireUtf8(@Source, 1, Wire) = kupsOk;
  if Ok then
  begin
    Ok := Length(Wire) = ExpectedLength;
    if Ok and (ExpectedLength > 0) then
      Ok := Ord(Wire[1]) = ExpectedFirst;
    if Ok and (ExpectedLength > 1) then
      Ok := Ord(Wire[2]) = ExpectedSecond;
    if Ok then
      Ok := StringCodePage(Wire) = CP_NONE;
  end;
  Check(Name, Ok);
end;

procedure CheckReverseVector(const Name: string; First, Second: Byte;
  SourceLength: LongInt; ExpectedByte: Byte);
var
  Source: array[0..1] of Byte;
  KoiText: RawByteString;
  Ok: Boolean;
begin
  Source[0] := First;
  Source[1] := Second;
  SetKeep(KoiText);
  if WireUtf8ToKoi8U(@Source[0], SourceLength, KoiText) <> kupsOk then
    Ok := False
  else
    Ok := (Length(KoiText) = 1) and (Ord(KoiText[1]) = ExpectedByte) and
      (StringCodePage(KoiText) = CP_NONE);
  Check(Name, Ok);
end;

procedure CheckInvalidUtf8(const Name: string; const Source: array of Byte);
var
  Dest: RawByteString;
  Status: TKoi8UProtoStatus;
begin
  SetKeep(Dest);
  Status := WireUtf8ToKoi8U(@Source[0], Length(Source), Dest);
  Check(Name + ': '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF' '#$D1#$CB' '#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' UTF-8',
    Status = kupsInvalidUtf8);
  Check(Name + ': '#$D0#$D2#$C9#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C5#$CE#$C5'', IsKeep(Dest));
end;

procedure CheckNotRepresentable(const Name: string;
  const Source: array of Byte);
var
  Dest: RawByteString;
  Status: TKoi8UProtoStatus;
begin
  SetKeep(Dest);
  Status := WireUtf8ToKoi8U(@Source[0], Length(Source), Dest);
  Check(Name + ': '#$CF#$CB#$D2#$C5#$CD#$C1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C1' KOI8-U',
    Status = kupsNotRepresentable);
  Check(Name + ': '#$D0#$D2#$C9#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C5#$CE#$C5'', IsKeep(Dest));
end;

procedure TestAllBytes;
var
  Source: array[0..255] of Byte;
  Wire, Restored: RawByteString;
  I: LongInt;
  Ok, Same: Boolean;
begin
  for I := 0 to 255 do
    Source[I] := I;

  Wire := '';
  Ok := Koi8UToWireUtf8(@Source[0], Length(Source), Wire) = kupsOk;
  Check(#$D5#$D3#$A6' 256 '#$DA#$CE#$C1#$DE#$C5#$CE#$D8' KOI8-U '#$D0#$C5#$D2#$C5#$D4#$D7#$CF#$D2#$C0#$C0#$D4#$D8#$D3#$D1' '#$D5' UTF-8', Ok);
  if not Ok then
    Exit;

  Check('wire-'#$C2#$D5#$C6#$C5#$D2' '#$CE#$C5' '#$CD#$C1#$A4' '#$D0#$D2#$C9#$C8#$CF#$D7#$C1#$CE#$CF#$A7' codepage metadata',
    StringCodePage(Wire) = CP_NONE);

  Restored := '';
  Ok := WireUtf8ToKoi8U(PByte(@Wire[1]), Length(Wire), Restored) = kupsOk;
  Check(#$D0#$CF#$D7#$CE#$C9#$CA' UTF-8 '#$D0#$CF#$D4#$A6#$CB' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF' KOI8-U '#$DE#$C5#$D2#$C5#$DA' FPC RTL', Ok);
  if Ok then
  begin
    Check(#$C4#$CF#$D7#$D6#$C9#$CE#$C1' '#$D7#$A6#$C4#$CE#$CF#$D7#$CC#$C5#$CE#$CF#$C7#$CF' KOI8-U '#$C4#$CF#$D2#$A6#$D7#$CE#$C0#$A4' 256',
      Length(Restored) = Length(Source));
    Same := Length(Restored) = Length(Source);
    if Same then
      for I := 0 to 255 do
        if Ord(Restored[I + 1]) <> Source[I] then
          Same := False;
    Check(#$D7#$A6#$C4#$CE#$CF#$D7#$CC#$C5#$CE#$A6' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$D7#$D3#$A6#$C8' 256 '#$C2#$C1#$CA#$D4#$A6#$D7' '#$DA#$C2#$A6#$C7#$C1#$C0#$D4#$D8#$D3#$D1' '#$DA' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF#$CD'',
      Same);
    if Length(Restored) > 0 then
      Check(#$C2#$C1#$CA#$D4' NUL '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$D3#$C5#$D2#$C5#$C4#$C9#$CE#$A6' '#$D0#$CF#$D7#$CE#$CF#$C7#$CF' '#$CE#$C1#$C2#$CF#$D2#$D5'',
        Ord(Restored[1]) = 0)
    else
      Check(#$C2#$C1#$CA#$D4' NUL '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$D3#$C5#$D2#$C5#$C4#$C9#$CE#$A6' '#$D0#$CF#$D7#$CE#$CF#$C7#$CF' '#$CE#$C1#$C2#$CF#$D2#$D5'', False);
    Check(#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' KOI8-U '#$D4#$C1#$CB#$CF#$D6' '#$CD#$C1#$A4' '#$D1#$D7#$CE#$D5' RawByteString '#$CD#$C5#$D6#$D5'',
      StringCodePage(Restored) = CP_NONE);
  end;
end;

procedure TestEmbeddedNul;
var
  Source: array[0..2] of Byte;
  Wire, Restored: RawByteString;
  Ok: Boolean;
begin
  Source[0] := $A4;
  Source[1] := 0;
  Source[2] := $B4;
  Wire := '';
  Ok := Koi8UToWireUtf8(@Source[0], Length(Source), Wire) = kupsOk;
  Check(#$C2#$C1#$CA#$D4' NUL '#$D5#$D3#$C5#$D2#$C5#$C4#$C9#$CE#$A6' KOI8-U '#$DA#$D2#$A6#$DA#$D5' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', Ok);
  if not Ok then
    Exit;

  Restored := '';
  Ok := WireUtf8ToKoi8U(PByte(@Wire[1]), Length(Wire), Restored) = kupsOk;
  if Ok then
  begin
    Ok := Length(Restored) = Length(Source);
    if Ok then
      Ok := (Ord(Restored[1]) = $A4) and (Ord(Restored[2]) = 0) and
        (Ord(Restored[3]) = $B4);
  end;
  Check(#$D7#$CE#$D5#$D4#$D2#$A6#$DB#$CE#$A6#$CA' NUL '#$CE#$C5' '#$CF#$C2#$D2#$A6#$DA#$C1#$A4' UTF-8 wire '#$C1#$C2#$CF' KOI8-U '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4'', Ok);
end;

procedure TestAscii;
var
  Source: array[0..127] of Byte;
  Wire: RawByteString;
  I: LongInt;
  Ok: Boolean;
begin
  for I := 0 to 127 do
    Source[I] := I;
  Wire := '';
  Ok := Koi8UToWireUtf8(@Source[0], Length(Source), Wire) = kupsOk;
  if Ok then
  begin
    Ok := Length(Wire) = 128;
    for I := 0 to 127 do
      if Ord(Wire[I + 1]) <> I then
        Ok := False;
  end;
  Check(#$CE#$C9#$D6#$CE#$D1' '#$D0#$CF#$CC#$CF#$D7#$C9#$CE#$C1' KOI8-U '#$D0#$D2#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$D1#$CB' ASCII identity', Ok);
end;

procedure TestUkrainianVectors;
begin
  { RFC 2319 Ukrainian letters, expected UTF-8 encodings of their Unicode
    scalar values. The values come from the standard FPC KOI8-U mapping. }
  CheckForwardVector('KOI8-U A4 -> '#$A4'', $A4, $D1, $94, 2);
  CheckForwardVector('KOI8-U A6 -> '#$A6'', $A6, $D1, $96, 2);
  CheckForwardVector('KOI8-U A7 -> '#$A7'', $A7, $D1, $97, 2);
  CheckForwardVector('KOI8-U AD -> '#$AD'', $AD, $D2, $91, 2);
  CheckForwardVector('KOI8-U B4 -> '#$B4'', $B4, $D0, $84, 2);
  CheckForwardVector('KOI8-U B6 -> '#$B6'', $B6, $D0, $86, 2);
  CheckForwardVector('KOI8-U B7 -> '#$B7'', $B7, $D0, $87, 2);
  CheckForwardVector('KOI8-U BD -> '#$BD'', $BD, $D2, $90, 2);

  CheckReverseVector('UTF-8 '#$A4' -> KOI8-U A4', $D1, $94, 2, $A4);
  CheckReverseVector('UTF-8 '#$A6' -> KOI8-U A6', $D1, $96, 2, $A6);
  CheckReverseVector('UTF-8 '#$A7' -> KOI8-U A7', $D1, $97, 2, $A7);
  CheckReverseVector('UTF-8 '#$AD' -> KOI8-U AD', $D2, $91, 2, $AD);
  CheckReverseVector('UTF-8 '#$B4' -> KOI8-U B4', $D0, $84, 2, $B4);
  CheckReverseVector('UTF-8 '#$B6' -> KOI8-U B6', $D0, $86, 2, $B6);
  CheckReverseVector('UTF-8 '#$B7' -> KOI8-U B7', $D0, $87, 2, $B7);
  CheckReverseVector('UTF-8 '#$BD' -> KOI8-U BD', $D2, $90, 2, $BD);
end;

procedure TestInvalidUtf8;
begin
  CheckInvalidUtf8('overlong 2-byte', [$C0, $AF]);
  CheckInvalidUtf8('orphan continuation', [$80]);
  CheckInvalidUtf8('bad continuation', [$E2, $28, $A1]);
  CheckInvalidUtf8('truncated 3-byte', [$E2, $82]);
  CheckInvalidUtf8('surrogate U+D800', [$ED, $A0, $80]);
  CheckInvalidUtf8('overlong 3-byte', [$E0, $80, $80]);
  CheckInvalidUtf8('overlong 4-byte', [$F0, $80, $80, $80]);
  CheckInvalidUtf8('truncated 4-byte', [$F0, $9F, $98]);
  CheckInvalidUtf8('above U+10FFFF', [$F4, $90, $80, $80]);
  CheckInvalidUtf8('lead byte beyond F4', [$F5, $80, $80, $80]);
end;

procedure TestNotRepresentable;
begin
  CheckNotRepresentable(#$A4#$D7#$D2#$CF' U+20AC', [$E2, $82, $AC]);
  CheckNotRepresentable(#$D5#$D3#$CD#$A6#$DB#$CB#$C1' U+1F600', [$F0, $9F, $98, $80]);
end;

procedure TestEmptyAndArguments;
var
  Dest: RawByteString;
  Status: TKoi8UProtoStatus;
begin
  SetKeep(Dest);
  Status := Koi8UToWireUtf8(nil, 0, Dest);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' KOI8-U '#$DA#$D2#$A6#$DA' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', Status = kupsOk);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' UTF-8 '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$CD#$C1#$A4' '#$CE#$D5#$CC#$D8#$CF#$D7#$D5' '#$C4#$CF#$D7#$D6#$C9#$CE#$D5'', Length(Dest) = 0);

  SetKeep(Dest);
  Status := WireUtf8ToKoi8U(nil, 0, Dest);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' UTF-8 '#$DA#$D2#$A6#$DA' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', Status = kupsOk);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' KOI8-U '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$CD#$C1#$A4' '#$CE#$D5#$CC#$D8#$CF#$D7#$D5' '#$C4#$CF#$D7#$D6#$C9#$CE#$D5'', Length(Dest) = 0);

  SetKeep(Dest);
  Status := Koi8UToWireUtf8(nil, 1, Dest);
  Check('nil '#$DA' '#$CE#$C5#$CE#$D5#$CC#$D8#$CF#$D7#$CF#$C0' '#$C4#$CF#$D7#$D6#$C9#$CE#$CF#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    Status = kupsInvalidArgument);
  Check(#$D0#$CF#$CD#$C9#$CC#$CB#$CF#$D7#$C9#$CA' '#$C1#$D2#$C7#$D5#$CD#$C5#$CE#$D4' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' Dest', IsKeep(Dest));

  Status := Koi8UToWireUtf8(nil, -1, Dest);
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C1' '#$C4#$CF#$D7#$D6#$C9#$CE#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Status = kupsInvalidArgument);
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C1' '#$C4#$CF#$D7#$D6#$C9#$CE#$C1' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' Dest', IsKeep(Dest));

  Status := WireUtf8ToKoi8U(nil, 1, Dest);
  Check('nil UTF-8 '#$DA' '#$CE#$C5#$CE#$D5#$CC#$D8#$CF#$D7#$CF#$C0' '#$C4#$CF#$D7#$D6#$C9#$CE#$CF#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    Status = kupsInvalidArgument);
  Check(#$D0#$CF#$CD#$C9#$CC#$CB#$CF#$D7#$C9#$CA' UTF-8 '#$C1#$D2#$C7#$D5#$CD#$C5#$CE#$D4' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' Dest', IsKeep(Dest));
end;

begin
  WriteLn('vy_proto_koi8u: '#$D3#$C1#$CD#$CF#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1'');
  TestAscii;
  TestUkrainianVectors;
  TestEmbeddedNul;
  TestAllBytes;
  TestInvalidUtf8;
  TestNotRepresentable;
  TestEmptyAndArguments;
  WriteLn;
  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, '; '#$D0#$CF#$CD#$C9#$CC#$CF#$CB': ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_PROTO_KOI8U_SELFTEST_OK');
end.
