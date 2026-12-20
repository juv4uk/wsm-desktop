{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_core: ст╕йк╕сть диспетчера до нев╕домих под╕й.

  Модуль ядра не мав перев╕рок, хоч через CoreHandle проходять
  ус╕ под╕╖ системи. Покрито те, що можна довести без малювання:
  нев╕дома под╕я не валить програму, не створю╓ ушкоджень ╕ не
  зм╕ню╓ к╕льк╕сть в╕кон.

  Запуск: vy_core_selftest --selftest }

program vy_core_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_wm, vy_cmd, vy_events, vy_region, vy_core;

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
  Before: LongInt;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_core_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Порожн╕й менеджер ==');

  WmInit(Wm, 80, 30);
  RegInit(Reg);
  RegisterStandard(Reg);

  SetLength(Damage, 0);
  E := MakeKey(0, 0);
  E.Kind := -1;
  CoreHandle(Wm, Reg, E, Damage);
  Check('нев╕дома под╕я не валить програму', True);
  Check('нев╕дома под╕я не створю╓ ушкоджень', Length(Damage) = 0,
    Format('%d', [Length(Damage)]));
  Check('к╕льк╕сть в╕кон не зм╕нилась', Wm.Count = 0,
    Format('%d', [Wm.Count]));

  WriteLn('== Под╕я без в╕кон ==');

  WmInit(Wm, 80, 30);
  SetLength(Damage, 0);
  E := MakeKey(65, 0);
  CoreHandle(Wm, Reg, E, Damage);
  Check('клав╕ша без в╕кон не валить програму', True);
  Check('к╕льк╕сть в╕кон не зм╕нилась', Wm.Count = 0,
    Format('%d', [Wm.Count]));

  WriteLn('== Под╕я з в╕кном ==');

  WmInit(Wm, 80, 30);
  WmAdd(Wm, 2, 2, 20, 10, 0, 'В╕кно');
  Before := Wm.Count;
  SetLength(Damage, 0);
  E := MakeMouse(0, 5, 5);
  CoreHandle(Wm, Reg, E, Damage);
  Check('под╕я миш╕ не валить програму', True);
  Check('к╕льк╕сть в╕кон не зм╕нилась', Wm.Count = Before,
    Format('%d проти %d', [Wm.Count, Before]));

  WriteLn('== Вироджен╕ под╕╖ ==');

  WmInit(Wm, 80, 30);
  SetLength(Damage, 0);
  E := MakeMouse(0, -100, -100);
  CoreHandle(Wm, Reg, E, Damage);
  Check('в╕д''╓мн╕ координати не валять програму', True);

  SetLength(Damage, 0);
  E := MakeKey(-1, -1);
  CoreHandle(Wm, Reg, E, Damage);
  Check('в╕д''╓мний код клав╕ш╕ не валить програму', True);

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
