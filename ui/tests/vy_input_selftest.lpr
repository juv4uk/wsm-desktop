{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_input: переклад кодів клавіш Linux у клавіші системи.

  Перевіряються лише чисті відображення — без /dev/input.

  Запуск: vy_input_selftest --selftest }

program vy_input_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_input;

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

procedure TestDigits;
var
  I: LongInt;
  Ok: Boolean;
begin
  { Коди 2..10 це клавіші '1'..'9', код 11 це '0'. }
  Ok := True;
  for I := 2 to 10 do
    if LinuxKeyToKey(I) <> Ord('1') + I - 2 then
      Ok := False;
  Check('цифри 1..9 на своїх місцях', Ok);
  Check('нуль на коді 11', LinuxKeyToKey(11) = Ord('0'),
    IntToStr(LinuxKeyToKey(11)));
end;

procedure TestRows;
var
  I: LongInt;
  Ok: Boolean;
const
  Row1 = 'qwertyuiop';
  Row2 = 'asdfghjkl';
begin
  Ok := True;
  for I := 16 to 25 do
    if LinuxKeyToKey(I) <> Ord(Row1[I - 15]) then
      Ok := False;
  Check('верхній ряд літер', Ok);

  Ok := True;
  for I := 30 to 38 do
    if LinuxKeyToKey(I) <> Ord(Row2[I - 29]) then
      Ok := False;
  Check('середній ряд літер', Ok);
end;

procedure TestSpecial;
begin
  Check('Esc це 27', LinuxKeyToKey(1) = 27, IntToStr(LinuxKeyToKey(1)));
  Check('Backspace це 8', LinuxKeyToKey(14) = 8, IntToStr(LinuxKeyToKey(14)));
  Check('Tab це 9', LinuxKeyToKey(15) = 9, IntToStr(LinuxKeyToKey(15)));
  Check('Enter це 13', LinuxKeyToKey(28) = 13, IntToStr(LinuxKeyToKey(28)));
  Check('мінус це 300', LinuxKeyToKey(12) = 300, IntToStr(LinuxKeyToKey(12)));
  Check('дорівнює це 301', LinuxKeyToKey(13) = 301, IntToStr(LinuxKeyToKey(13)));
  Check('квадратна дужка це 302', LinuxKeyToKey(26) = 302, IntToStr(LinuxKeyToKey(26)));
  Check('друга дужка це 303', LinuxKeyToKey(27) = 303, IntToStr(LinuxKeyToKey(27)));
  Check('крапка з комою це 304', LinuxKeyToKey(39) = 304, IntToStr(LinuxKeyToKey(39)));
  Check('апостроф це 305', LinuxKeyToKey(40) = 305, IntToStr(LinuxKeyToKey(40)));
  Check('тильда це 306', LinuxKeyToKey(41) = 306, IntToStr(LinuxKeyToKey(41)));
end;

procedure TestUnknown;
begin
  { Невідомий код не має ставати якоюсь клавішею — лише 0. }
  Check('нуль невідомий', LinuxKeyToKey(0) = 0, IntToStr(LinuxKeyToKey(0)));
  Check('великий код невідомий', LinuxKeyToKey(999) = 0, IntToStr(LinuxKeyToKey(999)));
  Check('від''ємний код невідомий', LinuxKeyToKey(-5) = 0, IntToStr(LinuxKeyToKey(-5)));
end;

procedure TestDeterministic;
var
  I: LongInt;
  Ok: Boolean;
begin
  { Те саме відображення мусить давати той самий результат завжди. }
  Ok := True;
  for I := 0 to 120 do
    if LinuxKeyToKey(I) <> LinuxKeyToKey(I) then
      Ok := False;
  Check('відображення детерміноване', Ok);
end;

var
  WantSelftest: Boolean;
  I: Integer;

begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_input_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_input: самотест');
  TestDigits;
  TestRows;
  TestSpecial;
  TestUnknown;
  TestDeterministic;
  WriteLn;
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('Є невдачі');
    Halt(1);
  end;
  WriteLn('усі перевірки пройдено');
  Halt(0);
end.
