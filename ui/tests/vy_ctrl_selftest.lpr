{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_ctrl: побудова діалогу, місткість, хибні індекси.

  Модуль керування не мав перевірок. Покрито порожній діалог,
  послідовність індексів, межу CtlMax = 16, додавання в список
  з хибним індексом і порожній список.

  Запуск: vy_ctrl_selftest --selftest }

program vy_ctrl_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_events, vy_ctrl, vy_frame, vy_text;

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
  D: TDialog;
  i, Idx, Added: LongInt;


procedure TestKeys;
var
  D: TDialog;
  B, C, F, L: LongInt;
begin
  { Порожній діалог не має реагувати на клавіші. }
  DlgInit(D);
  Check('порожній діалог ігнорує Tab', not DlgKey(D, kTab, 0), '');

  DlgInit(D);
  B := DlgButton(D, 0, 0, 10, 'Гаразд', 7, True);
  C := DlgCheck(D, 0, 2, 'Обрано', False);
  L := DlgList(D, 0, 4, 20, 5);
  DlgListAdd(D, L, 'перший');
  DlgListAdd(D, L, 'другий');
  D.CancelCmd := 99;

  { Tab ходить по фокусу, Shift+Tab - назад. }
  D.Focus := 0;
  DlgKey(D, kTab, 0);
  Check('Tab переводить фокус далі', D.Focus = 1, IntToStr(D.Focus));
  DlgKey(D, kTab, modShift);
  Check('Shift+Tab повертає назад', D.Focus = 0, IntToStr(D.Focus));

  { Esc повертає команду скасування. }
  D.Result := -1;
  Check('Esc приймається', DlgKey(D, kEsc, 0), '');
  Check('Esc дає команду скасування', D.Result = 99, IntToStr(D.Result));

  { Без CancelCmd Esc нічого не робить. }
  D.CancelCmd := -1;
  D.Result := -1;
  Check('Esc без CancelCmd відхиляється', not DlgKey(D, kEsc, 0), '');
  Check('Esc без CancelCmd не змінює результат', D.Result = -1, IntToStr(D.Result));

  { Ctrl і Alt перехоплюються вище - діалог їх не бачить. }
  D.CancelCmd := 99;
  Check('Ctrl+клавіша ігнорується', not DlgKey(D, kEsc, modCtrl), '');
  Check('Alt+клавіша ігнорується', not DlgKey(D, kEsc, modAlt), '');

  { Enter на кнопці у фокусі повертає її команду. }
  D.Focus := B;
  D.Result := -1;
  DlgKey(D, kEnter, 0);
  Check('Enter на кнопці дає її команду', D.Result = 7, IntToStr(D.Result));

  { Пробіл на прапорці перемикає його. }
  D.Focus := C;
  D.Ctl[C].Checked := False;
  DlgKey(D, kSpace, 0);
  Check('пробіл ставить прапорець', D.Ctl[C].Checked, '');
  DlgKey(D, kSpace, 0);
  Check('пробіл знімає прапорець', not D.Ctl[C].Checked, '');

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
    not DlgDouble(D, 15, 25), '');
  Check('і результат не змінює', D.Result = -1, IntToStr(D.Result));

  { Клік усередині списку активує кнопку за замовчуванням. }
  D.Result := -1;
  Check('подвійний клік по списку прийнято', DlgDouble(D, 5, 2), '');
  Check('результат - команда кнопки за замовчуванням', D.Result = 5,
    IntToStr(D.Result));

  { Без кнопки за замовчуванням подвійний клік нічого не дає. }
  DlgInit(D);
  L := DlgList(D, 0, 0, 20, 5);
  DlgListAdd(D, L, 'перший');
  DlgButton(D, 0, 20, 10, 'Гаразд', 5, False);
  D.Result := -1;
  Check('без кнопки за замовчуванням - відмова', not DlgDouble(D, 5, 2), '');
  Check('результат не змінився', D.Result = -1, IntToStr(D.Result));

  { Межа: правий край списку не входить у нього. }
  DlgInit(D);
  L := DlgList(D, 0, 0, 20, 5);
  DlgListAdd(D, L, 'перший');
  DlgButton(D, 0, 20, 10, 'Гаразд', 5, True);
  Check('клік на правому краї поза списком', not DlgDouble(D, 20, 2), '');
  Check('клік на лівому краї входить', DlgDouble(D, 0, 2), '');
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
  Check('другий виклик дає -1', DlgTakeResult(D) = -1, '');

  D.Result := -1;
  Check('порожній результат лишається -1', DlgTakeResult(D) = -1, '');

  D.Result := 0;
  Got := DlgTakeResult(D);
  Check('нуль віддається як нуль', Got = 0, IntToStr(Got));
end;

procedure TestFieldViewport;
var
  D: TDialog;
  F: TFrame;
  Idx, FirstByte, ByteCount, CaretX, MaxW, EndByte, P: LongInt;
begin
  DlgInit(D);
  Idx := DlgField(D, 1, 1, 18, '0123456789ABCDEFGHIJKLMNO');
  MaxW := D.Ctl[Idx].W - 6;

  { До першого символу видимий фрагмент починається з початку рядка. }
  D.Ctl[Idx].Caret := 0;
  DlgFieldViewport(D.Ctl[Idx], FirstByte, ByteCount, CaretX);
  Check('каретка на початку зберігає початок рядка', FirstByte = 1, '');
  Check('каретка на початку має нульовий зсув', CaretX = 0, '');
  Check('видимий фрагмент не ширший за поле',
    TextWidth(Copy(D.Ctl[Idx].Text, FirstByte, ByteCount)) <= MaxW, '');

  { Каретка всередині видимого префікса не прилипає до правого краю. }
  D.Ctl[Idx].Caret := 2;
  DlgFieldViewport(D.Ctl[Idx], FirstByte, ByteCount, CaretX);
  Check('рання каретка не зсуває лівий край', FirstByte = 1, '');
  Check('рання каретка лишається лівіше правого краю', CaretX < MaxW, '');
  Check('зсув каретки дорівнює ширині видимого префікса',
    CaretX = TextWidth(Copy(D.Ctl[Idx].Text, FirstByte,
      D.Ctl[Idx].Caret - FirstByte + 1)), '');

  { Пізня каретка зсуває лівий край, але лишається у видимому фрагменті. }
  D.Ctl[Idx].Caret := 12;
  DlgFieldViewport(D.Ctl[Idx], FirstByte, ByteCount, CaretX);
  Check('середня каретка прокручує лівий край', FirstByte > 1, '');
  Check('середня каретка всередині видимого фрагмента',
    (FirstByte - 1 <= D.Ctl[Idx].Caret) and
    (D.Ctl[Idx].Caret <= FirstByte + ByteCount - 1), '');
  Check('зсув середньої каретки збігається з префіксом',
    CaretX = TextWidth(Copy(D.Ctl[Idx].Text, FirstByte,
      D.Ctl[Idx].Caret - FirstByte + 1)), '');
  Check('середній фрагмент вміщається у поле',
    TextWidth(Copy(D.Ctl[Idx].Text, FirstByte, ByteCount)) <= MaxW, '');

  { Наприкінці рядка показується суфікс, а не початок без каретки. }
  D.Ctl[Idx].Caret := Length(D.Ctl[Idx].Text);
  DlgFieldViewport(D.Ctl[Idx], FirstByte, ByteCount, CaretX);
  Check('кінцева каретка прокручує до суфікса', FirstByte > 1, '');
  Check('кінцевий байт лишається видимим',
    FirstByte + ByteCount = Length(D.Ctl[Idx].Text) + 1, '');
  Check('кінцева каретка вміщається у поле', CaretX <= MaxW, '');

  { Видимий UTF-8-фрагмент починається й закінчується на межах символів. }
  D.Ctl[Idx].Text := 'абвгдежзийклмнопр';
  D.Ctl[Idx].Caret := Length(D.Ctl[Idx].Text);
  DlgFieldViewport(D.Ctl[Idx], FirstByte, ByteCount, CaretX);
  P := 1;
  while P < FirstByte do
    NextCodePoint(D.Ctl[Idx].Text, P);
  Check('UTF-8-фрагмент починається на межі символу', P = FirstByte, '');
  EndByte := FirstByte + ByteCount;
  while P < EndByte do
    NextCodePoint(D.Ctl[Idx].Text, P);
  Check('UTF-8-фрагмент закінчується на межі символу', P = EndByte, '');
  Check('UTF-8-фрагмент вміщається у поле',
    TextWidth(Copy(D.Ctl[Idx].Text, FirstByte, ByteCount)) <= MaxW, '');

  { Реальне малювання ставить каретку за тією самою видимою координатою. }
  FrameInit(F, 32, 20);
  DlgPaint(F, 0, 0, D, True);
  Check('кадр містить каретку в координаті видимого фрагмента',
    FrameGet(F, D.Ctl[Idx].X + 3 + CaretX, D.Ctl[Idx].Y + 2), '');
end;

procedure TestVisibleRows;
var
  C: TControl;
begin
  FillChar(C, SizeOf(C), 0);
  { Мінімум один рядок за будь-якої висоти. }
  C.H := 0;
  Check('нульова висота дає один рядок', VisibleRows(C) = 1,
    IntToStr(VisibleRows(C)));
  C.H := 2;
  Check('висота 2 дає один рядок', VisibleRows(C) = 1, IntToStr(VisibleRows(C)));
  C.H := 11;
  Check('висота 11 дає один рядок', VisibleRows(C) = 1,
    IntToStr(VisibleRows(C)));

  { Далі лінійно: (H - 2) div 10. }
  { (12 - 2) div 10 = 1: другий рядок починається лише з висоти 22. }
  C.H := 12;
  Check('висота 12 дає один рядок', VisibleRows(C) = 1,
    IntToStr(VisibleRows(C)));
  C.H := 22;
  Check('висота 22 дає два рядки', VisibleRows(C) = 2,
    IntToStr(VisibleRows(C)));
  C.H := 32;
  Check('висота 32 дає три рядки', VisibleRows(C) = 3,
    IntToStr(VisibleRows(C)));
  C.H := 102;
  Check('висота 102 дає десять рядків', VisibleRows(C) = 10,
    IntToStr(VisibleRows(C)));

  { Рамка з'їдає два пікселі, і це не має зникати. }
  C.H := 100;
  Check('висота 100 дає дев''ять, а не десять', VisibleRows(C) = 9,
    IntToStr(VisibleRows(C)));
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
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
  TestVisibleRows;
  TestFieldViewport;
  TestTakeResult;

  WriteLn('== Послідовність індексів ==');

  DlgInit(D);
  Check('напис дає індекс 0', DlgLabel(D, 1, 1, 'Напис') = 0, '');
  Check('кнопка дає індекс 1', DlgButton(D, 1, 2, 10, 'Гаразд', 1, True) = 1, '');
  Check('прапорець дає індекс 2', DlgCheck(D, 1, 3, 'Обрано', False) = 2, '');
  Check('поле дає індекс 3', DlgField(D, 1, 4, 12, 'текст') = 3, '');
  Check('список дає індекс 4', DlgList(D, 1, 5, 12, 4) = 4, '');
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
  Check('понад межу елемент не додається', DlgLabel(D, 0, 0, 'зайве') < 0, '');

  WriteLn('== Список ==');

  DlgInit(D);
  Idx := DlgList(D, 1, 1, 20, 5);
  Check('список створено', Idx >= 0, '');
  DlgListAdd(D, Idx, 'перший');
  DlgListAdd(D, Idx, 'другий');
  Check('додавання в список не валить програму', True, '');

  DlgInit(D);
  Idx := DlgList(D, 1, 1, 20, 5);
  DlgListAdd(D, Idx, '');
  Check('порожній елемент приймається', True, '');

  DlgInit(D);
  DlgListAdd(D, -1, 'хибний індекс');
  Check('хибний індекс не валить програму', True, '');
  DlgListAdd(D, 999, 'хибний індекс');
  Check('індекс поза межами не валить програму', True, '');

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
