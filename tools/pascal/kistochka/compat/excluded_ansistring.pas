{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Valid ObjFPC, intentionally outside the first Kistochka subset. }
program excluded_ansistring;

{$mode fpc}{$CODEPAGE UTF8}{$H+}

var
  TextValue: AnsiString;

begin
  TextValue := 'This feature is intentionally excluded.';
end.
