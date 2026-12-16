{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_core: стійкість диспетчера до невідомих подій.

  Модуль ядра не мав перевірок, хоч через CoreHandle проходять
  усі події системи. Покрито те, що можна довести без малювання:
  невідома подія не валить програму, не створює ушкоджень і не
  змінює кількість вікон.

  Запуск: vy_core_selftest --selftest }

program vy_core_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_wm, vy_cmd, vy_events, vy_region, vy_core, vy_frame, vy_scene;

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

var
  Wm: TWm;
  Reg: TCmdRegistry;
  E: TEvent;
  Damage: TRegion;
  Frame: TFrame;
  Before: LongInt;

begin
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
  WmAdd(Wm, 2, 2, 20, 10, 0, 'Вікно');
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
  Check('відʼємні координати не валять програму', True);

  SetLength(Damage, 0);
  E := MakeKey(-1, -1);
  CoreHandle(Wm, Reg, E, Damage);
  Check('відʼємний код клавіші не валить програму', True);

  WriteLn('== Спільний CoreHandleAt і меню ==');

  BuildShowcase(Wm, Frame);
  RegInit(Reg);
  RegisterStandard(Reg);
  SetLength(Damage, 0);
  E := MakeKey(kF1 + 9, 0);  { F10 — стандартна команда menu }
  CoreHandleAt(Wm, Reg, E, 1000, Damage);
  Check('F10 відкриває меню через timestamp-aware core',
    Wm.MenuSel >= 0);
  Check('подія обробляє той самий менеджер showcase',
    Wm.Count = 3);

  SetLength(Damage, 0);
  E := MakeKey(kEsc, 0);
  CoreHandleAt(Wm, Reg, E, 1010, Damage);
  Check('Esc закриває меню через той самий CoreHandleAt',
    Wm.MenuSel < 0);

  SetLength(Damage, 0);
  E := MakeKey(kSuper, 0);  { чистий Super після modifier-release }
  CoreHandleAt(Wm, Reg, E, 1020, Damage);
  Check('чистий Super відкриває Dock через той самий реєстр',
    Wm.DockOpen);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
