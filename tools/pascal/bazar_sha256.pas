{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  bazar_sha256: SHA-256 на чистому FPC (FIPS 180-4), без залежностей.
  Потрібен, щоб назва пакета в /bazar містила хеш його архіву.
}
{$mode fpc}{$modeswitch result}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
unit bazar_sha256;

interface

uses
  Classes;

{ Хеш потоку від поточної позиції до кінця: 64 малі hex-літери. }
function Sha256Stream(S: TStream): AnsiString;
function Sha256String(const T: AnsiString): AnsiString;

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
  { Стан хешування: 8 слів, неповний блок (0..63 байти) і повна довжина в байтах. }
  THasher = record
    H: TState;
    Tail: TBytes64;
    TailLen: LongInt;
    Total: QWord;
  end;

function Ror(X: LongWord; N: LongInt): LongWord;
begin
  Result := (X shr N) or (X shl (32 - N));
end;

procedure Block(var H: TState; const B: TBytes64);
var
  W: array[0..63] of LongWord;
  I: LongInt;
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

{ Читає рівно N байтів, якщо вони є; повертає, скільки прочитано (менше лише в кінці потоку). }
function ReadFull(S: TStream; var Buf; N: LongInt): LongInt;
var
  Got, R: LongInt;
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

procedure HashInit(var S: THasher);
begin
  S.H[0] := $6a09e667; S.H[1] := $bb67ae85; S.H[2] := $3c6ef372; S.H[3] := $a54ff53a;
  S.H[4] := $510e527f; S.H[5] := $9b05688c; S.H[6] := $1f83d9ab; S.H[7] := $5be0cd19;
  S.TailLen := 0;
  S.Total := 0;
end;

{ Догоджує довільні шматки байтів; повний 64-байтовий блок одразу йде в Block. }
procedure HashFeed(var S: THasher; const Data; Len: LongInt);
var
  P: PByte;
  Take: LongInt;
begin
  P := @Data;
  Inc(S.Total, Len);
  while Len > 0 do
  begin
    Take := 64 - S.TailLen;
    if Take > Len then
      Take := Len;
    Move(P^, S.Tail[S.TailLen], Take);
    Inc(S.TailLen, Take);
    Inc(P, Take);
    Dec(Len, Take);
    if S.TailLen = 64 then
    begin
      Block(S.H, S.Tail);
      S.TailLen := 0;
    end;
  end;
end;

function HashDone(var S: THasher): string;
const
  Hex = '0123456789abcdef';
var
  I, J, TailLen: LongInt;
  Bits: QWord;
  B: TBytes64;
  Pad: array[0..127] of Byte;
begin
  { доповнення: байт 0x80, нулі до 56 (mod 64), довжина в бітах big-endian на 8 байтів }
  Move(S.Tail[0], Pad[0], S.TailLen);
  TailLen := S.TailLen;
  Pad[TailLen] := $80;
  Inc(TailLen);
  while (TailLen mod 64) <> 56 do
  begin
    Pad[TailLen] := 0;
    Inc(TailLen);
  end;
  Bits := S.Total * 8;
  for I := 7 downto 0 do
  begin
    Pad[TailLen] := (Bits shr (I * 8)) and $FF;
    Inc(TailLen);
  end;
  I := 0;
  while I < TailLen do
  begin
    Move(Pad[I], B[0], 64);
    Block(S.H, B);
    Inc(I, 64);
  end;
  Result := '';
  for I := 0 to 7 do
    for J := 7 downto 0 do
      Result := Result + Hex[((S.H[I] shr (J * 4)) and $F) + 1];
end;

function Sha256Stream(S: TStream): AnsiString;
var
  Hasher: THasher;
  B: TBytes64;
  N: LongInt;
begin
  HashInit(Hasher);
  repeat
    N := ReadFull(S, B, 64);
    if N > 0 then
      HashFeed(Hasher, B, N);
  until N < 64;
  Result := HashDone(Hasher);
end;

{ Рядок хешується прямо зі своїх байтів: раніше тут був TMemoryStream і
  try/finally, яких FPC mode не має.
  Лічильники — LongInt: у {$mode fpc} Integer 16-бітний, і довжина рядка
  понад 65535 тихо різалася (5 000 000 -> 19 264) — хеш виходив не той. }
function Sha256String(const T: AnsiString): AnsiString;
var
  Hasher: THasher;
  P: PByte;
  Remaining, Chunk: LongInt;
begin
  HashInit(Hasher);
  P := PByte(Pointer(T));
  Remaining := Length(T);
  while Remaining > 0 do
  begin
    Chunk := Remaining;
    if Chunk > 64 then
      Chunk := 64;
    HashFeed(Hasher, P^, Chunk);
    Inc(P, Chunk);
    Dec(Remaining, Chunk);
  end;
  Result := HashDone(Hasher);
end;

end.
