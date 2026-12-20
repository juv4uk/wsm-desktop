{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Директива включення всередині рядка й коментарів - це звичайний текст.
  FPC там включення не шукає; раніше Кісточка шукала і падала з кодом 2
  ("не знайдено включення") на кожній такій згадці. Коди виходу мусять
  збігатися з FPC. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_include_quiet;

var
  Text: PChar;
  Seen: LongInt;
begin
  Text := '{$I nope.inc}';
  if Text[0] <> '{' then Halt(1);
  // {$I nope.inc} у рядковому коментарі
  (* {$I nope.inc} у зірочковому коментарі *)
  { {$I nope.inc} у фігурному коментарі }
  { Рядок лишився рядком: символи на місці, директива не розгорнулась. }
  Seen := 0;
  if Text[0] <> '{' then Seen := Seen + 1;
  if Text[1] <> '$' then Seen := Seen + 1;
  if Text[2] <> 'I' then Seen := Seen + 1;
  if Text[3] <> ' ' then Seen := Seen + 1;
  if Seen <> 0 then Halt(2);
  Halt(77);
end.
