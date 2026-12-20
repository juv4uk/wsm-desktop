{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Compile-only probe: the standard KOI8-U mapping and FPC conversion manager. }
program koi8u_embedded_combined_probe;

{$mode objfpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  fpwidestring, cpkoi8_u;

begin
end.
