{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_core: стійкість диспетчера до невідомих подій.

  Модуль ядра не мав перевірок, хоч через CoreHandle проходять
  усі події системи. Покрито те, що можна довести без малювання:
  невідома подія не валить програму, не створює ушкоджень і не
  змінює кількість вікон.

  Запуск: vy_core_selftest --selftest }

program vy_core_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_wm, vy_cmd, vy_events, vy_region, vy_core, vy_wm_core;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string); overload;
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

procedure Check(const Name: string; Ok: Boolean); overload;
begin
  Check(Name, Ok, '');
end;

var
  Wm: TWm;
  Reg: TCmdRegistry;
  E: TEvent;
  Damage: TRegion;
  Before: LongInt;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_core_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Порожній менеджер ==');

  WmInit(Wm, 80, 30);
  RegInit(Reg);
  RegisterStandard(Reg);

  SetLength(Damage, 0);
  E := MakeKey(0, 0);
  E.Kind := -1;
  CoreHandle(Wm, Reg, E, Damage);
  Check('невідома подія не валить програму', True);
  Check('невідома подія не створює ушкоджень', Length(Damage) = 0,
    Format('%d', [Length(Damage)]));
  Check('кількість вікон не змінилась', Wm.Count = 0,
    Format('%d', [Wm.Count]));

  WriteLn('== Подія без вікон ==');

  WmInit(Wm, 80, 30);
  SetLength(Damage, 0);
  E := MakeKey(65, 0);
  CoreHandle(Wm, Reg, E, Damage);
  Check('клавіша без вікон не валить програму', True);
  Check('кількість вікон не змінилась', Wm.Count = 0,
    Format('%d', [Wm.Count]));

  WriteLn('== Подія з вікном ==');

  WmInit(Wm, 80, 30);
  WmAdd(Wm, 2, 2, 20, 10, 0, 'Вікно', 0);
  Before := Wm.Count;
  SetLength(Damage, 0);
  E := MakeMouse(0, 5, 5);
  CoreHandle(Wm, Reg, E, Damage);
  Check('подія миші не валить програму', True);
  Check('кількість вікон не змінилась', Wm.Count = Before,
    Format('%d проти %d', [Wm.Count, Before]));

  WriteLn('== Вироджені події ==');

  WmInit(Wm, 80, 30);
  SetLength(Damage, 0);
  E := MakeMouse(0, -100, -100);
  CoreHandle(Wm, Reg, E, Damage);
  Check('від''ємні координати не валять програму', True);

  SetLength(Damage, 0);
  E := MakeKey(-1, -1);
  CoreHandle(Wm, Reg, E, Damage);
  Check('від''ємний код клавіші не валить програму', True);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
