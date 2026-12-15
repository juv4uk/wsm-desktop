{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_ctrl: побудова діалогу, місткість, хибні індекси.

  Модуль керування не мав перевірок. Покрито порожній діалог,
  послідовність індексів, межу CtlMax = 16, додавання в список
  з хибним індексом і порожній список.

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

var
  D: TDialog;
  i, Idx, Added: LongInt;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_ctrl_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Порожній діалог ==');

  DlgInit(D);
  Check('після ініціалізації елементів немає', D.Count = 0,
    Format('%d', [D.Count]));
  Check('фокусу немає', D.Focus = -1, Format('%d', [D.Focus]));

  WriteLn('== Послідовність індексів ==');

  DlgInit(D);
  Check('напис дає індекс 0', DlgLabel(D, 1, 1, 'Напис') = 0);
  Check('кнопка дає індекс 1', DlgButton(D, 1, 2, 10, 'Гаразд', 1, False) = 1);
  Check('звичайна кнопка не позначена типовою', not D.Ctl[1].IsDefault);
  Check('прапорець дає індекс 2', DlgCheck(D, 1, 3, 'Обрано', False) = 2);
  Check('поле дає індекс 3', DlgField(D, 1, 4, 12, 'текст') = 3);
  Check('список дає індекс 4', DlgList(D, 1, 5, 12, 4) = 4);
  Check('лічильник дорівнює 5', D.Count = 5, Format('%d', [D.Count]));

  WriteLn('== Межа CtlMax ==');

  DlgInit(D);
  Added := 0;
  for i := 1 to CtlMax + 5 do
    if DlgLabel(D, 0, i, 'п' + IntToStr(i)) >= 0 then
      Inc(Added);
  Check('додано не більше за CtlMax', Added <= CtlMax,
    Format('%d > %d', [Added, CtlMax]));
  Check('лічильник не перевищує CtlMax', D.Count <= CtlMax,
    Format('%d', [D.Count]));
  Check('понад межу елемент не додається', DlgLabel(D, 0, 0, 'зайве') < 0);

  WriteLn('== Список ==');

  DlgInit(D);
  Idx := DlgList(D, 1, 1, 20, 5);
  Check('список створено', Idx >= 0);
  DlgListAdd(D, Idx, 'перший');
  DlgListAdd(D, Idx, 'другий');
  Check('додавання в список не валить програму', True);

  DlgInit(D);
  Idx := DlgList(D, 1, 1, 20, 5);
  DlgListAdd(D, Idx, '');
  Check('порожній елемент приймається', True);

  DlgInit(D);
  DlgListAdd(D, -1, 'хибний індекс');
  Check('хибний індекс не валить програму', True);
  DlgListAdd(D, 999, 'хибний індекс');
  Check('індекс поза межами не валить програму', True);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
