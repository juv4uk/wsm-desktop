{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
program wsm_edid_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}
{$CODEPAGE UTF8}

uses
  wsm.edid;

var
  Failures: LongInt = 0;
  B: array[0..127] of Byte;

procedure Check(Ok: Boolean; const Name: string);
begin
  if Ok then
    WriteLn('PASS ', Name)
  else
  begin
    WriteLn('FAIL ', Name);
    Inc(Failures);
  end;
end;

procedure Seal;
var
  I: LongInt;
  Sum: LongWord;
begin
  Sum := 0;
  for I := 0 to 126 do
    Inc(Sum, B[I]);
  B[127] := (256 - (Sum and $FF)) and $FF;
end;

procedure Make(W, H: LongWord);
begin
  FillChar(B, SizeOf(B), 0);
  FillChar(B[1], 6, $FF);
  B[54] := $02;
  B[55] := $3A;
  B[56] := W and $FF;
  B[58] := (W shr 4) and $F0;
  B[59] := H and $FF;
  B[61] := (H shr 4) and $F0;
  Seal;
end;

var
  W, H: LongWord;
begin
  Make(1920, 1080);
  Check(EdidNative(@B[0], 128, W, H) and (W = 1920) and (H = 1080), '1920x1080');
  Make(2560, 1440);
  Check(EdidNative(@B[0], 128, W, H) and (W = 2560) and (H = 1440), '2560x1440');
  Check(not EdidNative(@B[0], 127, W, H), 'короткий блок відхилено');
  Check(not EdidNative(nil, 128, W, H), 'порожній вказівник відхилено');
  Inc(B[127]);
  Check(not EdidNative(@B[0], 128, W, H), 'хибна сума відхилена');
  Make(1920, 1080);
  B[1] := 0;
  Seal;
  Check(not EdidNative(@B[0], 128, W, H), 'хибний заголовок відхилено');
  Make(1920, 1080);
  B[54] := 0;
  B[55] := 0;
  Seal;
  Check(not EdidNative(@B[0], 128, W, H) and (W = 0), 'без детального таймінгу не вгадуємо');
  if Failures = 0 then
    WriteLn('RESULT: PASS')
  else
    Halt(1);
end.
