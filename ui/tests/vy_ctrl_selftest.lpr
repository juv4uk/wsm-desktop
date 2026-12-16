{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_ctrl: побудова діалогу, місткість, хибні індекси.

  Модуль керування не мав перевірок. Покрито порожній діалог,
  послідовність індексів, межу CtlMax = 16, додавання в список
  з хибним індексом і порожній список.

  Запуск: vy_ctrl_selftest --selftest }

program vy_ctrl_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_events, vy_ctrl;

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


procedure TestKeys;
var
  D: TDialog;
  B, C, F, L: LongInt;
begin
  { Порожній діалог не має реагувати на клавіші. }
  DlgInit(D);
  Check('порожній діалог ігнорує Tab', not DlgKey(D, kTab, 0));

  DlgInit(D);
  B := DlgButton(D, 0, 0, 10, 'Гаразд', 7, True);
  C := DlgCheck(D, 0, 2, 'Обрано', False);
  L := DlgList(D, 0, 4, 20, 5);
  DlgListAdd(D, L, 'перший');
  DlgListAdd(D, L, 'другий');
  D.CancelCmd := 99;

  { Tab ходить по фокусу, Shift+Tab — назад. }
  D.Focus := 0;
  DlgKey(D, kTab, 0);
  Check('Tab переводить фокус далі', D.Focus = 1, IntToStr(D.Focus));
  DlgKey(D, kTab, modShift);
  Check('Shift+Tab повертає назад', D.Focus = 0, IntToStr(D.Focus));

  { Esc повертає команду скасування. }
  D.Result := -1;
  Check('Esc приймається', DlgKey(D, kEsc, 0));
  Check('Esc дає команду скасування', D.Result = 99, IntToStr(D.Result));

  { Без CancelCmd Esc нічого не робить. }
  D.CancelCmd := -1;
  D.Result := -1;
  Check('Esc без CancelCmd відхиляється', not DlgKey(D, kEsc, 0));
  Check('Esc без CancelCmd не змінює результат', D.Result = -1, IntToStr(D.Result));

  { Ctrl і Alt перехоплюються вище — діалог їх не бачить. }
  D.CancelCmd := 99;
  Check('Ctrl+клавіша ігнорується', not DlgKey(D, kEsc, modCtrl));
  Check('Alt+клавіша ігнорується', not DlgKey(D, kEsc, modAlt));

  { Enter на кнопці у фокусі повертає її команду. }
  D.Focus := B;
  D.Result := -1;
  DlgKey(D, kEnter, 0);
  Check('Enter на кнопці дає її команду', D.Result = 7, IntToStr(D.Result));

  { Пробіл на прапорці перемикає його. }
  D.Focus := C;
  D.Ctl[C].Checked := False;
  DlgKey(D, kSpace, 0);
  Check('пробіл ставить прапорець', D.Ctl[C].Checked);
  DlgKey(D, kSpace, 0);
  Check('пробіл знімає прапорець', not D.Ctl[C].Checked);

  { Стрілки ходять по списку. }
  D.Focus := L;
  D.Ctl[L].Sel := 0;
  DlgKey(D, kDown, 0);
  Check('стрілка вниз рухає вибір', D.Ctl[L].Sel = 1, IntToStr(D.Ctl[L].Sel));
  DlgKey(D, kUp, 0);
  Check('стрілка вгору повертає вибір', D.Ctl[L].Sel = 0, IntToStr(D.Ctl[L].Sel));
  { За межу не виходить. }
  DlgKey(D, kUp, 0);
  Check('вище першого рядка не виходить', D.Ctl[L].Sel = 0, IntToStr(D.Ctl[L].Sel));
end;


procedure TestDoubleClick;
var
  D: TDialog;
  L, B: LongInt;
begin
  { Клік поза списком не має активувати кнопку. }
  DlgInit(D);
  B := DlgButton(D, 0, 20, 10, 'Гаразд', 5, True);
  L := DlgList(D, 0, 0, 20, 5);
  DlgListAdd(D, L, 'перший');
  D.Result := -1;
  Check('подвійний клік поза списком нічого не робить',
    not DlgDouble(D, 15, 25));
  Check('і результат не змінює', D.Result = -1, IntToStr(D.Result));

  { Клік усередині списку активує кнопку за замовчуванням. }
  D.Result := -1;
  Check('подвійний клік по списку прийнято', DlgDouble(D, 5, 2));
  Check('результат — команда кнопки за замовчуванням', D.Result = 5,
    IntToStr(D.Result));

  { Без кнопки за замовчуванням подвійний клік нічого не дає. }
  DlgInit(D);
  L := DlgList(D, 0, 0, 20, 5);
  DlgListAdd(D, L, 'перший');
  DlgButton(D, 0, 20, 10, 'Гаразд', 5, False);
  D.Result := -1;
  Check('без кнопки за замовчуванням — відмова', not DlgDouble(D, 5, 2));
  Check('результат не змінився', D.Result = -1, IntToStr(D.Result));

  { Межа: правий край списку не входить у нього. }
  DlgInit(D);
  L := DlgList(D, 0, 0, 20, 5);
  DlgListAdd(D, L, 'перший');
  DlgButton(D, 0, 20, 10, 'Гаразд', 5, True);
  Check('клік на правому краї поза списком', not DlgDouble(D, 20, 2));
  Check('клік на лівому краї входить', DlgDouble(D, 0, 2));
end;

procedure TestClick;
var
  D: TDialog;
  B, C, T, L: LongInt;
begin
  DlgInit(D);
  B := DlgLabel(D, 0, 0, 'напис');
  C := DlgButton(D, 0, 10, 10, 'Гаразд', 7, True);
  T := DlgCheck(D, 0, 25, 'прапорець', False);
  L := DlgList(D, 0, 40, 20, 50);
  DlgListAdd(D, L, 'перший');
  DlgListAdd(D, L, 'другий');

  { Клік поза будь-чим не змінює фокус. }
  D.Focus := -1;
  Check('клік поза елементами відхилено', not DlgClick(D, 100, 100));
  Check('фокус не змінився', D.Focus = -1, IntToStr(D.Focus));

  { Напис не клікається — інакше він перехопив би клік у кнопки під ним. }
  D.Focus := -1;
  Check('клік по напису відхилено', not DlgClick(D, 2, 2));
  Check('напис не забрав фокус', D.Focus = -1, IntToStr(D.Focus));

  { Кнопка: фокус і команда. }
  D.Result := -1;
  Check('клік по кнопці прийнято', DlgClick(D, 2, 12));
  Check('фокус на кнопці', D.Focus = C, IntToStr(D.Focus));
  Check('результат — команда кнопки', D.Result = 7, IntToStr(D.Result));

  { Прапорець перемикається. }
  D.Ctl[T].Checked := False;
  DlgClick(D, 2, 27);
  Check('клік ставить прапорець', D.Ctl[T].Checked);
  DlgClick(D, 2, 27);
  Check('повторний клік знімає', not D.Ctl[T].Checked);

  { Список: рядок за координатою. }
  D.Ctl[L].Sel := 0;
  DlgClick(D, 2, 51);
  Check('клік по другому рядку вибирає його', D.Ctl[L].Sel = 1,
    IntToStr(D.Ctl[L].Sel));
  { Нижче останнього рядка вибір не змінюється. }
  DlgClick(D, 2, 89);
  Check('клік нижче рядків не змінює вибір', D.Ctl[L].Sel = 1,
    IntToStr(D.Ctl[L].Sel));
end;

procedure TestTakeResult;
var
  D: TDialog;
  Got: LongInt;
begin
  DlgInit(D);
  D.Result := 42;
  { Викликаємо рівно один раз: FPC обчислює аргументи справа наліво, і
    другий виклик у Detail з'їв би значення ще до перевірки умови. }
  Got := DlgTakeResult(D);
  Check('перший виклик віддає результат', Got = 42, IntToStr(Got));
  { Результат забирається один раз: інакше той самий вибір
    спрацював би двічі. }
  Check('другий виклик дає -1', DlgTakeResult(D) = -1,
    IntToStr(DlgTakeResult(D)));

  { Порожній результат не має ставати чимось іншим. }
  D.Result := -1;
  Check('порожній результат лишається -1', DlgTakeResult(D) = -1,
    IntToStr(DlgTakeResult(D)));

  { Нуль — це справжня команда, її не можна сплутати з порожнім
    результатом. }
  D.Result := 0;
  Got := DlgTakeResult(D);
  Check('нуль віддається як нуль', Got = 0, IntToStr(Got));
end;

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

  TestKeys;
  TestDoubleClick;
  TestClick;
  TestTakeResult;

  WriteLn('== Послідовність індексів ==');

  DlgInit(D);
  Check('напис дає індекс 0', DlgLabel(D, 1, 1, 'Напис') = 0);
  Check('кнопка дає індекс 1', DlgButton(D, 1, 2, 10, 'Гаразд', 1, True) = 1);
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
