{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Compile-only probe: the upstream charset registry unit in K0 RTL. }
program koi8u_embedded_charset_probe;

{$mode objfpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  charset;

begin
end.
