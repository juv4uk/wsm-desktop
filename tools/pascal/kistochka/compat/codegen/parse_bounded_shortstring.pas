{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program parse_bounded_shortstring;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

type
  TErrorText = string[95];

var
  ErrorText: TErrorText;
  I: LongInt;

begin
  ErrorText := '';
  for I := 1 to 96 do
    ErrorText := ErrorText + 'x';
  if Length(ErrorText) <> 95 then Halt(1);
end.