{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Символьна стала й поле Char як операнди склеювання рядків: FPC їх приймає.
  Вихід - довжина зібраного рядка плюс збіг останнього знака. }
program char_concat;

{$mode fpc}{$H-}{$CODEPAGE UTF8}

const
  Sep = ':';

type
  TStar = record
    Cls: Char;
  end;

var
  S: string;
  Cell: array[0..1] of TStar;
  Code: LongInt;

begin
  Cell[1].Cls := 'M';
  S := 'a';
  S := S + Sep;
  S := S + Cell[1].Cls;
  Code := Length(S);
  if (S[2] = ':') and (S[3] = 'M') then
    Code := Code + 10;
  Halt(Code);
end.
