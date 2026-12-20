{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  wsm_sha256: SHA-256 (FIPS 180-4) без жодно╖ залежност╕: н╕ SysUtils, н╕ Classes, н╕
  купи. Придатний для freestanding-ядра й для читача "Комори" (ADR 0044). ╤нкрементальний:
  Init, Update (ск╕льки завгодно раз╕в), Final. Самотест зв╕ря╓ його з bazar_sha256 на
  довжинах навколо меж блока й з в╕домими векторами.
}
{$mode objfpc}{$Q-}{$R-}{$POINTERMATH ON}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
unit wsm_sha256;

interface

type
  TSha256Digest = array[0..31] of Byte;

  TSha256Ctx = record
    H: array[0..7] of LongWord;
    Buf: array[0..63] of Byte;
    Fill: LongWord;
    Total: QWord;
  end;

procedure Sha256Init(var C: TSha256Ctx);
procedure Sha256Update(var C: TSha256Ctx; Data: Pointer; N: PtrUInt);
procedure Sha256Final(var C: TSha256Ctx; out D: TSha256Digest);
{ Одним викликом. }
procedure Sha256Buf(Data: Pointer; N: PtrUInt; out D: TSha256Digest);
function Sha256Equal(const A, B: TSha256Digest): Boolean;

implementation

const
  K: array[0..63] of LongWord = (
    $428a2f98, $71374491, $b5c0fbcf, $e9b5dba5, $3956c25b, $59f111f1, $923f82a4, $ab1c5ed5,
    $d807aa98, $12835b01, $243185be, $550c7dc3, $72be5d74, $80deb1fe, $9bdc06a7, $c19bf174,
    $e49b69c1, $efbe4786, $0fc19dc6, $240ca1cc, $2de92c6f, $4a7484aa, $5cb0a9dc, $76f988da,
    $983e5152, $a831c66d, $b00327c8, $bf597fc7, $c6e00bf3, $d5a79147, $06ca6351, $14292967,
    $27b70a85, $2e1b2138, $4d2c6dfc, $53380d13, $650a7354, $766a0abb, $81c2c92e, $92722c85,
    $a2bfe8a1, $a81a664b, $c24b8b70, $c76c51a3, $d192e819, $d6990624, $f40e3585, $106aa070,
    $19a4c116, $1e376c08, $2748774c, $34b0bcb5, $391c0cb3, $4ed8aa4a, $5b9cca4f, $682e6ff3,
    $748f82ee, $78a5636f, $84c87814, $8cc70208, $90befffa, $a4506ceb, $bef9a3f7, $c67178f2);

function Ror(X: LongWord; N: Integer): LongWord; inline;
begin
  Result := (X shr N) or (X shl (32 - N));
end;

procedure Compress(var H: array of LongWord; B: PByte);
var
  W: array[0..63] of LongWord;
  A, Bb, Cc, D, E, F, G, Hh, T1, T2, S0, S1: LongWord;
  I: Integer;
begin
  for I := 0 to 15 do
    W[I] := (LongWord(B[I * 4]) shl 24) or (LongWord(B[I * 4 + 1]) shl 16) or
      (LongWord(B[I * 4 + 2]) shl 8) or LongWord(B[I * 4 + 3]);
  for I := 16 to 63 do
  begin
    S0 := Ror(W[I - 15], 7) xor Ror(W[I - 15], 18) xor (W[I - 15] shr 3);
    S1 := Ror(W[I - 2], 17) xor Ror(W[I - 2], 19) xor (W[I - 2] shr 10);
    W[I] := W[I - 16] + S0 + W[I - 7] + S1;
  end;
  A := H[0]; Bb := H[1]; Cc := H[2]; D := H[3];
  E := H[4]; F := H[5]; G := H[6]; Hh := H[7];
  for I := 0 to 63 do
  begin
    S1 := Ror(E, 6) xor Ror(E, 11) xor Ror(E, 25);
    T1 := Hh + S1 + ((E and F) xor ((not E) and G)) + K[I] + W[I];
    S0 := Ror(A, 2) xor Ror(A, 13) xor Ror(A, 22);
    T2 := S0 + ((A and Bb) xor (A and Cc) xor (Bb and Cc));
    Hh := G; G := F; F := E; E := D + T1;
    D := Cc; Cc := Bb; Bb := A; A := T1 + T2;
  end;
  H[0] := H[0] + A; H[1] := H[1] + Bb; H[2] := H[2] + Cc; H[3] := H[3] + D;
  H[4] := H[4] + E; H[5] := H[5] + F; H[6] := H[6] + G; H[7] := H[7] + Hh;
end;

procedure Sha256Init(var C: TSha256Ctx);
begin
  C.H[0] := $6a09e667; C.H[1] := $bb67ae85; C.H[2] := $3c6ef372; C.H[3] := $a54ff53a;
  C.H[4] := $510e527f; C.H[5] := $9b05688c; C.H[6] := $1f83d9ab; C.H[7] := $5be0cd19;
  C.Fill := 0;
  C.Total := 0;
end;

procedure Sha256Update(var C: TSha256Ctx; Data: Pointer; N: PtrUInt);
var
  P: PByte;
  Take: PtrUInt;
  I: PtrUInt;
begin
  P := PByte(Data);
  C.Total := C.Total + N;
  if C.Fill > 0 then
  begin
    Take := 64 - C.Fill;
    if Take > N then
      Take := N;
    I := 0;
    while I < Take do
    begin
      C.Buf[C.Fill + I] := P[I];
      Inc(I);
    end;
    C.Fill := C.Fill + Take;
    P := P + Take;
    N := N - Take;
    if C.Fill = 64 then
    begin
      Compress(C.H, @C.Buf[0]);
      C.Fill := 0;
    end;
  end;
  while N >= 64 do
  begin
    Compress(C.H, P);
    P := P + 64;
    N := N - 64;
  end;
  if N > 0 then
  begin
    { Тут C.Fill = 0: часткове накопичення вже скинуте вище. }
    I := 0;
    while I < N do
    begin
      C.Buf[I] := P[I];
      Inc(I);
    end;
    C.Fill := N;
  end;
end;

procedure Sha256Final(var C: TSha256Ctx; out D: TSha256Digest);
var
  Bits: QWord;
  Pad: array[0..71] of Byte;
  PadLen, I: Integer;
begin
  Bits := C.Total * 8;
  for I := 0 to 71 do
    Pad[I] := 0;
  Pad[0] := $80;
  if C.Fill < 56 then
    PadLen := 56 - Integer(C.Fill)
  else
    PadLen := 120 - Integer(C.Fill);
  for I := 0 to 7 do
    Pad[PadLen + I] := Byte(Bits shr (56 - 8 * I));
  Sha256Update(C, @Pad[0], PadLen + 8);
  for I := 0 to 7 do
  begin
    D[I * 4] := Byte(C.H[I] shr 24);
    D[I * 4 + 1] := Byte(C.H[I] shr 16);
    D[I * 4 + 2] := Byte(C.H[I] shr 8);
    D[I * 4 + 3] := Byte(C.H[I]);
  end;
end;

procedure Sha256Buf(Data: Pointer; N: PtrUInt; out D: TSha256Digest);
var
  C: TSha256Ctx;
begin
  Sha256Init(C);
  Sha256Update(C, Data, N);
  Sha256Final(C, D);
end;

function Sha256Equal(const A, B: TSha256Digest): Boolean;
var
  I: Integer;
  Diff: Byte;
begin
  Diff := 0;
  for I := 0 to 31 do
    Diff := Diff or (A[I] xor B[I]);
  Result := Diff = 0;
end;

end.
