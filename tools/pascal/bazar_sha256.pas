{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{
  bazar_sha256: SHA-256 на чистому FPC (FIPS 180-4), без залежностей.
  Потр╕бен, щоб назва пакета в /bazar м╕стила хеш його арх╕ву.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
unit bazar_sha256;

interface

uses
  Classes;

{ Хеш потоку в╕д поточно╖ позиц╕╖ до к╕нця: 64 мал╕ hex-л╕тери. }
function Sha256Stream(S: TStream): string;
function Sha256String(const T: string): string;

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

type
  TState = array[0..7] of LongWord;
  TBytes64 = array[0..63] of Byte;

function Ror(X: LongWord; N: Integer): LongWord;
begin
  Result := (X shr N) or (X shl (32 - N));
end;

procedure Block(var H: TState; const B: TBytes64);
var
  W: array[0..63] of LongWord;
  I: Integer;
  A, Bb, C, D, E, F, G, Hh, S0, S1, T1, T2: LongWord;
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
  A := H[0]; Bb := H[1]; C := H[2]; D := H[3]; E := H[4]; F := H[5]; G := H[6]; Hh := H[7];
  for I := 0 to 63 do
  begin
    S1 := Ror(E, 6) xor Ror(E, 11) xor Ror(E, 25);
    T1 := Hh + S1 + ((E and F) xor ((not E) and G)) + K[I] + W[I];
    S0 := Ror(A, 2) xor Ror(A, 13) xor Ror(A, 22);
    T2 := S0 + ((A and Bb) xor (A and C) xor (Bb and C));
    Hh := G; G := F; F := E; E := D + T1; D := C; C := Bb; Bb := A; A := T1 + T2;
  end;
  H[0] := H[0] + A; H[1] := H[1] + Bb; H[2] := H[2] + C; H[3] := H[3] + D;
  H[4] := H[4] + E; H[5] := H[5] + F; H[6] := H[6] + G; H[7] := H[7] + Hh;
end;

{ Чита╓ р╕вно N байт╕в, якщо вони ╓; поверта╓, ск╕льки прочитано (менше лише в к╕нц╕ потоку). }
function ReadFull(S: TStream; var Buf; N: Integer): Integer;
var
  Got, R: Integer;
  P: PByte;
begin
  Got := 0;
  P := @Buf;
  while Got < N do
  begin
    R := S.Read(P[Got], N - Got);
    if R <= 0 then
      Break;
    Inc(Got, R);
  end;
  Result := Got;
end;

function Sha256Stream(S: TStream): string;
const
  Hex = '0123456789abcdef';
var
  H: TState;
  B: TBytes64;
  Tail: array[0..127] of Byte;
  N, I, J, TailLen: Integer;
  Total, Bits: QWord;
begin
  H[0] := $6a09e667; H[1] := $bb67ae85; H[2] := $3c6ef372; H[3] := $a54ff53a;
  H[4] := $510e527f; H[5] := $9b05688c; H[6] := $1f83d9ab; H[7] := $5be0cd19;
  Total := 0;
  repeat
    N := ReadFull(S, B, 64);
    Inc(Total, N);
    if N = 64 then
      Block(H, B)
    else
      Break;
  until False;
  { доповнення: байт 0x80, нул╕ до 56 (mod 64), довжина в б╕тах big-endian на 8 байт╕в }
  Move(B, Tail[0], N);
  TailLen := N;
  Tail[TailLen] := $80;
  Inc(TailLen);
  while (TailLen mod 64) <> 56 do
  begin
    Tail[TailLen] := 0;
    Inc(TailLen);
  end;
  Bits := Total * 8;
  for I := 7 downto 0 do
  begin
    Tail[TailLen] := (Bits shr (I * 8)) and $FF;
    Inc(TailLen);
  end;
  I := 0;
  while I < TailLen do
  begin
    Move(Tail[I], B[0], 64);
    Block(H, B);
    Inc(I, 64);
  end;
  Result := '';
  for I := 0 to 7 do
    for J := 7 downto 0 do
      Result := Result + Hex[((H[I] shr (J * 4)) and $F) + 1];
end;

function Sha256String(const T: string): string;
var
  M: TMemoryStream;
begin
  M := TMemoryStream.Create;
  try
    if Length(T) > 0 then
      M.WriteBuffer(T[1], Length(T));
    M.Position := 0;
    Result := Sha256Stream(M);
  finally
    M.Free;
  end;
end;

end.
