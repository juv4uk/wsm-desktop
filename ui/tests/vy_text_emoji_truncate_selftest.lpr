{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$codepage UTF8}
{ Самотест обрізання рядка з емодзі.

  Емодзі — 4 байти в UTF-8. Обрізання мусить рвати рядок лише на межі
  символа: інакше на екрані зʼявиться сміття з половинки байтів.

  Раніше в цьому ж модулі знайшли дефект для 2-байтової кирилиці —
  тут перевіряємо, чи не повторюється він для 4-байтових символів.

  Запуск: vy_text_emoji_truncate_selftest --selftest }

program vy_text_emoji_truncate_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_text, vy_utf8
{$IFDEF UNIX}
  , cwstring   { менеджер широких рядків: без нього {$codepage UTF8}
                 і перекодування рядків падають ENoWideStringSupport }
{$ENDIF}
  ;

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

{ Чи рядок — повна послідовність UTF-8: жодного обірваного символа. }
function ValidUtf8(const S: string): Boolean;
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
  Grin, Party, Mixed, R: string;
  N: LongInt;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_text_emoji_truncate_selftest --selftest');
    Halt(2);
  end;

  Grin := #$F0#$9F#$98#$80;    { 😀 }
  Party := #$F0#$9F#$8E#$89;   { 🎉 }

  WriteLn('== Utf8SafeTruncate не рве 4-байтовий символ ==');

  R := Utf8SafeTruncate(Grin, 1);
  Check('обрізання на 1 байт дає порожнє', R = '', '[' + R + ']');

  R := Utf8SafeTruncate(Grin, 2);
  Check('обрізання на 2 байти дає порожнє', R = '', '[' + R + ']');

  R := Utf8SafeTruncate(Grin, 3);
  Check('обрізання на 3 байти дає порожнє', R = '', '[' + R + ']');

  R := Utf8SafeTruncate(Grin, 4);
  Check('обрізання на 4 байти зберігає символ', R = Grin, '[' + R + ']');

  R := Utf8SafeTruncate(Grin + Party, 5);
  Check('😀🎉 на 5 байт дає лише 😀', R = Grin, '[' + R + ']');

  WriteLn('== Результат завжди валідний UTF-8 ==');

  for N := 0 to 8 do
  begin
    R := Utf8SafeTruncate(Grin + Party, N);
    Check('UTF-8 valid after truncation at byte ' + IntToStr(N), ValidUtf8(R), '[' + R + ']');
  end;

  WriteLn('== FitText із емодзі ==');

  Mixed := #$D0#$AF + Grin + #$D0#$AF;
  for N := 0 to 20 do
  begin
    R := FitTextUtf8(Mixed, N);
    Check('FitTextUtf8 valid at width ' + IntToStr(N), ValidUtf8(R), '[' + R + ']');
  end;

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
