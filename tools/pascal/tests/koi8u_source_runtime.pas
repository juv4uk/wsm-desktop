{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program koi8u_source_runtime;
{$mode objfpc}{$H-}

uses SysUtils, cpkoi8_u, fpwidestring;
{ Кодова стор╕нка ставиться м╕ткою в рантайм╕, а не параметром типу:
  FPC 3.2.2 не зна╓ 21866 на етап╕ комп╕ляц╕╖ (Unknown codepage), а
  перев╕ря╓мо ми саме те, що байти джерела вже KOI8-U ╕ що ╖х чита╓
  штатний менеджер перетворень. М╕тка не перекодову╓ байти. }
type TKoi8U = RawByteString;
var S: TKoi8U; W: UnicodeString;
begin
  S := 'Прив╕т';
  SetCodePage(S, 21866, False);
  if StringCodePage(S) <> 21866 then Halt(1);
  if Length(S) <> 6 then Halt(2);
  W := S;
  if Length(W) <> 6 then Halt(3);
  if Ord(W[1]) <> $041F then Halt(4);
  if Ord(W[5]) <> $0456 then Halt(5);
  S := '╫╜';
  SetCodePage(S, 21866, False);
  W := S;
  if Length(W) <> 2 then Halt(6);
  if Ord(W[1]) <> $0490 then Halt(7);
  if Ord(W[2]) <> $0491 then Halt(8);
  WriteLn('KOI8U_SOURCE_RUNTIME_PASS');
end.
