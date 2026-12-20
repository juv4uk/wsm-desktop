{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Compile-only probe: the standard KOI8-U mapping and FPC conversion manager. }
program koi8u_embedded_combined_probe;

{$mode objfpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  fpwidestring, cpkoi8_u;

begin
end.
