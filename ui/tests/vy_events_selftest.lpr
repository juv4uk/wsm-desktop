{ SPDX-License-Identifier: LicenseRef-Volnist }
program vy_events_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_events;

var
  Checks: LongInt = 0;

procedure Fail(const Message: string);
begin
  WriteLn('FAIL: ', Message);
  Halt(1);
end;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if not Condition then
    Fail(Name);
end;

procedure CheckKey(const Name: string; Expected: LongInt);
var
  Key: LongInt;
begin
  Check(Name + ': прийнято', ParseKey(Name, Key));
  Check(Name + ': код', Key = Expected);
end;

procedure RejectKey(const Name: string);
var
  Key: LongInt;
begin
  Check(Name + ': відхилено', not ParseKey(Name, Key));
end;

procedure RejectLine(const Line: string);
var
  E: TEvent;
  ErrorText: string;
begin
  E := MakeKey(Ord('x'), 0);
  ErrorText := LineToEvent(Line, 0, 0, E);
  Check('рядок відхилено: ' + Line, ErrorText <> '');
  Check('після помилки немає події: ' + Line, E.Kind = -1);
end;

procedure CheckKeyParsing;
var
  Key, Mods: LongInt;
begin
  CheckKey('a', Ord('a'));
  CheckKey('z', Ord('z'));
  CheckKey('0', Ord('0'));
  CheckKey('9', Ord('9'));
  CheckKey('F1', kF1);
  CheckKey('f12', kF1 + 11);
  CheckKey('left', kLeft);
  CheckKey('super', kSuper);
  CheckKey('space', kSpace);

  RejectKey('');
  RejectKey('f0');
  RejectKey('f13');
  RejectKey('f999999999999999999999999999999');
  RejectKey('two-keys');
  RejectKey('unknown');

  Check('комбінацію з двома модифікаторами прийнято',
    ParseBinding('CTRL+Shift+F12', Key, Mods));
  Check('комбінація має F12', Key = kF1 + 11);
  Check('комбінація має Ctrl і Shift', Mods = (modCtrl or modShift));

  Check('комбінацію Super+Alt прийнято',
    ParseBinding('super+alt+q', Key, Mods));
  Check('комбінація має q', Key = Ord('q'));
  Check('комбінація має Super і Alt', Mods = (modSuper or modAlt));

  Check('порожню комбінацію відхилено',
    not ParseBinding('', Key, Mods));
  Check('модифікатор без клавіші відхилено',
    not ParseBinding('ctrl+', Key, Mods));
  Check('порожній перший компонент відхилено',
    not ParseBinding('+a', Key, Mods));
  Check('повтор модифікатора відхилено',
    not ParseBinding('ctrl+ctrl+a', Key, Mods));
  Check('невідому клавішу відхилено',
    not ParseBinding('ctrl+unknown', Key, Mods));
end;

procedure CheckEventLines;
var
  E, Parsed: TEvent;
  ErrorText, Line: string;
begin
  ErrorText := LineToEvent('d', 17, 23, E);
  Check('натискання миші розібрано', ErrorText = '');
  Check('координати натискання збережено',
    (E.Kind = evMouseDown) and (E.X = 17) and (E.Y = 23));

  ErrorText := LineToEvent('dd', 5, 9, E);
  Check('подвійне натискання розібрано',
    (ErrorText = '') and (E.Kind = evMouseDouble) and
    (E.X = 5) and (E.Y = 9));

  ErrorText := LineToEvent('u', 5, 9, E);
  Check('відпускання миші розібрано',
    (ErrorText = '') and (E.Kind = evMouseUp));

  ErrorText := LineToEvent('m -12 7', 0, 0, E);
  Check('від''ємна координата дозволена',
    (ErrorText = '') and (E.Kind = evMouseMove) and
    (E.X = -12) and (E.Y = 7));

  ErrorText := LineToEvent('m 214 86', 0, 0, E);
  Check('звичайні координати розібрано',
    (ErrorText = '') and (E.Kind = evMouseMove) and
    (E.X = 214) and (E.Y = 86));

  ErrorText := LineToEvent('k ctrl+shift+f12', 0, 0, E);
  Check('рядок клавіатури розібрано',
    (ErrorText = '') and (E.Kind = evKey) and
    (E.Key = kF1 + 11) and (E.Mods = (modCtrl or modShift)));

  Line := EventToLine(MakeKey(Ord('q'), modAlt or modShift));
  Check('подію клавіатури серіалізовано',
    Line = 'k alt+shift+q');
  ErrorText := LineToEvent(Line, 0, 0, Parsed);
  Check('серіалізовану подію прочитано',
    (ErrorText = '') and (Parsed.Kind = evKey) and
    (Parsed.Key = Ord('q')) and (Parsed.Mods = (modAlt or modShift)));

  ErrorText := LineToEvent('   ', 0, 0, E);
  Check('порожній рядок ігнорується',
    (ErrorText = '') and (E.Kind = -1));
  ErrorText := LineToEvent('# коментар', 0, 0, E);
  Check('коментар ігнорується',
    (ErrorText = '') and (E.Kind = -1));

  RejectLine('m');
  RejectLine('m 1');
  RejectLine('m x 2');
  RejectLine('m 1 x');
  RejectLine('m 1 2 extra');
  RejectLine('m 2147483648 0');
  RejectLine('k');
  RejectLine('k ctrl+');
  RejectLine('k ctrl+ctrl+a');
  RejectLine('unknown');
  RejectLine('d extra');
end;

procedure CheckQueueBoundaries;
var
  Q: TEventQueue;
  E: TEvent;
  I: LongInt;
begin
  QueueInit(Q);
  for I := 0 to QueueCap - 1 do
    Check('черга приймає елемент ' + IntToStr(I),
      QueuePush(Q, MakeKey(I, 0)));

  Check('черга заповнена до межі', Q.Count = QueueCap);
  Check('заповнена черга відхиляє зайву подію',
    not QueuePush(Q, MakeKey(QueueCap, 0)));
  Check('відкинуту подію враховано', Q.Dropped = 1);

  for I := 0 to QueueCap - 1 do
  begin
    Check('черга повертає елемент ' + IntToStr(I), QueuePop(Q, E));
    Check('черга зберігає порядок ' + IntToStr(I), E.Key = I);
  end;
  Check('черга після читання порожня', Q.Count = 0);
  Check('порожня черга не повертає подію', not QueuePop(Q, E));
  Check('порожня черга позначає відсутню подію', E.Kind = -1);

  { Пересуваємо голову до останньої комірки, щоб наступні два записи
    пройшли через межу масиву й перевірили кільцеву адресацію. }
  QueueInit(Q);
  for I := 0 to QueueCap - 2 do
    Check('черга повторно приймає елемент', QueuePush(Q, MakeKey(I, 0)));
  for I := 0 to QueueCap - 2 do
  begin
    Check('черга повторно читає елемент', QueuePop(Q, E));
    Check('повторне читання зберігає порядок', E.Key = I);
  end;
  Check('голова дійшла до останньої комірки', Q.Head = QueueCap - 1);
  Check('запис перед переходом через межу',
    QueuePush(Q, MakeKey(900, 0)));
  Check('запис після переходу через межу',
    QueuePush(Q, MakeKey(901, 0)));
  Check('перший елемент кільцевої черги читається', QueuePop(Q, E));
  Check('перший елемент збережено', E.Key = 900);
  Check('другий елемент кільцевої черги читається', QueuePop(Q, E));
  Check('другий елемент збережено', E.Key = 901);
end;

begin
  CheckKeyParsing;
  CheckEventLines;
  CheckQueueBoundaries;
  WriteLn('PASS: vy_events parser, malformed input and queue boundaries (',
    Checks, ' checks)');
end.
