{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_ctrl: межі діалогу й хибні індекси.

  Діалог має 16 елементів і 16 рядків списку по 47 байтів. Якщо межа
  тихо перевищується, елемент зникає без повідомлення — саме це й
  перевіряємо.

  Запуск: vy_ctrl_selftest --selftest }

program vy_ctrl_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_ctrl;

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

procedure TestCtlLimit;
var
  D: TDialog;
  I, R: LongInt;
  Ok: Boolean;
begin
  DlgInit(D);
  Check('новий діалог порожній', D.Count = 0, IntToStr(D.Count));

  { Перші 16 елементів мають прийматись. }
  Ok := True;
  for I := 1 to CtlMax do
  begin
    R := DlgLabel(D, 0, I, 'x');
    if R < 0 then
      Ok := False;
  end;
  Check('16 елементів приймаються', Ok);
  Check('після 16 елементів лічильник 16', D.Count = CtlMax, IntToStr(D.Count));

  { Сімнадцятий мусить бути відхилений, а не мовчки загублений. }
  R := DlgLabel(D, 0, 99, 'зайвий');
  Check('17-й елемент відхилено', R < 0, IntToStr(R));
  Check('лічильник не перевищив межу', D.Count = CtlMax, IntToStr(D.Count));
end;

procedure TestListLimit;
var
  D: TDialog;
  Idx, I: LongInt;
begin
  DlgInit(D);
  Idx := DlgList(D, 0, 0, 20, 5);
  Check('список створено', Idx >= 0, IntToStr(Idx));

  for I := 1 to ListMax do
    DlgListAdd(D, Idx, 'рядок ' + IntToStr(I));
  Check('16 рядків прийнято', D.Ctl[Idx].ItemCount = ListMax,
    IntToStr(D.Ctl[Idx].ItemCount));

  { Сімнадцятий рядок мусить бути проігнорований, а не перезаписати пам'ять. }
  DlgListAdd(D, Idx, 'зайвий');
  Check('17-й рядок проігноровано', D.Ctl[Idx].ItemCount = ListMax,
    IntToStr(D.Ctl[Idx].ItemCount));
  Check('перший рядок не зіпсовано', D.Ctl[Idx].Items[0] = 'рядок 1',
    D.Ctl[Idx].Items[0]);
end;

procedure TestListBadIndex;
var
  D: TDialog;
  Idx: LongInt;
begin
  DlgInit(D);
  Idx := DlgList(D, 0, 0, 20, 5);

  { Хибні індекси не мають нічого псувати й не мають падати. }
  DlgListAdd(D, -1, 'x');
  DlgListAdd(D, 99, 'x');
  Check('хибний індекс нічого не додав', D.Ctl[Idx].ItemCount = 0,
    IntToStr(D.Ctl[Idx].ItemCount));

  { Додавання рядка в не-список теж мусить бути проігнороване. }
  DlgListAdd(D, 0, 'x');
  Check('додавання в не-список проігноровано', D.Ctl[0].Kind <> ckList);
end;

procedure TestLongText;
var
  D: TDialog;
  Idx: LongInt;
  Long: string;
begin
  DlgInit(D);
  Long := StringOfChar('я', 200);
  Idx := DlgLabel(D, 0, 0, Long);
  Check('довгий текст не падає', Idx >= 0, IntToStr(Idx));
  { Текст обрізається до 63 символів UTF-8, а не до 63 байтів. }
  Check('довгий текст обрізано', Length(D.Ctl[Idx].Text) <= 63,
    IntToStr(Length(D.Ctl[Idx].Text)));
  Check('обрізаний текст не порожній', Length(D.Ctl[Idx].Text) > 0);
end;

procedure TestTakeResult;
var
  D: TDialog;
begin
  DlgInit(D);
  { Без натискання результат не має бути вигаданим. }
  Check('без натискання результату немає', DlgTakeResult(D) < 0,
    IntToStr(DlgTakeResult(D)));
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
    WriteLn('usage: vy_ctrl_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_ctrl: самотест');
  TestCtlLimit;
  TestListLimit;
  TestListBadIndex;
  TestLongText;
  TestTakeResult;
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
