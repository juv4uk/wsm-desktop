{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Доводить, що KOI8-U розпізнається під час виконання на будь-якому FPC.

  Компілятор не має кодової таблиці KOI8-U: ні `{$codepage koi8-u}`, ні
  `AnsiString(21866)` не приймаються (перевірено на 3.2.2 і на закріпленому
  3.3.1: Unknown codepage). Але RTL таблицю МАЄ - модуль cpkoi8_u - і
  SetCodePage прив'язує її до рядка під час виконання.

  Тому перевіряємо саме розпізнавання байтів, а не тип із кодовою сторінкою:
  це те, що реально працює на закріпленому інструментарії. }
program koi8u_source_runtime;

{$mode objfpc}{$H-}

uses SysUtils, cpkoi8_u, fpwidestring;

var
  S: RawByteString;
  W: UnicodeString;
begin
  { «Привіт» у KOI8-U: П=D0, р=D2, и=C9, в=D7, і=A6, т=D4 }
  S := #$F0#$D2#$C9#$D7#$A6#$D4;
  SetCodePage(S, 21866, False);
  W := S;
  if Length(W) <> 6 then Halt(1);
  if Ord(W[1]) <> $041F then Halt(2);
  if Ord(W[5]) <> $0456 then Halt(3);

  { «ґґ»: ґ=BD, Ґ=AD - саме ті байти, де KOI8-U відрізняється від KOI8-R }
  S := #$BD#$AD;
  SetCodePage(S, 21866, False);
  W := S;
  if Length(W) <> 2 then Halt(4);
  if Ord(W[1]) <> $0490 then Halt(5);
  if Ord(W[2]) <> $0491 then Halt(6);

  WriteLn('KOI8U_SOURCE_RUNTIME_PASS');
end.
