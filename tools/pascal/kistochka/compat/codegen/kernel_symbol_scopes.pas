{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
program kernel_symbol_scopes;

var
  Value: LongInt;

function Parameter(value: LongInt): LongInt;
begin
  Parameter := VALUE;
end;

function Local: LongInt;
var
  value: LongInt;
begin
  value := 29;
  Local := VaLuE;
end;

function Nested: LongInt;
var
  Value: LongInt;

  function CaptureOuter: LongInt;
  begin
    CaptureOuter := vAlUe;
  end;

  function Inner: LongInt;
  var
    value: LongInt;

    function Deep: LongInt;
    var
      VALUE: LongInt;
    begin
      VALUE := 53;
      Deep := value;
    end;

  begin
    value := 43;
    Inner := VALUE + Deep + CaptureOuter;
  end;

begin
  Value := 17;
  Nested := vAlUe + Inner;
end;

begin
  Value := 7;
  if Parameter(11) <> 11 then Halt(1);
  if Local <> 29 then Halt(2);
  if Nested <> 130 then Halt(3);
  if Value <> 7 then Halt(4);
  Halt(40);
end.
