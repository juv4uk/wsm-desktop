{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест wsm_sha256: в╕дом╕ вектори FIPS 180-4, зб╕г з bazar_sha256 на вс╕х довжинах
  0..300 ╕ навколо меж, ╕нкрементальн╕сть (р╕зн╕ розбиття дають той самий хеш). }
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
program wsm_sha256_selftest;

uses
  SysUtils, Classes, wsm_sha256, bazar_sha256;

var
  Total, Failed: LongInt;

procedure Check(const Name: string; Cond: Boolean);
begin
  Inc(Total);
  if Cond then WriteLn('ok    ', Name)
  else begin WriteLn('FAIL  ', Name); Inc(Failed); end;
end;

function HexOf(const D: TSha256Digest): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to 31 do
    Result := Result + LowerCase(IntToHex(D[I], 2));
end;

function Ref(P: PByte; N: Integer): string;
var
  M: TMemoryStream;
begin
  M := TMemoryStream.Create;
  try
    if N > 0 then M.WriteBuffer(P^, N);
    M.Position := 0;
    Result := Sha256Stream(M);
  finally
    M.Free;
  end;
end;

var
  D, E: TSha256Digest;
  Buf: array[0..4999] of Byte;
  N, I, Cut: Integer;
  Bad: Integer;
  C: TSha256Ctx;
  S: string;
  Lens: array[0..13] of Integer = (55, 56, 57, 63, 64, 65, 119, 120, 127, 128, 129, 1000, 4096, 4999);
begin
  Total := 0; Failed := 0;
  for I := 0 to High(Buf) do
    Buf[I] := Byte((I * 131 + 7) xor (I shr 3));

  Sha256Buf(nil, 0, D);
  Check('SHA-256("")', HexOf(D) = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
  S := 'abc';
  Sha256Buf(@S[1], 3, D);
  Check('SHA-256("abc")', HexOf(D) = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
  S := 'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq';
  Sha256Buf(@S[1], Length(S), D);
  Check('SHA-256(448-bit message)', HexOf(D) = '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1');

  Bad := 0;
  for N := 0 to 300 do
  begin
    Sha256Buf(@Buf[0], N, D);
    if HexOf(D) <> Ref(@Buf[0], N) then Inc(Bad);
  end;
  Check('зб╕г з bazar_sha256 на довжинах 0..300', Bad = 0);

  Bad := 0;
  for I := 0 to High(Lens) do
  begin
    Sha256Buf(@Buf[0], Lens[I], D);
    if HexOf(D) <> Ref(@Buf[0], Lens[I]) then Inc(Bad);
  end;
  Check('зб╕г на межах блока й великих довжинах', Bad = 0);

  Bad := 0;
  for I := 0 to High(Lens) do
  begin
    N := Lens[I];
    for Cut := 0 to N do
    begin
      Sha256Init(C);
      Sha256Update(C, @Buf[0], Cut);
      Sha256Update(C, @Buf[Cut], N - Cut);
      Sha256Final(C, D);
      if HexOf(D) <> Ref(@Buf[0], N) then Inc(Bad);
    end;
  end;
  Check('будь-яке розбиття на два Update да╓ той самий хеш', Bad = 0);

  Sha256Init(C);
  for I := 0 to 999 do
    Sha256Update(C, @Buf[I], 1);
  Sha256Final(C, D);
  Check('побайтов╕ Update (1000 виклик╕в)', HexOf(D) = Ref(@Buf[0], 1000));

  Check('Sha256Equal: р╕вн╕', Sha256Equal(D, D));
  Bad := 0;
  for I := 0 to 31 do
  begin
    Sha256Buf(@Buf[0], 5, D);
    Sha256Buf(@Buf[0], 5, E);
    E[I] := E[I] xor $80;
    if Sha256Equal(D, E) then Inc(Bad);
  end;
  Check('Sha256Equal ловить р╕зницю в кожному з 32 байт╕в', Bad = 0);

  WriteLn;
  WriteLn('Перев╕рок: ', Total, ', провал╕в: ', Failed);
  if Failed <> 0 then Halt(1);
  WriteLn('WSM_SHA256_SELFTEST_OK');
end.
