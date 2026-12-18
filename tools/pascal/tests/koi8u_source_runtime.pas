{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program koi8u_source_runtime;
{$mode objfpc}{$H-}
{$codepage 21866}
uses SysUtils, cpkoi8_u, fpwidestring;
type TKoi8U = type AnsiString(21866);
var S: TKoi8U; W: UnicodeString;
begin
  S := 'Прив╕т';
  if StringCodePage(S) <> 21866 then Halt(1);
  if Length(S) <> 6 then Halt(2);
  W := S;
  if Length(W) <> 6 then Halt(3);
  if Ord(W[1]) <> $041F then Halt(4);
  if Ord(W[2]) <> $0440 then Halt(5);
  if Ord(W[3]) <> $0438 then Halt(6);
  if Ord(W[4]) <> $0432 then Halt(7);
  if Ord(W[5]) <> $0456 then Halt(8);
  if Ord(W[6]) <> $0442 then Halt(9);
  S := '╫╜';
  W := S;
  if Length(S) <> 2 then Halt(10);
  if Length(W) <> 2 then Halt(11);
  if Ord(W[1]) <> $0490 then Halt(12);
  if Ord(W[2]) <> $0491 then Halt(13);
  WriteLn('KOI8U_SOURCE_RUNTIME_PASS');
end.
