{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program koi8u_source_runtime;
{$mode objfpc}{$H-}

uses SysUtils, cpkoi8_u, fpwidestring;

var S: RawByteString; W: UnicodeString;
begin
  { Explicit KOI8-U bytes; keep this fixture source ASCII-only. }
  SetLength(S, 6);
  S[1] := #$F0; S[2] := #$D2; S[3] := #$C9;
  S[4] := #$D7; S[5] := #$A6; S[6] := #$D4;
  SetCodePage(S, 21866, False);
  if StringCodePage(S) <> 21866 then Halt(1);
  if Length(S) <> 6 then Halt(2);
  W := S;
  if Length(W) <> 6 then Halt(3);
  if Ord(W[1]) <> $041F then Halt(4);
  if Ord(W[5]) <> $0456 then Halt(5);

  SetLength(S, 2);
  S[1] := #$BD; S[2] := #$AD;
  SetCodePage(S, 21866, False);
  W := S;
  if Length(W) <> 2 then Halt(6);
  if Ord(W[1]) <> $0490 then Halt(7);
  if Ord(W[2]) <> $0491 then Halt(8);
  WriteLn('KOI8U_SOURCE_RUNTIME_PASS');
end.
