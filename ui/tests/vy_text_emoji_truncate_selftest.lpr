{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$codepage UTF8}
{ UTF-8 helpers are tested with raw byte strings. Runtime labels stay ASCII:
  the test must not need a widestring manager just to report a check. }

program vy_text_emoji_truncate_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}

uses
  SysUtils, vy_text, vy_utf8;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    Inc(Failures);
  end;
end;

function ValidUtf8(const S: RawByteString): Boolean;
var
  P, Cp: LongInt;
begin
  P := 1;
  while P <= Length(S) do
  begin
    Cp := NextUtf8CodePoint(S, P);
    if Cp = $FFFD then Exit(False);
  end;
  Result := True;
end;

var
  Grin, Party, Mixed, R: RawByteString;
  N: LongInt;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Usage: vy_text_emoji_truncate_selftest --selftest');
    Halt(2);
  end;

  Grin := #$F0#$9F#$98#$80;
  Party := #$F0#$9F#$8E#$89;

  WriteLn('== UTF-8 truncation boundaries ==');

  R := Utf8SafeTruncateBytes(Grin, 1);
  Check('truncate one byte returns empty', R = '');

  R := Utf8SafeTruncateBytes(Grin, 2);
  Check('truncate two bytes returns empty', R = '');

  R := Utf8SafeTruncateBytes(Grin, 3);
  Check('truncate three bytes returns empty', R = '');

  R := Utf8SafeTruncateBytes(Grin, 4);
  Check('four bytes preserve one code point', R = Grin);

  R := Utf8SafeTruncateBytes(Grin + Party, 5);
  Check('five bytes preserve only first emoji', R = Grin);

  WriteLn('== Truncated output is always valid UTF-8 ==');

  for N := 0 to 8 do
  begin
    R := Utf8SafeTruncateBytes(Grin + Party, N);
    Check('valid UTF-8 after byte limit ' + IntToStr(N), ValidUtf8(R));
  end;

  WriteLn('== FitTextUtf8 output remains valid ==');

  Mixed := #$D0#$AF + Grin + #$D0#$AF;
  for N := 0 to 20 do
  begin
    R := FitTextUtf8(Mixed, N);
    Check('FitTextUtf8 valid at width ' + IntToStr(N), ValidUtf8(R));
  end;

  WriteLn;
  WriteLn(Format('Checks: %d, failures: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('RESULT: FAIL');
    Halt(1);
  end;
  WriteLn('RESULT: OK');
end.
