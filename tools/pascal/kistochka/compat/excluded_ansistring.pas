{$codepage koi8-u}
{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Valid ObjFPC, intentionally outside the first Kistochka subset. }
program excluded_ansistring;

{$mode objfpc}{$H+}

var
  TextValue: AnsiString;

begin
  TextValue := 'This feature is intentionally excluded.';
end.
