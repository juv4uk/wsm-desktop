{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Динамічні масиви у чистому FPC mode: SetLength, Length, High, індексація,
  Copy, присвоєння масиву цілком, var/const-параметри; результат функції
  задається власним ім'ям, без неявного Result. }
program kernel_dynarray;

{$mode fpc}{$CODEPAGE UTF8}

type
  TRect = record
    L, T, R, B: LongInt;
  end;
  TRegion = array of TRect;
  TNums = array of LongInt;

procedure Fill(var N: TNums; Count: LongInt);
var
  I: LongInt;
begin
  SetLength(N, Count);
  for I := 0 to High(N) do
    N[I] := I * 3 + 1;
end;

function Total(const N: TNums): LongInt;
var
  I: LongInt;
begin
  Total := 0;
  for I := 0 to High(N) do
    Total := Total + N[I];
end;

procedure PushRect(var R: TRegion; AL, AT, AR, AB: LongInt);
begin
  SetLength(R, Length(R) + 1);
  R[High(R)].L := AL;
  R[High(R)].T := AT;
  R[High(R)].R := AR;
  R[High(R)].B := AB;
end;

function RegionArea(const R: TRegion): LongInt;
var
  I: LongInt;
begin
  RegionArea := 0;
  for I := 0 to High(R) do
    RegionArea := RegionArea + (R[I].R - R[I].L) * (R[I].B - R[I].T);
end;

var
  A, B: TNums;
  R, S: TRegion;
begin
  Fill(A, 4);
  if Length(A) <> 4 then Halt(1);
  if High(A) <> 3 then Halt(2);
  if A[0] <> 1 then Halt(3);
  if Total(A) <> 1 + 4 + 7 + 10 then Halt(4);
  { Copy з середини }
  B := Copy(A, 1, 2);
  if Length(B) <> 2 then Halt(5);
  if (B[0] <> 4) or (B[1] <> 7) then Halt(6);
  { Copy за межами - порожній }
  B := Copy(A, 9, 2);
  if Length(B) <> 0 then Halt(7);
  { Copy обрізає Count до лишку }
  B := Copy(A, 2, 99);
  if Length(B) <> 2 then Halt(8);
  if B[1] <> 10 then Halt(9);
  { присвоєння масиву цілком }
  B := A;
  if Total(B) <> 22 then Halt(10);
  { запис у елемент через var-параметр }
  SetLength(R, 0);
  PushRect(R, 0, 0, 10, 10);
  PushRect(R, 5, 5, 15, 15);
  if Length(R) <> 2 then Halt(11);
  if RegionArea(R) <> 200 then Halt(12);
  if R[1].R <> 15 then Halt(13);
  S := Copy(R, 0, Length(R));
  if RegionArea(S) <> 200 then Halt(14);
  { SetLength(R, 0) - порожній }
  SetLength(R, 0);
  if Length(R) <> 0 then Halt(15);
  if High(R) <> -1 then Halt(16);
end.
