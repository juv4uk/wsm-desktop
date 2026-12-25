{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `string[<стала>]` поза межею 1..255: FPC відмовляє, Кісточка розбирає
  вираз, але кодогенерація відмовляє — іншої довжини мовчки не бере. }
program refuse_codegen_string_const_over_255;

{$mode fpc}{$CODEPAGE UTF8}

const
  TooLong = 300;

var
  S: string[TooLong];

begin
  S := 'x';
  WriteLn(S);
end.
