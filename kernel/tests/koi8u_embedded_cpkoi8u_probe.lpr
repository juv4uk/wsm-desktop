{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Compile-only probe: the upstream KOI8-U codepage registration unit in K0 RTL. }
program koi8u_embedded_cpkoi8u_probe;

{$mode objfpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  cpkoi8_u;

begin
end.
