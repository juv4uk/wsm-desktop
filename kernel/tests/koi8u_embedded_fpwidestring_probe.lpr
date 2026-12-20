{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Compile-only probe: the upstream Unicode string manager in K0 RTL. }
program koi8u_embedded_fpwidestring_probe;

{$mode objfpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  fpwidestring;

begin
end.
