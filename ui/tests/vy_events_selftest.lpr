{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_events: черга под╕й ╕ розб╕р назв клав╕ш.

  Модуль не мав перев╕рок, хоч через нього проходять ус╕ под╕╖.
  Покрито порядок черги, порожн╓ вилучення, переповнення,
  створення под╕й ╕ круговий розб╕р KeyName/ParseKey.

  Запуск: vy_events_selftest --selftest }

program vy_events_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  i, Pushed: LongInt;
  Key: LongInt;
  Name: string;
  Ok: Boolean;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_events_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Черга ==');

  QueueInit(Q);
  Check('порожня черга не в╕дда╓ под╕ю', not QueuePop(Q, Got));

  QueueInit(Q);
  E := MakeKey(65, 0);
  Check('под╕я прийма╓ться', QueuePush(Q, E));
  Check('под╕я вилуча╓ться', QueuePop(Q, Got));
  Check('вилучено ту саму клав╕шу', Got.Key = 65, Format('%d', [Got.Key]));
  Check('п╕сля вилучення черга порожня', not QueuePop(Q, Got));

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
  Check('под╕╖ виходять у порядку входу', Ok);

  WriteLn('== Переповнення ==');

  QueueInit(Q);
  Pushed := 0;
  for i := 1 to 10000 do
    if QueuePush(Q, MakeKey(i, 0)) then
      Inc(Pushed);
  Check('черга не прийма╓ безк╕нечно', Pushed < 10000,
    Format('прийнято %d', [Pushed]));
  Check('черга прийма╓ хоч щось', Pushed > 0);
  while QueuePop(Q, Got) do ;

  WriteLn('== Створення под╕й ==');

  E := MakeKey(65, 1);
  Check('MakeKey ставить клав╕шу', E.Key = 65);
  Check('MakeKey ставить модиф╕катор', E.Mods = 1);

  E := MakeMouse(0, 10, 20);
  Check('MakeMouse ставить X', E.X = 10);
  Check('MakeMouse ставить Y', E.Y = 20);

  WriteLn('== Розб╕р назв клав╕ш ==');

  Check('порожня назва в╕дхиля╓ться', not ParseKey('', Key));
  Check('см╕ття в╕дхиля╓ться', not ParseKey('тако╖-клав╕ш╕-нема', Key));

  { Коди клав╕ш л╕тер це коди малих л╕тер. }
  Name := KeyName(Ord('a'));
  Check('KeyName не порожн╕й для л╕тери', Name <> '');
  Ok := ParseKey(Name, Key);
  Check('KeyName/ParseKey кругов╕', Ok and (Key = Ord('a')),
    Format('"%s" -> %d', [Name, Key]));

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
