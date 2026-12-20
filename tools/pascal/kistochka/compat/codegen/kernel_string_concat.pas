{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Сталий PChar, зібраний конкатенацією літералів: 'ab' + #10 + 'cd'.
  Пул рядків збирає весь проміжок джерела, тож `+` між частинами не має
  піти в цілу арифметику. Перевіряємо вміст по символах, а не лише те, що
  програма зібралася: саме тут ціла арифметика дала б тихо інший рядок. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_string_concat;

const
  Greeting: PChar = 'ab' + #10 + 'cd';
  Plain: PChar = 'xy';
  Escaped: PChar = 'a' + #$41 + 'b';
  Quoted: PChar = 'it' + '''' + 's';

begin
  { 'ab' + #10 + 'cd' }
  if Greeting[0] <> 'a' then
    Halt(1);
  if Greeting[1] <> 'b' then
    Halt(2);
  if Greeting[2] <> #10 then
    Halt(3);
  if Greeting[3] <> 'c' then
    Halt(4);
  if Greeting[4] <> 'd' then
    Halt(5);
  if Greeting[5] <> #0 then
    Halt(6);

  { Один літерал без конкатенації - не зламано. }
  if Plain[0] <> 'x' then
    Halt(7);
  if Plain[2] <> #0 then
    Halt(8);

  { Шістнадцятковий код символа в конкатенації. }
  if Escaped[0] <> 'a' then
    Halt(9);
  if Escaped[1] <> 'A' then
    Halt(10);
  if Escaped[2] <> 'b' then
    Halt(11);
  if Escaped[3] <> #0 then
    Halt(12);

  { Подвоєна лапка всередині частини. }
  if Quoted[0] <> 'i' then
    Halt(13);
  if Quoted[2] <> '''' then
    Halt(14);
  if Quoted[3] <> 's' then
    Halt(15);
  if Quoted[4] <> #0 then
    Halt(16);

  Halt(41);
end.
