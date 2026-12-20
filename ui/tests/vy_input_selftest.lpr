{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_input: перетворення код╕в Linux ╕ ст╕йк╕сть до см╕ття.

  Модуль вводу не мав перев╕рок. Тест перев╕ря╓ ╕нвар╕анти, як╕
  не залежать в╕д конкретно╖ таблиц╕ в╕дпов╕дност╕: стаб╕льн╕сть
  результату, в╕дсутн╕сть пад╕нь на екстремальних кодах ╕ те, що
  р╕зн╕ клав╕ш╕ не зливаються в одну.

  Запуск: vy_input_selftest --selftest }

program vy_input_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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

const
  { Коди Linux, як╕ точно ╓ на будь-як╕й клав╕атур╕. }
  CodeEsc = 1;
  CodeA = 30;
  CodeZ = 44;
  CodeSpace = 57;
  CodeEnter = 28;

var
  i: LongInt;
  Seen: array[0..4] of LongInt;
  Same: Boolean;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_input_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Стаб╕льн╕сть ==');

  Check('той самий код да╓ той самий результат',
    LinuxKeyToKey(CodeA) = LinuxKeyToKey(CodeA));
  Check('╕ для Escape теж',
    LinuxKeyToKey(CodeEsc) = LinuxKeyToKey(CodeEsc));

  WriteLn('== См╕ття на вход╕ ==');

  Check('код 0 не валить програму', LinuxKeyToKey(0) = LinuxKeyToKey(0));
  Check('в╕д''╓мний код не валить програму',
    LinuxKeyToKey(-1) = LinuxKeyToKey(-1));
  Check('великий код не валить програму',
    LinuxKeyToKey(1000000) = LinuxKeyToKey(1000000));
  Check('модиф╕катор для 0 не валить програму',
    LinuxModifier(0) = LinuxModifier(0));
  Check('модиф╕катор для -1 не валить програму',
    LinuxModifier(-1) = LinuxModifier(-1));

  WriteLn('== Р╕зн╕ клав╕ш╕ не зливаються ==');

  Seen[0] := LinuxKeyToKey(CodeEsc);
  Seen[1] := LinuxKeyToKey(CodeA);
  Seen[2] := LinuxKeyToKey(CodeZ);
  Seen[3] := LinuxKeyToKey(CodeSpace);
  Seen[4] := LinuxKeyToKey(CodeEnter);

  { Перев╕ря╓мо попарно: сус╕дн╕ р╕зн╕. }
  Same := False;
  for i := 0 to High(Seen) - 1 do
    if Seen[i] = Seen[i + 1] then
      Same := True;
  Check('сус╕дн╕ коди дають р╕зн╕ клав╕ш╕', not Same);

  WriteLn('== Модиф╕катори ==');

  Check('Escape не ╓ модиф╕катором', LinuxModifier(CodeEsc) = 0,
    Format('%d', [LinuxModifier(CodeEsc)]));
  Check('A не ╓ модиф╕катором', LinuxModifier(CodeA) = 0,
    Format('%d', [LinuxModifier(CodeA)]));
  Check('л╕вий Shift (42) ╓ модиф╕катором', LinuxModifier(42) <> 0,
    Format('%d', [LinuxModifier(42)]));
  Check('л╕вий Ctrl (29) ╓ модиф╕катором', LinuxModifier(29) <> 0,
    Format('%d', [LinuxModifier(29)]));
  Check('л╕вий Alt (56) ╓ модиф╕катором', LinuxModifier(56) <> 0,
    Format('%d', [LinuxModifier(56)]));

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
