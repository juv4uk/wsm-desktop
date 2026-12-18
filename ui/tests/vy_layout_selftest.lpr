{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самоперев╕рка розкладок клав╕атури (vy_layout).

  Кожна перев╕рка ловить конкретну регрес╕ю: без виправлення вона
  червона, з виправленням зелена.

  Запуск: vy_layout_selftest --selftest }

program vy_layout_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_events, vy_layout;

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

procedure TestNames;
begin
  Check(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1' 0 '#$C3#$C5' ENG', LayoutName(LayoutUs) = 'ENG', LayoutName(LayoutUs));
  Check(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1' 1 '#$C3#$C5' '#$F5#$EB#$F2'', LayoutName(LayoutUk) = #$F5#$EB#$F2'', LayoutName(LayoutUk));
  { Хибний вх╕д: ╕ндекс поза межами не ма╓ повертати назву реально╖ розкладки. }
  Check(#$A6#$CE#$C4#$C5#$CB#$D3' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$CE#$C5' ENG '#$A6' '#$CE#$C5' '#$F5#$EB#$F2'',
    (LayoutName(-1) <> 'ENG') and (LayoutName(-1) <> #$F5#$EB#$F2''), LayoutName(-1));
  Check(#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$CE#$C5' ENG '#$A6' '#$CE#$C5' '#$F5#$EB#$F2'',
    (LayoutName(99) <> 'ENG') and (LayoutName(99) <> #$F5#$EB#$F2''), LayoutName(99));
end;

procedure TestToggle;
var
  Start, I: LongInt;
begin
  Start := LayoutCur;
  { Повний оберт мусить повернути початкову розкладку. }
  for I := 1 to LayoutCount do
    LayoutToggle;
  Check(#$D0#$CF#$D7#$CE#$C5' '#$CB#$CF#$CC#$CF' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D0#$CF#$DE#$C1#$D4#$CB#$CF#$D7#$D5'', LayoutCur = Start, IntToStr(LayoutCur));

  { Один крок зм╕ню╓ розкладку, якщо розкладок б╕льше одн╕╓╖. }
  LayoutToggle;
  Check(#$CB#$D2#$CF#$CB' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$D5'', LayoutCur <> Start, IntToStr(LayoutCur));
  LayoutToggle;
  Check(#$D0#$A6#$D3#$CC#$D1' '#$C4#$D7#$CF#$C8' '#$CB#$D2#$CF#$CB#$A6#$D7' '#$DA#$CE#$CF#$D7#$D5' '#$D0#$CF#$DE#$C1#$D4#$CB#$CF#$D7#$C1'', LayoutCur = Start, IntToStr(LayoutCur));
end;

procedure TestKeyText;
begin
  { Ctrl ╕ Alt глушать друк: сполучення мають працювати за ф╕зичною клав╕шею
    в будь-як╕й розкладц╕. }
  Check('Ctrl '#$C7#$CC#$D5#$DB#$C9#$D4#$D8' '#$C4#$D2#$D5#$CB'', KeyText(LayoutUs, Ord('a'), modCtrl) = '',
    KeyText(LayoutUs, Ord('a'), modCtrl));
  Check('Alt '#$C7#$CC#$D5#$DB#$C9#$D4#$D8' '#$C4#$D2#$D5#$CB'', KeyText(LayoutUs, Ord('a'), modAlt) = '',
    KeyText(LayoutUs, Ord('a'), modAlt));
  Check('Ctrl+Shift '#$D4#$C5#$D6' '#$C7#$CC#$D5#$DB#$C9#$D4#$D8'', KeyText(LayoutUk, Ord('a'), modCtrl or modShift) = '',
    KeyText(LayoutUk, Ord('a'), modCtrl or modShift));

  { Хибний вх╕д: нев╕дома розкладка не ма╓ друкувати н╕чого.
    Без охорони KeyText мовчки працював як US - та сама вада, що
    була в LayoutName. }
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1' '#$CE#$C5' '#$C4#$D2#$D5#$CB#$D5#$A4'', KeyText(-1, Ord('a'), 0) = '',
    KeyText(-1, Ord('a'), 0));
  Check(#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C9' '#$CE#$C5' '#$C4#$D2#$D5#$CB#$D5#$A4'', KeyText(99, Ord('a'), 0) = '',
    KeyText(99, Ord('a'), 0));

  { США: мала л╕тера без Shift, велика з Shift. }
  Check('US a '#$C2#$C5#$DA' Shift', KeyText(LayoutUs, Ord('a'), 0) = 'a', KeyText(LayoutUs, Ord('a'), 0));
  Check('US a '#$DA' Shift', KeyText(LayoutUs, Ord('a'), modShift) = 'A',
    KeyText(LayoutUs, Ord('a'), modShift));

  { Укра╖нська: та сама ф╕зична клав╕ша да╓ кирилицю. }
  Check(#$F5#$EB#$F2' a '#$C2#$C5#$DA' Shift '#$CE#$C5' '#$CC#$C1#$D4#$C9#$CE#$D3#$D8#$CB#$C1'', KeyText(LayoutUk, Ord('a'), 0) <> 'a',
    KeyText(LayoutUk, Ord('a'), 0));
  Check(#$F5#$EB#$F2' a '#$C2#$C5#$DA' Shift '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1'', KeyText(LayoutUk, Ord('a'), 0) <> '',
    KeyText(LayoutUk, Ord('a'), 0));
  Check(#$F5#$EB#$F2' a '#$DA' Shift '#$D7#$A6#$C4#$D2#$A6#$DA#$CE#$D1#$A4#$D4#$D8#$D3#$D1' '#$D7#$A6#$C4' '#$C2#$C5#$DA' Shift',
    KeyText(LayoutUk, Ord('a'), modShift) <> KeyText(LayoutUk, Ord('a'), 0),
    KeyText(LayoutUk, Ord('a'), modShift));

  { Клав╕ш╕ без друку. }
  Check('Tab '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$C4#$D2#$D5#$CB#$D5#$A4'', KeyText(LayoutUs, kTab, 0) = '');
  Check(#$D3#$D4#$D2#$A6#$CC#$CB#$C1' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$C4#$D2#$D5#$CB#$D5#$A4'', KeyText(LayoutUs, kLeft, 0) = '');
  Check('F1 '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$C4#$D2#$D5#$CB#$D5#$A4'', KeyText(LayoutUs, kF1, 0) = '');
end;

procedure TestFpByte;
var
  B: LongInt;
begin
  B := FpByteOfText('a');
  Check('ASCII a '#$CD#$C1#$A4' '#$C2#$C1#$CA#$D4'', B = Ord('a'), IntToStr(B));
  B := FpByteOfText('Z');
  Check('ASCII Z '#$CD#$C1#$A4' '#$C2#$C1#$CA#$D4'', B = Ord('Z'), IntToStr(B));
  B := FpByteOfText('');
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$CD#$C1#$A4' '#$C2#$C1#$CA#$D4#$C1'', B = 0, IntToStr(B));
  { Кирилиця йде слотами драйвера, не ASCII. }
  B := FpByteOfText(#$C6'');
  Check(#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1' '#$CD#$C1#$A4' '#$C2#$C1#$CA#$D4'', B <> 0, IntToStr(B));
  Check(#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1' '#$CE#$C5' ASCII', B > 127, IntToStr(B));
end;

var
  WantSelftest: Boolean;
  I: Integer;

{ Меж╕: жодна експортована функц╕я не ма╓ мовчки поводитись як
  вал╕дний вх╕д. Саме ця форма дв╕ч╕ дала баг - LayoutName ╕ KeyText
  на нев╕дом╕й розкладц╕ повертали 'ENG' ╕ латинськ╕ л╕тери. }
procedure TestBoundaries;
const
  BadLayouts: array[0..5] of LongInt = (-3, -1, 2, 3, 99, MaxInt);
var
  I, J: LongInt;
  Name: string;
  Text: string;
  Toggled: Boolean;
begin
  for I := 0 to High(BadLayouts) do
  begin
    Name := LayoutName(BadLayouts[I]);
    Check(Format(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1' %d '#$CE#$C5' '#$CE#$C1#$DA#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1' ENG', [BadLayouts[I]]),
      Name <> 'ENG', Name);
    Check(Format(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1' %d '#$CE#$C5' '#$CE#$C1#$DA#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1' '#$F5#$EB#$F2'', [BadLayouts[I]]),
      Name <> #$F5#$EB#$F2'', Name);

    for J := Ord('a') to Ord('z') do
    begin
      Text := KeyText(BadLayouts[I], J, 0);
      if Text <> '' then
        Break;
    end;
    Check(Format(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1' %d '#$CE#$C5' '#$C4#$D2#$D5#$CB#$D5#$A4' '#$D6#$CF#$C4#$CE#$CF#$A7' '#$CC#$C1#$D4#$C9#$CE#$D3#$D8#$CB#$CF#$A7' '#$CC#$A6#$D4#$C5#$D2#$C9'',
      [BadLayouts[I]]), Text = '', Text);
  end;

  { LayoutToggle мусить лишати стан у межах - ╕накше наступний виклик
    LayoutName отрима╓ ╕ндекс, якого не ╕сну╓. }
  Toggled := True;
  for I := 1 to 4 * LayoutCount do
  begin
    LayoutToggle;
    if (LayoutCur < 0) or (LayoutCur >= LayoutCount) then
      Toggled := False;
  end;
  Check('LayoutToggle '#$CE#$C5' '#$D7#$C9#$D7#$CF#$C4#$C9#$D4#$D8' '#$D3#$D4#$C1#$CE' '#$DA#$C1' '#$CD#$C5#$D6#$A6'', Toggled,
    IntToStr(LayoutCur));
end;


begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_layout_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_layout: '#$D3#$C1#$CD#$CF#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1'');
  TestNames;
  TestToggle;
  TestKeyText;
  TestFpByte;
  TestBoundaries;
  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$CE#$C5#$D7#$C4#$C1#$DE': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$B4' '#$CE#$C5#$D7#$C4#$C1#$DE#$A6'');
    Halt(1);
  end;
  WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(0);
end.
