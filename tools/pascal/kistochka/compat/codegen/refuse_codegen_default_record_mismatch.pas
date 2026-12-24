{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program refuse_codegen_default_record_mismatch;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

type
  TInner = record
    Value: LongInt;
  end;

  TOuter = record
    Value: LongInt;
  end;

var
  Outer: TOuter;

begin
  Outer := Default(TInner);
end.