{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Runtime tests for the explicit KOI8-U <-> UTF-8 surface protocol boundary.
  This test exercises FPC's cpkoi8_u + fpwidestring conversion path; it does
  not compare UTF-8 source bytes directly with KOI8-U bytes.
}
program vy_proto_koi8u_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  Check(Name + ': відхилено як некоректний UTF-8',
    Status = kupsInvalidUtf8);
  Check(Name + ': призначення не змінене', IsKeep(Dest));
end;

procedure CheckNotRepresentable(const Name: string;
  const Source: array of Byte);
var
  Dest: RawByteString;
  Status: TKoi8UProtoStatus;
begin
  SetKeep(Dest);
  Status := WireUtf8ToKoi8U(@Source[0], Length(Source), Dest);
  Check(Name + ': окрема відмова KOI8-U',
    Status = kupsNotRepresentable);
  Check(Name + ': призначення не змінене', IsKeep(Dest));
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
  Check('усі 256 значень KOI8-U перетворюються у UTF-8', Ok);
  if not Ok then
    Exit;

  Check('wire-буфер не має прихованої codepage metadata',
    StringCodePage(Wire) = CP_NONE);

  Restored := '';
  Ok := WireUtf8ToKoi8U(PByte(@Wire[1]), Length(Wire), Restored) = kupsOk;
  Check('повний UTF-8 потік повертається до KOI8-U через FPC RTL', Ok);
  if Ok then
  begin
    Check('довжина відновленого KOI8-U дорівнює 256',
      Length(Restored) = Length(Source));
    Same := Length(Restored) = Length(Source);
    if Same then
      for I := 0 to 255 do
        if Ord(Restored[I + 1]) <> Source[I] then
          Same := False;
    Check('відновлені значення всіх 256 байтів збігаються з джерелом',
      Same);
    if Length(Restored) > 0 then
      Check('байт NUL зберігається в середині повного набору',
        Ord(Restored[1]) = 0)
    else
      Check('байт NUL зберігається в середині повного набору', False);
    Check('результат KOI8-U також має явну RawByteString межу',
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
  Check('байт NUL усередині KOI8-U зрізу приймається', Ok);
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
  Check('внутрішній NUL не обрізає UTF-8 wire або KOI8-U результат', Ok);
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
  Check('нижня половина KOI8-U проходить як ASCII identity', Ok);
end;

procedure TestUkrainianVectors;
begin
  { RFC 2319 Ukrainian letters, expected UTF-8 encodings of their Unicode
    scalar values. The values come from the standard FPC KOI8-U mapping. }
  CheckForwardVector('KOI8-U A4 -> є', $A4, $D1, $94, 2);
  CheckForwardVector('KOI8-U A6 -> і', $A6, $D1, $96, 2);
  CheckForwardVector('KOI8-U A7 -> ї', $A7, $D1, $97, 2);
  CheckForwardVector('KOI8-U AD -> ґ', $AD, $D2, $91, 2);
  CheckForwardVector('KOI8-U B4 -> Є', $B4, $D0, $84, 2);
  CheckForwardVector('KOI8-U B6 -> І', $B6, $D0, $86, 2);
  CheckForwardVector('KOI8-U B7 -> ·', $B7, $D0, $87, 2);
  CheckForwardVector('KOI8-U BD -> Ґ', $BD, $D2, $90, 2);

  CheckReverseVector('UTF-8 є -> KOI8-U A4', $D1, $94, 2, $A4);
  CheckReverseVector('UTF-8 і -> KOI8-U A6', $D1, $96, 2, $A6);
  CheckReverseVector('UTF-8 ї -> KOI8-U A7', $D1, $97, 2, $A7);
  CheckReverseVector('UTF-8 ґ -> KOI8-U AD', $D2, $91, 2, $AD);
  CheckReverseVector('UTF-8 Є -> KOI8-U B4', $D0, $84, 2, $B4);
  CheckReverseVector('UTF-8 І -> KOI8-U B6', $D0, $86, 2, $B6);
  CheckReverseVector('UTF-8 · -> KOI8-U B7', $D0, $87, 2, $B7);
  CheckReverseVector('UTF-8 Ґ -> KOI8-U BD', $D2, $90, 2, $BD);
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
  CheckNotRepresentable('євро U+20AC', [$E2, $82, $AC]);
  CheckNotRepresentable('усмішка U+1F600', [$F0, $9F, $98, $80]);
end;

procedure TestEmptyAndArguments;
var
  Dest: RawByteString;
  Status: TKoi8UProtoStatus;
begin
  SetKeep(Dest);
  Status := Koi8UToWireUtf8(nil, 0, Dest);
  Check('порожній KOI8-U зріз приймається', Status = kupsOk);
  Check('порожній UTF-8 результат має нульову довжину', Length(Dest) = 0);

  SetKeep(Dest);
  Status := WireUtf8ToKoi8U(nil, 0, Dest);
  Check('порожній UTF-8 зріз приймається', Status = kupsOk);
  Check('порожній KOI8-U результат має нульову довжину', Length(Dest) = 0);

  SetKeep(Dest);
  Status := Koi8UToWireUtf8(nil, 1, Dest);
  Check('nil з ненульовою довжиною відхиляється',
    Status = kupsInvalidArgument);
  Check('помилковий аргумент не змінює Dest', IsKeep(Dest));

  Status := Koi8UToWireUtf8(nil, -1, Dest);
  Check('від''ємна довжина відхиляється', Status = kupsInvalidArgument);
  Check('від''ємна довжина не змінює Dest', IsKeep(Dest));

  Status := WireUtf8ToKoi8U(nil, 1, Dest);
  Check('nil UTF-8 з ненульовою довжиною відхиляється',
    Status = kupsInvalidArgument);
  Check('помилковий UTF-8 аргумент не змінює Dest', IsKeep(Dest));
end;

begin
  { ÷нутрішній текст - KOI8-U (літерали CP21866); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  WriteLn('vy_proto_koi8u: самоперевірка');
  TestAscii;
  TestUkrainianVectors;
  TestEmbeddedNul;
  TestAllBytes;
  TestInvalidUtf8;
  TestNotRepresentable;
  TestEmptyAndArguments;
  WriteLn;
  WriteLn('Перевірок: ', Checks, '; помилок: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_PROTO_KOI8U_SELFTEST_OK');
end.
