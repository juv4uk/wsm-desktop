{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Valid ObjFPC, intentionally outside the first Kistochka subset. }
program excluded_ansistring;

{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H+}

var
  TextValue: AnsiString;

begin
  TextValue := 'This feature is intentionally excluded.';
end.
