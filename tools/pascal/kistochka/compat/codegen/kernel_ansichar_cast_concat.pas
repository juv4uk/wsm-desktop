{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Приведення до `AnsiChar` як символ-значення в конкатенації рядків:
  `S := S + AnsiChar(Code)`, ланцюг із кількох `AnsiChar(...)` і виклик у
  циклі. Парсер дає `AnsiChar(x)` як виклик зі звичайним ідентифікатором у
  першому вузлі (akNamedType буває лише в ключового слова `Char`), тож
  IsCharOperandNode його не бачив, і присвоєння в AnsiString відмовляло
  ceTypeMismatch.

  Стіна: ui/src/vy_fat.pas:333 `AppendUtf8` - `S := S + AnsiChar(Code)` з
  `S: RawByteString`, `Code: LongWord`.

  Що перевіряється:

  - `S := S + AnsiChar(Code)` і `S := S + AnsiChar(...) + AnsiChar(...)` в
    H+ (RawByteString/AnsiString) - як AppendUtf8;
  - `Ord(AnsiChar($E9))` = 233, `AnsiChar` у порівнянні з Char-літералом;
  - байти двобайтового знака `$C3 $A9` ('é') через Ord(S[1])/Ord(S[2]);
  - усе порівнюється з FPC побайтно (stdout і код виходу). }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_ansichar_cast_concat;

procedure AppendUtf8(var S: RawByteString; Code: LongWord);
begin
  if Code < $80 then
    S := S + AnsiChar(Code)
  else if Code < $800 then
    S := S + AnsiChar($C0 or (Code shr 6)) + AnsiChar($80 or (Code and $3F))
  else if Code < $10000 then
    S := S + AnsiChar($E0 or (Code shr 12)) + AnsiChar($80 or ((Code shr 6) and $3F)) +
      AnsiChar($80 or (Code and $3F))
  else
    S := S + AnsiChar($F0 or (Code shr 18)) + AnsiChar($80 or ((Code shr 12) and $3F)) +
      AnsiChar($80 or ((Code shr 6) and $3F)) + AnsiChar($80 or (Code and $3F));
end;

var
  S: RawByteString;
  C: AnsiChar;
  I: LongInt;
begin
  S := 'A';
  AppendUtf8(S, Ord('b'));
  AppendUtf8(S, $E9);
  AppendUtf8(S, $4E2D);
  WriteLn(S);
  WriteLn(Length(S));
  for I := 1 to Length(S) do
    Write(Ord(S[I]), ' ');
  WriteLn;
  C := AnsiChar($E9);
  WriteLn(Ord(C));
  WriteLn(C = #$E9);
  S := '';
  for I := 1 to 3 do
    S := S + AnsiChar(Ord('0') + I);
  WriteLn(S);
end.
