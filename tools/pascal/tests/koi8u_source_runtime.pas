{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program koi8u_source_runtime;
{$mode objfpc}{$H-}
{ FPC до 3.3 не ма╓ кодово╖ таблиц╕ KOI8-U: AnsiString(21866) там не ╕сну╓
  (перев╕рено: -FcKOI8-U, -Fc2088, -FcCP21866 - ус╕ Unknown codepage). На
  такому комп╕лятор╕ друку╓мо явний SKIP, а не вда╓мо перев╕рку. }
{ Н╕ закр╕плений 3.3.1, н╕ 3.2.2 таблиц╕ не мають, тому вмика╓ться
  явно: fpc -dKOI8U_CODEPAGE, коли з'явиться комп╕лятор ╕з нею. }
{$IFDEF KOI8U_CODEPAGE}
{$DEFINE KOI8U_CODEPAGE_AVAILABLE}
{$ENDIF}

uses SysUtils, cpkoi8_u, fpwidestring;
{$IFDEF KOI8U_CODEPAGE_AVAILABLE}
type TKoi8U = type AnsiString(21866);
var S: TKoi8U; W: UnicodeString;
{$ENDIF}
begin
{$IFDEF KOI8U_CODEPAGE_AVAILABLE}
  S := 'Прив╕т';
  if StringCodePage(S) <> 21866 then Halt(1);
  if Length(S) <> 6 then Halt(2);
  W := S;
  if Length(W) <> 6 then Halt(3);
  if Ord(W[1]) <> $041F then Halt(4);
  if Ord(W[5]) <> $0456 then Halt(5);
  S := '╫╜';
  W := S;
  if Length(W) <> 2 then Halt(6);
  if Ord(W[1]) <> $0490 then Halt(7);
  if Ord(W[2]) <> $0491 then Halt(8);
  WriteLn('KOI8U_SOURCE_RUNTIME_PASS');
{$ELSE}
  WriteLn('KOI8U_SOURCE_RUNTIME_SKIP: FPC без кодово╖ таблиц╕ KOI8-U');
{$ENDIF}
end.
