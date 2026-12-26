{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Конкатенація двох рядкових літералів у режимі довгих рядків (H+): це
  AnsiString, як у FPC, а не вказівник на PChar-літерал. Доти
  `S := 'ab' + 'cd'` для string чи ShortString відмовляв ceTypeMismatch,
  хоч `S := A + B` працював. }
program kernel_ansi_literal_concat;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

var
  S: string;
  T: ShortString;
begin
  S := 'ab' + 'cd';
  if S <> 'abcd' then Halt(1);
  if Length(S) <> 4 then Halt(2);
  if ('a' + 'b') <> 'ab' then Halt(3);
  if not (('a' + 'b') = 'ab') then Halt(4);
  if not (('a' + 'b') > 'aa') then Halt(5);
  T := 'a' + 'b';
  if T <> 'ab' then Halt(6);
  T := 'ab' + 'cd';
  if T <> 'abcd' then Halt(7);
  if Length('a' + 'b') <> 2 then Halt(8);
  S := 'x' + 'y' + 'z';
  if S <> 'xyz' then Halt(9);
  S := 'ab' + 'cd' + 'ef';
  if S <> 'abcdef' then Halt(10);
end.
