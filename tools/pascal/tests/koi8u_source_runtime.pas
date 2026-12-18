{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program koi8u_source_runtime;
{$mode objfpc}{$H-}
{$codepage koi8-u}
uses SysUtils, cpkoi8_u, fpwidestring;
type TKoi8U = type AnsiString(21866);
var S: TKoi8U; W: UnicodeString;
begin
  S := 'Прив╕т';
  if StringCodePage(S) <> 21866 then Halt(1);
  if Length(S) <> 6 then Halt(2);
  if Ord(S[1]) <> $F0 then Halt(9);
  if Ord(S[2]) <> $D2 then Halt(10);
  if Ord(S[3]) <> $C9 then Halt(11);
  if Ord(S[4]) <> $D7 then Halt(12);
  if Ord(S[5]) <> $A6 then Halt(13);
  if Ord(S[6]) <> $D4 then Halt(14);
  W := S;
  if Length(W) <> 6 then Halt(3);
  if Ord(W[1]) <> $041F then Halt(4);
  if Ord(W[5]) <> $0456 then Halt(5);
  S := '╫╜';
  if (Ord(S[1]) <> $BD) or (Ord(S[2]) <> $AD) then Halt(15);
  W := S;
  if Length(W) <> 2 then Halt(6);
  if Ord(W[1]) <> $0490 then Halt(7);
  if Ord(W[2]) <> $0491 then Halt(8);
  WriteLn('KOI8U_SOURCE_RUNTIME_PASS');
end.
