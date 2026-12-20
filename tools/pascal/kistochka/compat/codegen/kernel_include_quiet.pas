{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Директива включення всередин╕ рядка й коментар╕в - це звичайний текст.
  FPC там включення не шука╓; ран╕ше К╕сточка шукала ╕ падала з кодом 2
  ("не знайдено включення") на кожн╕й так╕й згадц╕. Коди виходу мусять
  зб╕гатися з FPC. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_include_quiet;

var
  Text: PChar;
  Seen: LongInt;
begin
  Text := '{$I nope.inc}';
  if Text[0] <> '{' then Halt(1);
  // {$I nope.inc} у рядковому коментар╕
  (* {$I nope.inc} у з╕рочковому коментар╕ *)
  { {$I nope.inc} у ф╕гурному коментар╕ }
  { Рядок лишився рядком: символи на м╕сц╕, директива не розгорнулась. }
  Seen := 0;
  if Text[0] <> '{' then Seen := Seen + 1;
  if Text[1] <> '$' then Seen := Seen + 1;
  if Text[2] <> 'I' then Seen := Seen + 1;
  if Text[3] <> ' ' then Seen := Seen + 1;
  if Seen <> 0 then Halt(2);
  Halt(77);
end.
