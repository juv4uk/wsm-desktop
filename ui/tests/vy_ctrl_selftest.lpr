{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_ctrl: побудова д╕алогу, м╕стк╕сть, хибн╕ ╕ндекси.

  Модуль керування не мав перев╕рок. Покрито порожн╕й д╕алог,
  посл╕довн╕сть ╕ндекс╕в, межу CtlMax = 16, додавання в список
  з хибним ╕ндексом ╕ порожн╕й список.

  Запуск: vy_ctrl_selftest --selftest }

program vy_ctrl_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_events, vy_ctrl, vy_frame, vy_text;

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
  { Порожн╕й д╕алог не ма╓ реагувати на клав╕ш╕. }
  DlgInit(D);
  Check('порожн╕й д╕алог ╕гнору╓ Tab', not DlgKey(D, kTab, 0));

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
  Check('Tab переводить фокус дал╕', D.Focus = 1, IntToStr(D.Focus));
  DlgKey(D, kTab, modShift);
  Check('Shift+Tab поверта╓ назад', D.Focus = 0, IntToStr(D.Focus));

  { Esc поверта╓ команду скасування. }
  D.Result := -1;
  Check('Esc прийма╓ться', DlgKey(D, kEsc, 0));
  Check('Esc да╓ команду скасування', D.Result = 99, IntToStr(D.Result));

  { Без CancelCmd Esc н╕чого не робить. }
  D.CancelCmd := -1;
  D.Result := -1;
  Check('Esc без CancelCmd в╕дхиля╓ться', not DlgKey(D, kEsc, 0));
  Check('Esc без CancelCmd не зм╕ню╓ результат', D.Result = -1, IntToStr(D.Result));

  { Ctrl ╕ Alt перехоплюються вище - д╕алог ╖х не бачить. }
  D.CancelCmd := 99;
  Check('Ctrl+клав╕ша ╕гнору╓ться', not DlgKey(D, kEsc, modCtrl));
  Check('Alt+клав╕ша ╕гнору╓ться', not DlgKey(D, kEsc, modAlt));

  { Enter на кнопц╕ у фокус╕ поверта╓ ╖╖ команду. }
  D.Focus := B;
  D.Result := -1;
  DlgKey(D, kEnter, 0);
  Check('Enter на кнопц╕ да╓ ╖╖ команду', D.Result = 7, IntToStr(D.Result));

  { Проб╕л на прапорц╕ перемика╓ його. }
  D.Focus := C;
  D.Ctl[C].Checked := False;
  DlgKey(D, kSpace, 0);
  Check('проб╕л ставить прапорець', D.Ctl[C].Checked);
  DlgKey(D, kSpace, 0);
  Check('проб╕л зн╕ма╓ прапорець', not D.Ctl[C].Checked);

  { Стр╕лки ходять по списку. }
  D.Focus := L;
  D.Ctl[L].Sel := 0;
  DlgKey(D, kDown, 0);
  Check('стр╕лка вниз руха╓ виб╕р', D.Ctl[L].Sel = 1, IntToStr(D.Ctl[L].Sel));
  DlgKey(D, kUp, 0);
  Check('стр╕лка вгору поверта╓ виб╕р', D.Ctl[L].Sel = 0, IntToStr(D.Ctl[L].Sel));
  { За межу не виходить. }
  DlgKey(D, kUp, 0);
  Check('вище першого рядка не виходить', D.Ctl[L].Sel = 0, IntToStr(D.Ctl[L].Sel));
end;


procedure TestDoubleClick;
var
  D: TDialog;
  L, B: LongInt;
begin
  { Кл╕к поза списком не ма╓ активувати кнопку. }
  DlgInit(D);
  B := DlgButton(D, 0, 20, 10, 'Гаразд', 5, True);
  L := DlgList(D, 0, 0, 20, 5);
  DlgListAdd(D, L, 'перший');
  D.Result := -1;
  Check('подв╕йний кл╕к поза списком н╕чого не робить',
    not DlgDouble(D, 15, 25));
  Check('╕ результат не зм╕ню╓', D.Result = -1, IntToStr(D.Result));

  { Кл╕к усередин╕ списку активу╓ кнопку за замовчуванням. }
  D.Result := -1;
  Check('подв╕йний кл╕к по списку прийнято', DlgDouble(D, 5, 2));
  Check('результат - команда кнопки за замовчуванням', D.Result = 5,
    IntToStr(D.Result));

  { Без кнопки за замовчуванням подв╕йний кл╕к н╕чого не да╓. }
  DlgInit(D);
  L := DlgList(D, 0, 0, 20, 5);
  DlgListAdd(D, L, 'перший');
  DlgButton(D, 0, 20, 10, 'Гаразд', 5, False);
  D.Result := -1;
  Check('без кнопки за замовчуванням - в╕дмова', not DlgDouble(D, 5, 2));
  Check('результат не зм╕нився', D.Result = -1, IntToStr(D.Result));

  { Межа: правий край списку не входить у нього. }
  DlgInit(D);
  L := DlgList(D, 0, 0, 20, 5);
  DlgListAdd(D, L, 'перший');
  DlgButton(D, 0, 20, 10, 'Гаразд', 5, True);
  Check('кл╕к на правому кра╖ поза списком', not DlgDouble(D, 20, 2));
  Check('кл╕к на л╕вому кра╖ входить', DlgDouble(D, 0, 2));
end;

procedure TestTakeResult;
var
  D: TDialog;
  Got: LongInt;
begin
  DlgInit(D);
  D.Result := 42;
  { Виклика╓мо р╕вно один раз: FPC обчислю╓ аргументи справа нал╕во, ╕
    другий виклик у Detail з'╖в би значення ще до перев╕рки умови. }
  Got := DlgTakeResult(D);
  Check('перший виклик в╕дда╓ результат', Got = 42, IntToStr(Got));
  Check('другий виклик да╓ -1', DlgTakeResult(D) = -1);

  D.Result := -1;
  Check('порожн╕й результат лиша╓ться -1', DlgTakeResult(D) = -1);

  D.Result := 0;
  Got := DlgTakeResult(D);
  Check('нуль в╕дда╓ться як нуль', Got = 0, IntToStr(Got));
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

  { До першого символу видимий фрагмент почина╓ться з початку рядка. }
  D.Ctl[Idx].Caret := 0;
  DlgFieldViewport(D.Ctl[Idx], FirstByte, ByteCount, CaretX);
  Check('каретка на початку збер╕га╓ початок рядка', FirstByte = 1);
  Check('каретка на початку ма╓ нульовий зсув', CaretX = 0);
  Check('видимий фрагмент не ширший за поле',
    TextWidth(Copy(D.Ctl[Idx].Text, FirstByte, ByteCount)) <= MaxW);

  { Каретка всередин╕ видимого преф╕кса не прилипа╓ до правого краю. }
  D.Ctl[Idx].Caret := 2;
  DlgFieldViewport(D.Ctl[Idx], FirstByte, ByteCount, CaretX);
  Check('рання каретка не зсува╓ л╕вий край', FirstByte = 1);
  Check('рання каретка лиша╓ться л╕в╕ше правого краю', CaretX < MaxW);
  Check('зсув каретки дор╕вню╓ ширин╕ видимого преф╕кса',
    CaretX = TextWidth(Copy(D.Ctl[Idx].Text, FirstByte,
      D.Ctl[Idx].Caret - FirstByte + 1)));

  { П╕зня каретка зсува╓ л╕вий край, але лиша╓ться у видимому фрагмент╕. }
  D.Ctl[Idx].Caret := 12;
  DlgFieldViewport(D.Ctl[Idx], FirstByte, ByteCount, CaretX);
  Check('середня каретка прокручу╓ л╕вий край', FirstByte > 1);
  Check('середня каретка всередин╕ видимого фрагмента',
    (FirstByte - 1 <= D.Ctl[Idx].Caret) and
    (D.Ctl[Idx].Caret <= FirstByte + ByteCount - 1));
  Check('зсув середньо╖ каретки зб╕га╓ться з преф╕ксом',
    CaretX = TextWidth(Copy(D.Ctl[Idx].Text, FirstByte,
      D.Ctl[Idx].Caret - FirstByte + 1)));
  Check('середн╕й фрагмент вм╕ща╓ться у поле',
    TextWidth(Copy(D.Ctl[Idx].Text, FirstByte, ByteCount)) <= MaxW);

  { Наприк╕нц╕ рядка показу╓ться суф╕кс, а не початок без каретки. }
  D.Ctl[Idx].Caret := Length(D.Ctl[Idx].Text);
  DlgFieldViewport(D.Ctl[Idx], FirstByte, ByteCount, CaretX);
  Check('к╕нцева каретка прокручу╓ до суф╕кса', FirstByte > 1);
  Check('к╕нцевий байт лиша╓ться видимим',
    FirstByte + ByteCount = Length(D.Ctl[Idx].Text) + 1);
  Check('к╕нцева каретка вм╕ща╓ться у поле', CaretX <= MaxW);

  { Видимий UTF-8-фрагмент почина╓ться й зак╕нчу╓ться на межах символ╕в. }
  D.Ctl[Idx].Text := 'абвгдежзийклмнопр';
  D.Ctl[Idx].Caret := Length(D.Ctl[Idx].Text);
  DlgFieldViewport(D.Ctl[Idx], FirstByte, ByteCount, CaretX);
  P := 1;
  while P < FirstByte do
    NextCodePoint(D.Ctl[Idx].Text, P);
  Check('UTF-8-фрагмент почина╓ться на меж╕ символу', P = FirstByte);
  EndByte := FirstByte + ByteCount;
  while P < EndByte do
    NextCodePoint(D.Ctl[Idx].Text, P);
  Check('UTF-8-фрагмент зак╕нчу╓ться на меж╕ символу', P = EndByte);
  Check('UTF-8-фрагмент вм╕ща╓ться у поле',
    TextWidth(Copy(D.Ctl[Idx].Text, FirstByte, ByteCount)) <= MaxW);

  { Реальне малювання ставить каретку за т╕╓ю самою видимою координатою. }
  FrameInit(F, 32, 20);
  DlgPaint(F, 0, 0, D, True);
  Check('кадр м╕стить каретку в координат╕ видимого фрагмента',
    FrameGet(F, D.Ctl[Idx].X + 3 + CaretX, D.Ctl[Idx].Y + 2));
end;

procedure TestVisibleRows;
var
  C: TControl;
begin
  FillChar(C, SizeOf(C), 0);
  { М╕н╕мум один рядок за будь-яко╖ висоти. }
  C.H := 0;
  Check('нульова висота да╓ один рядок', VisibleRows(C) = 1,
    IntToStr(VisibleRows(C)));
  C.H := 2;
  Check('висота 2 да╓ один рядок', VisibleRows(C) = 1, IntToStr(VisibleRows(C)));
  C.H := 11;
  Check('висота 11 да╓ один рядок', VisibleRows(C) = 1,
    IntToStr(VisibleRows(C)));

  { Дал╕ л╕н╕йно: (H - 2) div 10. }
  { (12 - 2) div 10 = 1: другий рядок почина╓ться лише з висоти 22. }
  C.H := 12;
  Check('висота 12 да╓ один рядок', VisibleRows(C) = 1,
    IntToStr(VisibleRows(C)));
  C.H := 22;
  Check('висота 22 да╓ два рядки', VisibleRows(C) = 2,
    IntToStr(VisibleRows(C)));
  C.H := 32;
  Check('висота 32 да╓ три рядки', VisibleRows(C) = 3,
    IntToStr(VisibleRows(C)));
  C.H := 102;
  Check('висота 102 да╓ десять рядк╕в', VisibleRows(C) = 10,
    IntToStr(VisibleRows(C)));

  { Рамка з'╖да╓ два п╕ксел╕, ╕ це не ма╓ зникати. }
  C.H := 100;
  Check('висота 100 да╓ дев''ять, а не десять', VisibleRows(C) = 9,
    IntToStr(VisibleRows(C)));
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_ctrl_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Порожн╕й д╕алог ==');

  DlgInit(D);
  Check('п╕сля ╕н╕ц╕ал╕зац╕╖ елемент╕в нема╓', D.Count = 0,
    Format('%d', [D.Count]));
  Check('фокусу нема╓', D.Focus = -1, Format('%d', [D.Focus]));

  TestKeys;
  TestDoubleClick;
  TestVisibleRows;
  TestFieldViewport;
  TestTakeResult;

  WriteLn('== Посл╕довн╕сть ╕ндекс╕в ==');

  DlgInit(D);
  Check('напис да╓ ╕ндекс 0', DlgLabel(D, 1, 1, 'Напис') = 0);
  Check('кнопка да╓ ╕ндекс 1', DlgButton(D, 1, 2, 10, 'Гаразд', 1, True) = 1);
  Check('прапорець да╓ ╕ндекс 2', DlgCheck(D, 1, 3, 'Обрано', False) = 2);
  Check('поле да╓ ╕ндекс 3', DlgField(D, 1, 4, 12, 'текст') = 3);
  Check('список да╓ ╕ндекс 4', DlgList(D, 1, 5, 12, 4) = 4);
  Check('л╕чильник дор╕вню╓ 5', D.Count = 5, Format('%d', [D.Count]));

  WriteLn('== Межа CtlMax ==');

  DlgInit(D);
  Added := 0;
  for i := 1 to CtlMax + 5 do
    if DlgLabel(D, 0, i, 'п' + IntToStr(i)) >= 0 then
      Inc(Added);
  Check('додано не б╕льше за CtlMax', Added <= CtlMax,
    Format('%d > %d', [Added, CtlMax]));
  Check('л╕чильник не перевищу╓ CtlMax', D.Count <= CtlMax,
    Format('%d', [D.Count]));
  Check('понад межу елемент не дода╓ться', DlgLabel(D, 0, 0, 'зайве') < 0);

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
  Check('порожн╕й елемент прийма╓ться', True);

  DlgInit(D);
  DlgListAdd(D, -1, 'хибний ╕ндекс');
  Check('хибний ╕ндекс не валить програму', True);
  DlgListAdd(D, 999, 'хибний ╕ндекс');
  Check('╕ндекс поза межами не валить програму', True);

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
