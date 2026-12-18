{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_ctrl: побудова д╕алогу, м╕стк╕сть, хибн╕ ╕ндекси.

  Модуль керування не мав перев╕рок. Покрито порожн╕й д╕алог,
  посл╕довн╕сть ╕ндекс╕в, межу CtlMax = 16, додавання в список
  з хибним ╕ндексом ╕ порожн╕й список.

  Запуск: vy_ctrl_selftest --selftest }

program vy_ctrl_selftest;

{$mode objfpc}{$H+}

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
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C4#$A6#$C1#$CC#$CF#$C7' '#$A6#$C7#$CE#$CF#$D2#$D5#$A4' Tab', not DlgKey(D, kTab, 0));

  DlgInit(D);
  B := DlgButton(D, 0, 0, 10, #$E7#$C1#$D2#$C1#$DA#$C4'', 7, True);
  C := DlgCheck(D, 0, 2, #$EF#$C2#$D2#$C1#$CE#$CF'', False);
  L := DlgList(D, 0, 4, 20, 5);
  DlgListAdd(D, L, #$D0#$C5#$D2#$DB#$C9#$CA'');
  DlgListAdd(D, L, #$C4#$D2#$D5#$C7#$C9#$CA'');
  D.CancelCmd := 99;

  { Tab ходить по фокусу, Shift+Tab - назад. }
  D.Focus := 0;
  DlgKey(D, kTab, 0);
  Check('Tab '#$D0#$C5#$D2#$C5#$D7#$CF#$C4#$C9#$D4#$D8' '#$C6#$CF#$CB#$D5#$D3' '#$C4#$C1#$CC#$A6'', D.Focus = 1, IntToStr(D.Focus));
  DlgKey(D, kTab, modShift);
  Check('Shift+Tab '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$CE#$C1#$DA#$C1#$C4'', D.Focus = 0, IntToStr(D.Focus));

  { Esc поверта╓ команду скасування. }
  D.Result := -1;
  Check('Esc '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', DlgKey(D, kEsc, 0));
  Check('Esc '#$C4#$C1#$A4' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5' '#$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1'', D.Result = 99, IntToStr(D.Result));

  { Без CancelCmd Esc н╕чого не робить. }
  D.CancelCmd := -1;
  D.Result := -1;
  Check('Esc '#$C2#$C5#$DA' CancelCmd '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not DlgKey(D, kEsc, 0));
  Check('Esc '#$C2#$C5#$DA' CancelCmd '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4'', D.Result = -1, IntToStr(D.Result));

  { Ctrl ╕ Alt перехоплюються вище - д╕алог ╖х не бачить. }
  D.CancelCmd := 99;
  Check('Ctrl+'#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$A6#$C7#$CE#$CF#$D2#$D5#$A4#$D4#$D8#$D3#$D1'', not DlgKey(D, kEsc, modCtrl));
  Check('Alt+'#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$A6#$C7#$CE#$CF#$D2#$D5#$A4#$D4#$D8#$D3#$D1'', not DlgKey(D, kEsc, modAlt));

  { Enter на кнопц╕ у фокус╕ поверта╓ ╖╖ команду. }
  D.Focus := B;
  D.Result := -1;
  DlgKey(D, kEnter, 0);
  Check('Enter '#$CE#$C1' '#$CB#$CE#$CF#$D0#$C3#$A6' '#$C4#$C1#$A4' '#$A7#$A7' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5'', D.Result = 7, IntToStr(D.Result));

  { Проб╕л на прапорц╕ перемика╓ його. }
  D.Focus := C;
  D.Ctl[C].Checked := False;
  DlgKey(D, kSpace, 0);
  Check(#$D0#$D2#$CF#$C2#$A6#$CC' '#$D3#$D4#$C1#$D7#$C9#$D4#$D8' '#$D0#$D2#$C1#$D0#$CF#$D2#$C5#$C3#$D8'', D.Ctl[C].Checked);
  DlgKey(D, kSpace, 0);
  Check(#$D0#$D2#$CF#$C2#$A6#$CC' '#$DA#$CE#$A6#$CD#$C1#$A4' '#$D0#$D2#$C1#$D0#$CF#$D2#$C5#$C3#$D8'', not D.Ctl[C].Checked);

  { Стр╕лки ходять по списку. }
  D.Focus := L;
  D.Ctl[L].Sel := 0;
  DlgKey(D, kDown, 0);
  Check(#$D3#$D4#$D2#$A6#$CC#$CB#$C1' '#$D7#$CE#$C9#$DA' '#$D2#$D5#$C8#$C1#$A4' '#$D7#$C9#$C2#$A6#$D2'', D.Ctl[L].Sel = 1, IntToStr(D.Ctl[L].Sel));
  DlgKey(D, kUp, 0);
  Check(#$D3#$D4#$D2#$A6#$CC#$CB#$C1' '#$D7#$C7#$CF#$D2#$D5' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D7#$C9#$C2#$A6#$D2'', D.Ctl[L].Sel = 0, IntToStr(D.Ctl[L].Sel));
  { За межу не виходить. }
  DlgKey(D, kUp, 0);
  Check(#$D7#$C9#$DD#$C5' '#$D0#$C5#$D2#$DB#$CF#$C7#$CF' '#$D2#$D1#$C4#$CB#$C1' '#$CE#$C5' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8'', D.Ctl[L].Sel = 0, IntToStr(D.Ctl[L].Sel));
end;


procedure TestDoubleClick;
var
  D: TDialog;
  L, B: LongInt;
begin
  { Кл╕к поза списком не ма╓ активувати кнопку. }
  DlgInit(D);
  B := DlgButton(D, 0, 20, 10, #$E7#$C1#$D2#$C1#$DA#$C4'', 5, True);
  L := DlgList(D, 0, 0, 20, 5);
  DlgListAdd(D, L, #$D0#$C5#$D2#$DB#$C9#$CA'');
  D.Result := -1;
  Check(#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C9#$CA' '#$CB#$CC#$A6#$CB' '#$D0#$CF#$DA#$C1' '#$D3#$D0#$C9#$D3#$CB#$CF#$CD' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D2#$CF#$C2#$C9#$D4#$D8'',
    not DlgDouble(D, 15, 25));
  Check(#$A6' '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4'', D.Result = -1, IntToStr(D.Result));

  { Кл╕к усередин╕ списку активу╓ кнопку за замовчуванням. }
  D.Result := -1;
  Check(#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C9#$CA' '#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$D3#$D0#$C9#$D3#$CB#$D5' '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'', DlgDouble(D, 5, 2));
  Check(#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' - '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$CB#$CE#$CF#$D0#$CB#$C9' '#$DA#$C1' '#$DA#$C1#$CD#$CF#$D7#$DE#$D5#$D7#$C1#$CE#$CE#$D1#$CD'', D.Result = 5,
    IntToStr(D.Result));

  { Без кнопки за замовчуванням подв╕йний кл╕к н╕чого не да╓. }
  DlgInit(D);
  L := DlgList(D, 0, 0, 20, 5);
  DlgListAdd(D, L, #$D0#$C5#$D2#$DB#$C9#$CA'');
  DlgButton(D, 0, 20, 10, #$E7#$C1#$D2#$C1#$DA#$C4'', 5, False);
  D.Result := -1;
  Check(#$C2#$C5#$DA' '#$CB#$CE#$CF#$D0#$CB#$C9' '#$DA#$C1' '#$DA#$C1#$CD#$CF#$D7#$DE#$D5#$D7#$C1#$CE#$CE#$D1#$CD' - '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', not DlgDouble(D, 5, 2));
  Check(#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$D7#$D3#$D1'', D.Result = -1, IntToStr(D.Result));

  { Межа: правий край списку не входить у нього. }
  DlgInit(D);
  L := DlgList(D, 0, 0, 20, 5);
  DlgListAdd(D, L, #$D0#$C5#$D2#$DB#$C9#$CA'');
  DlgButton(D, 0, 20, 10, #$E7#$C1#$D2#$C1#$DA#$C4'', 5, True);
  Check(#$CB#$CC#$A6#$CB' '#$CE#$C1' '#$D0#$D2#$C1#$D7#$CF#$CD#$D5' '#$CB#$D2#$C1#$A7' '#$D0#$CF#$DA#$C1' '#$D3#$D0#$C9#$D3#$CB#$CF#$CD'', not DlgDouble(D, 20, 2));
  Check(#$CB#$CC#$A6#$CB' '#$CE#$C1' '#$CC#$A6#$D7#$CF#$CD#$D5' '#$CB#$D2#$C1#$A7' '#$D7#$C8#$CF#$C4#$C9#$D4#$D8'', DlgDouble(D, 0, 2));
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
  Check(#$D0#$C5#$D2#$DB#$C9#$CA' '#$D7#$C9#$CB#$CC#$C9#$CB' '#$D7#$A6#$C4#$C4#$C1#$A4' '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4'', Got = 42, IntToStr(Got));
  Check(#$C4#$D2#$D5#$C7#$C9#$CA' '#$D7#$C9#$CB#$CC#$C9#$CB' '#$C4#$C1#$A4' -1', DlgTakeResult(D) = -1);

  D.Result := -1;
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' -1', DlgTakeResult(D) = -1);

  D.Result := 0;
  Got := DlgTakeResult(D);
  Check(#$CE#$D5#$CC#$D8' '#$D7#$A6#$C4#$C4#$C1#$A4#$D4#$D8#$D3#$D1' '#$D1#$CB' '#$CE#$D5#$CC#$D8'', Got = 0, IntToStr(Got));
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
  Check(#$CB#$C1#$D2#$C5#$D4#$CB#$C1' '#$CE#$C1' '#$D0#$CF#$DE#$C1#$D4#$CB#$D5' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$D0#$CF#$DE#$C1#$D4#$CF#$CB' '#$D2#$D1#$C4#$CB#$C1'', FirstByte = 1);
  Check(#$CB#$C1#$D2#$C5#$D4#$CB#$C1' '#$CE#$C1' '#$D0#$CF#$DE#$C1#$D4#$CB#$D5' '#$CD#$C1#$A4' '#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' '#$DA#$D3#$D5#$D7'', CaretX = 0);
  Check(#$D7#$C9#$C4#$C9#$CD#$C9#$CA' '#$C6#$D2#$C1#$C7#$CD#$C5#$CE#$D4' '#$CE#$C5' '#$DB#$C9#$D2#$DB#$C9#$CA' '#$DA#$C1' '#$D0#$CF#$CC#$C5'',
    TextWidth(Copy(D.Ctl[Idx].Text, FirstByte, ByteCount)) <= MaxW);

  { Каретка всередин╕ видимого преф╕кса не прилипа╓ до правого краю. }
  D.Ctl[Idx].Caret := 2;
  DlgFieldViewport(D.Ctl[Idx], FirstByte, ByteCount, CaretX);
  Check(#$D2#$C1#$CE#$CE#$D1' '#$CB#$C1#$D2#$C5#$D4#$CB#$C1' '#$CE#$C5' '#$DA#$D3#$D5#$D7#$C1#$A4' '#$CC#$A6#$D7#$C9#$CA' '#$CB#$D2#$C1#$CA'', FirstByte = 1);
  Check(#$D2#$C1#$CE#$CE#$D1' '#$CB#$C1#$D2#$C5#$D4#$CB#$C1' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$CC#$A6#$D7#$A6#$DB#$C5' '#$D0#$D2#$C1#$D7#$CF#$C7#$CF' '#$CB#$D2#$C1#$C0'', CaretX < MaxW);
  Check(#$DA#$D3#$D5#$D7' '#$CB#$C1#$D2#$C5#$D4#$CB#$C9' '#$C4#$CF#$D2#$A6#$D7#$CE#$C0#$A4' '#$DB#$C9#$D2#$C9#$CE#$A6' '#$D7#$C9#$C4#$C9#$CD#$CF#$C7#$CF' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3#$C1'',
    CaretX = TextWidth(Copy(D.Ctl[Idx].Text, FirstByte,
      D.Ctl[Idx].Caret - FirstByte + 1)));

  { П╕зня каретка зсува╓ л╕вий край, але лиша╓ться у видимому фрагмент╕. }
  D.Ctl[Idx].Caret := 12;
  DlgFieldViewport(D.Ctl[Idx], FirstByte, ByteCount, CaretX);
  Check(#$D3#$C5#$D2#$C5#$C4#$CE#$D1' '#$CB#$C1#$D2#$C5#$D4#$CB#$C1' '#$D0#$D2#$CF#$CB#$D2#$D5#$DE#$D5#$A4' '#$CC#$A6#$D7#$C9#$CA' '#$CB#$D2#$C1#$CA'', FirstByte > 1);
  Check(#$D3#$C5#$D2#$C5#$C4#$CE#$D1' '#$CB#$C1#$D2#$C5#$D4#$CB#$C1' '#$D7#$D3#$C5#$D2#$C5#$C4#$C9#$CE#$A6' '#$D7#$C9#$C4#$C9#$CD#$CF#$C7#$CF' '#$C6#$D2#$C1#$C7#$CD#$C5#$CE#$D4#$C1'',
    (FirstByte - 1 <= D.Ctl[Idx].Caret) and
    (D.Ctl[Idx].Caret <= FirstByte + ByteCount - 1));
  Check(#$DA#$D3#$D5#$D7' '#$D3#$C5#$D2#$C5#$C4#$CE#$D8#$CF#$A7' '#$CB#$C1#$D2#$C5#$D4#$CB#$C9' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3#$CF#$CD'',
    CaretX = TextWidth(Copy(D.Ctl[Idx].Text, FirstByte,
      D.Ctl[Idx].Caret - FirstByte + 1)));
  Check(#$D3#$C5#$D2#$C5#$C4#$CE#$A6#$CA' '#$C6#$D2#$C1#$C7#$CD#$C5#$CE#$D4' '#$D7#$CD#$A6#$DD#$C1#$A4#$D4#$D8#$D3#$D1' '#$D5' '#$D0#$CF#$CC#$C5'',
    TextWidth(Copy(D.Ctl[Idx].Text, FirstByte, ByteCount)) <= MaxW);

  { Наприк╕нц╕ рядка показу╓ться суф╕кс, а не початок без каретки. }
  D.Ctl[Idx].Caret := Length(D.Ctl[Idx].Text);
  DlgFieldViewport(D.Ctl[Idx], FirstByte, ByteCount, CaretX);
  Check(#$CB#$A6#$CE#$C3#$C5#$D7#$C1' '#$CB#$C1#$D2#$C5#$D4#$CB#$C1' '#$D0#$D2#$CF#$CB#$D2#$D5#$DE#$D5#$A4' '#$C4#$CF' '#$D3#$D5#$C6#$A6#$CB#$D3#$C1'', FirstByte > 1);
  Check(#$CB#$A6#$CE#$C3#$C5#$D7#$C9#$CA' '#$C2#$C1#$CA#$D4' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7#$C9#$C4#$C9#$CD#$C9#$CD'',
    FirstByte + ByteCount = Length(D.Ctl[Idx].Text) + 1);
  Check(#$CB#$A6#$CE#$C3#$C5#$D7#$C1' '#$CB#$C1#$D2#$C5#$D4#$CB#$C1' '#$D7#$CD#$A6#$DD#$C1#$A4#$D4#$D8#$D3#$D1' '#$D5' '#$D0#$CF#$CC#$C5'', CaretX <= MaxW);

  { Видимий UTF-8-фрагмент почина╓ться й зак╕нчу╓ться на межах символ╕в. }
  D.Ctl[Idx].Text := #$C1#$C2#$D7#$C7#$C4#$C5#$D6#$DA#$C9#$CA#$CB#$CC#$CD#$CE#$CF#$D0#$D2'';
  D.Ctl[Idx].Caret := Length(D.Ctl[Idx].Text);
  DlgFieldViewport(D.Ctl[Idx], FirstByte, ByteCount, CaretX);
  P := 1;
  while P < FirstByte do
    NextCodePoint(D.Ctl[Idx].Text, P);
  Check('UTF-8-'#$C6#$D2#$C1#$C7#$CD#$C5#$CE#$D4' '#$D0#$CF#$DE#$C9#$CE#$C1#$A4#$D4#$D8#$D3#$D1' '#$CE#$C1' '#$CD#$C5#$D6#$A6' '#$D3#$C9#$CD#$D7#$CF#$CC#$D5'', P = FirstByte);
  EndByte := FirstByte + ByteCount;
  while P < EndByte do
    NextCodePoint(D.Ctl[Idx].Text, P);
  Check('UTF-8-'#$C6#$D2#$C1#$C7#$CD#$C5#$CE#$D4' '#$DA#$C1#$CB#$A6#$CE#$DE#$D5#$A4#$D4#$D8#$D3#$D1' '#$CE#$C1' '#$CD#$C5#$D6#$A6' '#$D3#$C9#$CD#$D7#$CF#$CC#$D5'', P = EndByte);
  Check('UTF-8-'#$C6#$D2#$C1#$C7#$CD#$C5#$CE#$D4' '#$D7#$CD#$A6#$DD#$C1#$A4#$D4#$D8#$D3#$D1' '#$D5' '#$D0#$CF#$CC#$C5'',
    TextWidth(Copy(D.Ctl[Idx].Text, FirstByte, ByteCount)) <= MaxW);

  { Реальне малювання ставить каретку за т╕╓ю самою видимою координатою. }
  FrameInit(F, 32, 20);
  DlgPaint(F, 0, 0, D, True);
  Check(#$CB#$C1#$C4#$D2' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$CB#$C1#$D2#$C5#$D4#$CB#$D5' '#$D7' '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$A6' '#$D7#$C9#$C4#$C9#$CD#$CF#$C7#$CF' '#$C6#$D2#$C1#$C7#$CD#$C5#$CE#$D4#$C1'',
    FrameGet(F, D.Ctl[Idx].X + 3 + CaretX, D.Ctl[Idx].Y + 2));
end;

procedure TestVisibleRows;
var
  C: TControl;
begin
  FillChar(C, SizeOf(C), 0);
  { М╕н╕мум один рядок за будь-яко╖ висоти. }
  C.H := 0;
  Check(#$CE#$D5#$CC#$D8#$CF#$D7#$C1' '#$D7#$C9#$D3#$CF#$D4#$C1' '#$C4#$C1#$A4' '#$CF#$C4#$C9#$CE' '#$D2#$D1#$C4#$CF#$CB'', VisibleRows(C) = 1,
    IntToStr(VisibleRows(C)));
  C.H := 2;
  Check(#$D7#$C9#$D3#$CF#$D4#$C1' 2 '#$C4#$C1#$A4' '#$CF#$C4#$C9#$CE' '#$D2#$D1#$C4#$CF#$CB'', VisibleRows(C) = 1, IntToStr(VisibleRows(C)));
  C.H := 11;
  Check(#$D7#$C9#$D3#$CF#$D4#$C1' 11 '#$C4#$C1#$A4' '#$CF#$C4#$C9#$CE' '#$D2#$D1#$C4#$CF#$CB'', VisibleRows(C) = 1,
    IntToStr(VisibleRows(C)));

  { Дал╕ л╕н╕йно: (H - 2) div 10. }
  { (12 - 2) div 10 = 1: другий рядок почина╓ться лише з висоти 22. }
  C.H := 12;
  Check(#$D7#$C9#$D3#$CF#$D4#$C1' 12 '#$C4#$C1#$A4' '#$CF#$C4#$C9#$CE' '#$D2#$D1#$C4#$CF#$CB'', VisibleRows(C) = 1,
    IntToStr(VisibleRows(C)));
  C.H := 22;
  Check(#$D7#$C9#$D3#$CF#$D4#$C1' 22 '#$C4#$C1#$A4' '#$C4#$D7#$C1' '#$D2#$D1#$C4#$CB#$C9'', VisibleRows(C) = 2,
    IntToStr(VisibleRows(C)));
  C.H := 32;
  Check(#$D7#$C9#$D3#$CF#$D4#$C1' 32 '#$C4#$C1#$A4' '#$D4#$D2#$C9' '#$D2#$D1#$C4#$CB#$C9'', VisibleRows(C) = 3,
    IntToStr(VisibleRows(C)));
  C.H := 102;
  Check(#$D7#$C9#$D3#$CF#$D4#$C1' 102 '#$C4#$C1#$A4' '#$C4#$C5#$D3#$D1#$D4#$D8' '#$D2#$D1#$C4#$CB#$A6#$D7'', VisibleRows(C) = 10,
    IntToStr(VisibleRows(C)));

  { Рамка з'╖да╓ два п╕ксел╕, ╕ це не ма╓ зникати. }
  C.H := 100;
  Check(#$D7#$C9#$D3#$CF#$D4#$C1' 100 '#$C4#$C1#$A4' '#$C4#$C5#$D7''''#$D1#$D4#$D8', '#$C1' '#$CE#$C5' '#$C4#$C5#$D3#$D1#$D4#$D8'', VisibleRows(C) = 9,
    IntToStr(VisibleRows(C)));
end;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_ctrl_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== '#$F0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C4#$A6#$C1#$CC#$CF#$C7' ==');

  DlgInit(D);
  Check(#$D0#$A6#$D3#$CC#$D1' '#$A6#$CE#$A6#$C3#$A6#$C1#$CC#$A6#$DA#$C1#$C3#$A6#$A7' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$A6#$D7' '#$CE#$C5#$CD#$C1#$A4'', D.Count = 0,
    Format('%d', [D.Count]));
  Check(#$C6#$CF#$CB#$D5#$D3#$D5' '#$CE#$C5#$CD#$C1#$A4'', D.Focus = -1, Format('%d', [D.Focus]));

  TestKeys;
  TestDoubleClick;
  TestVisibleRows;
  TestFieldViewport;
  TestTakeResult;

  WriteLn('== '#$F0#$CF#$D3#$CC#$A6#$C4#$CF#$D7#$CE#$A6#$D3#$D4#$D8' '#$A6#$CE#$C4#$C5#$CB#$D3#$A6#$D7' ==');

  DlgInit(D);
  Check(#$CE#$C1#$D0#$C9#$D3' '#$C4#$C1#$A4' '#$A6#$CE#$C4#$C5#$CB#$D3' 0', DlgLabel(D, 1, 1, #$EE#$C1#$D0#$C9#$D3'') = 0);
  Check(#$CB#$CE#$CF#$D0#$CB#$C1' '#$C4#$C1#$A4' '#$A6#$CE#$C4#$C5#$CB#$D3' 1', DlgButton(D, 1, 2, 10, #$E7#$C1#$D2#$C1#$DA#$C4'', 1, True) = 1);
  Check(#$D0#$D2#$C1#$D0#$CF#$D2#$C5#$C3#$D8' '#$C4#$C1#$A4' '#$A6#$CE#$C4#$C5#$CB#$D3' 2', DlgCheck(D, 1, 3, #$EF#$C2#$D2#$C1#$CE#$CF'', False) = 2);
  Check(#$D0#$CF#$CC#$C5' '#$C4#$C1#$A4' '#$A6#$CE#$C4#$C5#$CB#$D3' 3', DlgField(D, 1, 4, 12, #$D4#$C5#$CB#$D3#$D4'') = 3);
  Check(#$D3#$D0#$C9#$D3#$CF#$CB' '#$C4#$C1#$A4' '#$A6#$CE#$C4#$C5#$CB#$D3' 4', DlgList(D, 1, 5, 12, 4) = 4);
  Check(#$CC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB' '#$C4#$CF#$D2#$A6#$D7#$CE#$C0#$A4' 5', D.Count = 5, Format('%d', [D.Count]));

  WriteLn('== '#$ED#$C5#$D6#$C1' CtlMax ==');

  DlgInit(D);
  Added := 0;
  for i := 1 to CtlMax + 5 do
    if DlgLabel(D, 0, i, #$D0'' + IntToStr(i)) >= 0 then
      Inc(Added);
  Check(#$C4#$CF#$C4#$C1#$CE#$CF' '#$CE#$C5' '#$C2#$A6#$CC#$D8#$DB#$C5' '#$DA#$C1' CtlMax', Added <= CtlMax,
    Format('%d > %d', [Added, CtlMax]));
  Check(#$CC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D7#$C9#$DD#$D5#$A4' CtlMax', D.Count <= CtlMax,
    Format('%d', [D.Count]));
  Check(#$D0#$CF#$CE#$C1#$C4' '#$CD#$C5#$D6#$D5' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4' '#$CE#$C5' '#$C4#$CF#$C4#$C1#$A4#$D4#$D8#$D3#$D1'', DlgLabel(D, 0, 0, #$DA#$C1#$CA#$D7#$C5'') < 0);

  WriteLn('== '#$F3#$D0#$C9#$D3#$CF#$CB' ==');

  DlgInit(D);
  Idx := DlgList(D, 1, 1, 20, 5);
  Check(#$D3#$D0#$C9#$D3#$CF#$CB' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', Idx >= 0);
  DlgListAdd(D, Idx, #$D0#$C5#$D2#$DB#$C9#$CA'');
  DlgListAdd(D, Idx, #$C4#$D2#$D5#$C7#$C9#$CA'');
  Check(#$C4#$CF#$C4#$C1#$D7#$C1#$CE#$CE#$D1' '#$D7' '#$D3#$D0#$C9#$D3#$CF#$CB' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);

  DlgInit(D);
  Idx := DlgList(D, 1, 1, 20, 5);
  DlgListAdd(D, Idx, '');
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', True);

  DlgInit(D);
  DlgListAdd(D, -1, #$C8#$C9#$C2#$CE#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3'');
  Check(#$C8#$C9#$C2#$CE#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);
  DlgListAdd(D, 999, #$C8#$C9#$C2#$CE#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3'');
  Check(#$A6#$CE#$C4#$C5#$CB#$D3' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
