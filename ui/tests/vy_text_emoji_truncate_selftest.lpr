{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест обр╕зання рядка з емодз╕.

  Емодз╕ - 4 байти в UTF-8. Обр╕зання мусить рвати рядок лише на меж╕
  символа: ╕накше на екран╕ з''явиться см╕ття з половинки байт╕в.

  Ран╕ше в цьому ж модул╕ знайшли дефект для 2-байтово╖ кирилиц╕ -
  тут перев╕ря╓мо, чи не повторю╓ться в╕н для 4-байтових символ╕в.

  Запуск: vy_text_emoji_truncate_selftest --selftest }

program vy_text_emoji_truncate_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_text;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

{ Чи рядок - повна посл╕довн╕сть UTF-8: жодного об╕рваного символа. }
function ValidUtf8(const S: string): Boolean;
var
  P, Cp: LongInt;
begin
  P := 1;
  while P <= Length(S) do
  begin
    Cp := NextCodePoint(S, P);
    if Cp = $FFFD then Exit(False);
  end;
  Result := True;
end;

var
  Grin, Party, Mixed, R: string;
  N: LongInt;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_text_emoji_truncate_selftest --selftest');
    Halt(2);
  end;

  Grin := #$F0#$9F#$98#$80;    { :) }
  Party := #$F0#$9F#$8E#$89;   { * }

  WriteLn('== Utf8SafeTruncate не рве 4-байтовий символ ==');

  R := Utf8SafeTruncate(Grin, 1);
  Check('обр╕зання на 1 байт да╓ порожн╓', R = '', '[' + R + ']');

  R := Utf8SafeTruncate(Grin, 2);
  Check('обр╕зання на 2 байти да╓ порожн╓', R = '', '[' + R + ']');

  R := Utf8SafeTruncate(Grin, 3);
  Check('обр╕зання на 3 байти да╓ порожн╓', R = '', '[' + R + ']');

  R := Utf8SafeTruncate(Grin, 4);
  Check('обр╕зання на 4 байти збер╕га╓ символ', R = Grin, '[' + R + ']');

  R := Utf8SafeTruncate(Grin + Party, 5);
  Check(':)* на 5 байт да╓ лише :)', R = Grin, '[' + R + ']');

  WriteLn('== Результат завжди вал╕дний UTF-8 ==');

  for N := 0 to 8 do
  begin
    R := Utf8SafeTruncate(Grin + Party, N);
    Check(Format('обр╕зання на %d байт вал╕дне', [N]), ValidUtf8(R), '[' + R + ']');
  end;

  WriteLn('== FitText ╕з емодз╕ ==');

  Mixed := 'Я' + Grin + 'Я';
  for N := 0 to 20 do
  begin
    R := FitText(Mixed, N);
    Check(Format('FitText(%d) вал╕дний', [N]), ValidUtf8(R), '[' + R + ']');
  end;

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
