{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перевірка runtime-мапи KOI8-U (cpkoi8_u) без сирих KOI8-U літералів у джерелі.
  Закріплений у CI FPC 3.3.1 не має CP21866 у таблиці часу компіляції (#2688),
  тому джерело лишається ASCII-піднабором KOI8-U, а байти задаються явно.
  Перекодування, яке тут перевіряється, - саме runtime-мапа cpkoi8_u.
  Сирі KOI8-U літерали в джерелі відстежує #2702. }
program koi8u_source_runtime;
{$mode objfpc}{$H-}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses SysUtils, cpkoi8_u, fpwidestring;
type TKoi8U = type AnsiString(21866);
var S: TKoi8U; W: UnicodeString;
begin
  { Слово ПРИ÷ІТ у KOI8-U: F0 D2 C9 D7 A6 D4 }
  SetLength(S, 6);
  S[1] := #$F0; S[2] := #$D2; S[3] := #$C9;
  S[4] := #$D7; S[5] := #$A6; S[6] := #$D4;
  if StringCodePage(S) <> 21866 then Halt(1);
  if Length(S) <> 6 then Halt(2);
  W := S;
  if Length(W) <> 6 then Halt(3);
  if Ord(W[1]) <> $041F then Halt(4);
  if Ord(W[5]) <> $0456 then Halt(5);
  { Літери Ґґ у KOI8-U: BD AD }
  SetLength(S, 2);
  S[1] := #$BD; S[2] := #$AD;
  W := S;
  if Length(W) <> 2 then Halt(6);
  if Ord(W[1]) <> $0490 then Halt(7);
  if Ord(W[2]) <> $0491 then Halt(8);
  WriteLn('KOI8U_SOURCE_RUNTIME_PASS');
end.
