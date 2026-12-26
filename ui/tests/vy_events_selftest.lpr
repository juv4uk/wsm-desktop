{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_events: черга подій і розбір назв клавіш.

  Модуль не мав перевірок, хоч через нього проходять усі події.
  Покрито порядок черги, порожнє вилучення, переповнення,
  створення подій і круговий розбір KeyName/ParseKey.

  Запуск: vy_events_selftest --selftest }

program vy_events_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_events;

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

var
  Q: TEventQueue;
  E, Got: TEvent;
  i, Pushed: LongInt;
  Key: LongInt;
  Name: string;
  Ok: Boolean;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_events_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Черга ==');

  QueueInit(Q);
  Check('порожня черга не віддає подію', not QueuePop(Q, Got), '');

  QueueInit(Q);
  E := MakeKey(65, 0);
  Check('подія приймається', QueuePush(Q, E), '');
  Check('подія вилучається', QueuePop(Q, Got), '');
  Check('вилучено ту саму клавішу', Got.Key = 65, Format('%d', [Got.Key]));
  Check('після вилучення черга порожня', not QueuePop(Q, Got), '');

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
  Check('події виходять у порядку входу', Ok, '');

  WriteLn('== Переповнення ==');

  QueueInit(Q);
  Pushed := 0;
  for i := 1 to 10000 do
    if QueuePush(Q, MakeKey(i, 0)) then
      Inc(Pushed);
  Check('черга не приймає безкінечно', Pushed < 10000,
    Format('прийнято %d', [Pushed]));
  Check('черга приймає хоч щось', Pushed > 0, '');
  while QueuePop(Q, Got) do ;

  WriteLn('== Створення подій ==');

  E := MakeKey(65, 1);
  Check('MakeKey ставить клавішу', E.Key = 65, '');
  Check('MakeKey ставить модифікатор', E.Mods = 1, '');

  E := MakeMouse(0, 10, 20);
  Check('MakeMouse ставить X', E.X = 10, '');
  Check('MakeMouse ставить Y', E.Y = 20, '');

  WriteLn('== Автоповтор ==');

  Check('літера повторюється', KeyRepeats(Ord('a')), '');
  Check('Escape не повторюється', not KeyRepeats(kEsc), '');
  Check('налаштування темпу повтору приймаються', RepApply(1, 1), '');
  Check('до затримки повтору ще немає', RepeatCount(RepDelayTab[1] - 1) = 0, '');
  Check('на межі затримки належить перший додатковий повтор',
    RepeatCount(RepDelayTab[1]) = 1, '');
  Check('довше утримання дає наступні повтори',
    RepeatCount(RepDelayTab[1] + 1000) > 1, '');

  WriteLn('== Розбір назв клавіш ==');

  Check('порожня назва відхиляється', not ParseKey('', Key), '');
  Check('сміття відхиляється', not ParseKey('такої-клавіші-нема', Key), '');

  { Коди клавіш літер це коди малих літер. }
  Name := KeyName(Ord('a'));
  Check('KeyName не порожній для літери', Name <> '', '');
  Ok := ParseKey(Name, Key);
  Check('KeyName/ParseKey кругові', Ok and (Key = Ord('a')),
    Format('"%s" -> %d', [Name, Key]));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
