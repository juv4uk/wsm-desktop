{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_events: черга подій і розбір назв клавіш.

  Модуль не мав перевірок, хоч через нього проходять усі події.
  Покрито порядок черги, порожнє вилучення, переповнення,
  створення подій і круговий розбір KeyName/ParseKey.

  Запуск: vy_events_selftest --selftest }

program vy_events_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_events;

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
  Q: TEventQueue;
  E, Got: TEvent;
  Clicks: TClickTracker;
  i, Pushed: LongInt;
  Key: LongInt;
  Name: string;
  Ok: Boolean;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_events_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Черга ==');

  QueueInit(Q);
  Check('порожня черга не віддає подію', not QueuePop(Q, Got));

  QueueInit(Q);
  E := MakeKey(65, 0);
  Check('подія приймається', QueuePush(Q, E));
  Check('подія вилучається', QueuePop(Q, Got));
  Check('вилучено ту саму клавішу', Got.Key = 65, Format('%d', [Got.Key]));
  Check('після вилучення черга порожня', not QueuePop(Q, Got));

  WriteLn('== Порядок ==');

  QueueInit(Q);
  for i := 1 to 3 do
    QueuePush(Q, MakeKey(i, 0));
  Ok := True;
  for i := 1 to 3 do
    if QueuePop(Q, Got) then
    begin
      if Got.Key <> i then
        Ok := False;
    end
    else
      Ok := False;
  Check('події виходять у порядку входу', Ok);

  WriteLn('== Переповнення ==');

  QueueInit(Q);
  Pushed := 0;
  for i := 1 to 10000 do
    if QueuePush(Q, MakeKey(i, 0)) then
      Inc(Pushed);
  Check('черга не приймає безкінечно', Pushed < 10000,
    Format('прийнято %d', [Pushed]));
  Check('черга приймає хоч щось', Pushed > 0);
  while QueuePop(Q, Got) do ;

  WriteLn('== Створення подій ==');

  E := MakeKey(65, 1);
  Check('MakeKey ставить клавішу', E.Key = 65);
  Check('MakeKey ставить модифікатор', E.Mods = 1);

  E := MakeMouse(0, 10, 20);
  Check('MakeMouse ставить X', E.X = 10);
  Check('MakeMouse ставить Y', E.Y = 20);

  WriteLn('== Розбір назв клавіш ==');

  Check('порожня назва відхиляється', not ParseKey('', Key));
  Check('сміття відхиляється', not ParseKey('такої-клавіші-нема', Key));

  { Коди клавіш літер це коди малих літер. }
  Name := KeyName(Ord('a'));
  Check('KeyName не порожній для літери', Name <> '');
  Ok := ParseKey(Name, Key);
  Check('KeyName/ParseKey кругові', Ok and (Key = Ord('a')),
    Format('"%s" → %d', [Name, Key]));

  WriteLn('== Подвійний клік за монотонним часом ==');

  MouseApply(1, 1);  { 500 мс; межа включна }
  FillChar(Clicks, SizeOf(Clicks), 0);
  Check('перше натискання лише починає пару',
    not ClickIsDouble(Clicks, 100, 80, 1000));
  Check('друге в межах 500 мс і допуску 4 px є подвійним',
    ClickIsDouble(Clicks, 104, 84, 1500));
  Check('третє натискання не приєднується до вже закритої пари',
    not ClickIsDouble(Clicks, 104, 84, 1510));
  Check('четверте натискання утворює наступну пару',
    ClickIsDouble(Clicks, 104, 84, 1520));

  FillChar(Clicks, SizeOf(Clicks), 0);
  Check('прострочене друге натискання починає нову пару',
    (not ClickIsDouble(Clicks, 10, 10, 2000)) and
    (not ClickIsDouble(Clicks, 10, 10, 2501)));
  FillChar(Clicks, SizeOf(Clicks), 0);
  Check('рух понад просторовий допуск не є подвійним',
    (not ClickIsDouble(Clicks, 10, 10, 3000)) and
    (not ClickIsDouble(Clicks, 15, 10, 3100)));
  FillChar(Clicks, SizeOf(Clicks), 0);
  Check('відкат годинника не створює хибної пари',
    (not ClickIsDouble(Clicks, 10, 10, 4000)) and
    (not ClickIsDouble(Clicks, 10, 10, 3999)));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
