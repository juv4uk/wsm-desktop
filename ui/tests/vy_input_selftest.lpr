{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_input: перетворення кодів Linux і стійкість до сміття.

  Модуль вводу не мав перевірок. Тест перевіряє інваріанти, які
  не залежать від конкретної таблиці відповідності: стабільність
  результату, відсутність падінь на екстремальних кодах і те, що
  різні клавіші не зливаються в одну.

  Запуск: vy_input_selftest --selftest }

program vy_input_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_input;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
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
  { Коди Linux, які точно є на будь-якій клавіатурі. }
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
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_input_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Стабільність ==');

  Check('той самий код дає той самий результат',
    LinuxKeyToKey(CodeA) = LinuxKeyToKey(CodeA), '');
  Check('і для Escape теж',
    LinuxKeyToKey(CodeEsc) = LinuxKeyToKey(CodeEsc), '');

  WriteLn('== Сміття на вході ==');

  Check('код 0 не валить програму', LinuxKeyToKey(0) = LinuxKeyToKey(0), '');
  Check('від''ємний код не валить програму',
    LinuxKeyToKey(-1) = LinuxKeyToKey(-1), '');
  Check('великий код не валить програму',
    LinuxKeyToKey(1000000) = LinuxKeyToKey(1000000), '');
  Check('модифікатор для 0 не валить програму',
    LinuxModifier(0) = LinuxModifier(0), '');
  Check('модифікатор для -1 не валить програму',
    LinuxModifier(-1) = LinuxModifier(-1), '');

  WriteLn('== Різні клавіші не зливаються ==');

  Seen[0] := LinuxKeyToKey(CodeEsc);
  Seen[1] := LinuxKeyToKey(CodeA);
  Seen[2] := LinuxKeyToKey(CodeZ);
  Seen[3] := LinuxKeyToKey(CodeSpace);
  Seen[4] := LinuxKeyToKey(CodeEnter);

  { Перевіряємо попарно: сусідні різні. }
  Same := False;
  for i := 0 to High(Seen) - 1 do
    if Seen[i] = Seen[i + 1] then
      Same := True;
  Check('сусідні коди дають різні клавіші', not Same, '');

  WriteLn('== Модифікатори ==');

  Check('Escape не є модифікатором', LinuxModifier(CodeEsc) = 0,
    Format('%d', [LinuxModifier(CodeEsc)]));
  Check('A не є модифікатором', LinuxModifier(CodeA) = 0,
    Format('%d', [LinuxModifier(CodeA)]));
  Check('лівий Shift (42) є модифікатором', LinuxModifier(42) <> 0,
    Format('%d', [LinuxModifier(42)]));
  Check('лівий Ctrl (29) є модифікатором', LinuxModifier(29) <> 0,
    Format('%d', [LinuxModifier(29)]));
  Check('лівий Alt (56) є модифікатором', LinuxModifier(56) <> 0,
    Format('%d', [LinuxModifier(56)]));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
