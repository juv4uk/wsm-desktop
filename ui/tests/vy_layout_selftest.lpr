{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самоперев╕рка розкладок клав╕атури (vy_layout).

  Кожна перев╕рка ловить конкретну регрес╕ю: без виправлення вона
  червона, з виправленням зелена.

  Запуск: vy_layout_selftest --selftest }

program vy_layout_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  Check('розкладка 0 це ENG', LayoutName(LayoutUs) = 'ENG', LayoutName(LayoutUs));
  Check('розкладка 1 це УКР', LayoutName(LayoutUk) = 'УКР', LayoutName(LayoutUk));
  { Хибний вх╕д: ╕ндекс поза межами не ма╓ повертати назву реально╖ розкладки. }
  Check('╕ндекс поза межами не ENG ╕ не УКР',
    (LayoutName(-1) <> 'ENG') and (LayoutName(-1) <> 'УКР'), LayoutName(-1));
  Check('великий ╕ндекс не ENG ╕ не УКР',
    (LayoutName(99) <> 'ENG') and (LayoutName(99) <> 'УКР'), LayoutName(99));
end;

procedure TestToggle;
var
  Start, I: LongInt;
begin
  Start := LayoutCur;
  { Повний оберт мусить повернути початкову розкладку. }
  for I := 1 to LayoutCount do
    LayoutToggle;
  Check('повне коло поверта╓ початкову', LayoutCur = Start, IntToStr(LayoutCur));

  { Один крок зм╕ню╓ розкладку, якщо розкладок б╕льше одн╕╓╖. }
  LayoutToggle;
  Check('крок зм╕ню╓ розкладку', LayoutCur <> Start, IntToStr(LayoutCur));
  LayoutToggle;
  Check('п╕сля двох крок╕в знову початкова', LayoutCur = Start, IntToStr(LayoutCur));
end;

procedure TestKeyText;
begin
  { Ctrl ╕ Alt глушать друк: сполучення мають працювати за ф╕зичною клав╕шею
    в будь-як╕й розкладц╕. }
  Check('Ctrl глушить друк', KeyText(LayoutUs, Ord('a'), modCtrl) = '',
    KeyText(LayoutUs, Ord('a'), modCtrl));
  Check('Alt глушить друк', KeyText(LayoutUs, Ord('a'), modAlt) = '',
    KeyText(LayoutUs, Ord('a'), modAlt));
  Check('Ctrl+Shift теж глушить', KeyText(LayoutUk, Ord('a'), modCtrl or modShift) = '',
    KeyText(LayoutUk, Ord('a'), modCtrl or modShift));

  { Хибний вх╕д: нев╕дома розкладка не ма╓ друкувати н╕чого.
    Без охорони KeyText мовчки працював як US - та сама вада, що
    була в LayoutName. }
  Check('нев╕дома розкладка не друку╓', KeyText(-1, Ord('a'), 0) = '',
    KeyText(-1, Ord('a'), 0));
  Check('великий ╕ндекс розкладки не друку╓', KeyText(99, Ord('a'), 0) = '',
    KeyText(99, Ord('a'), 0));

  { США: мала л╕тера без Shift, велика з Shift. }
  Check('US a без Shift', KeyText(LayoutUs, Ord('a'), 0) = 'a', KeyText(LayoutUs, Ord('a'), 0));
  Check('US a з Shift', KeyText(LayoutUs, Ord('a'), modShift) = 'A',
    KeyText(LayoutUs, Ord('a'), modShift));

  { Укра╖нська: та сама ф╕зична клав╕ша да╓ кирилицю. }
  Check('УКР a без Shift не латинська', KeyText(LayoutUk, Ord('a'), 0) <> 'a',
    KeyText(LayoutUk, Ord('a'), 0));
  Check('УКР a без Shift не порожня', KeyText(LayoutUk, Ord('a'), 0) <> '',
    KeyText(LayoutUk, Ord('a'), 0));
  Check('УКР a з Shift в╕др╕зня╓ться в╕д без Shift',
    KeyText(LayoutUk, Ord('a'), modShift) <> KeyText(LayoutUk, Ord('a'), 0),
    KeyText(LayoutUk, Ord('a'), modShift));

  { Клав╕ш╕ без друку. }
  Check('Tab н╕чого не друку╓', KeyText(LayoutUs, kTab, 0) = '');
  Check('стр╕лка н╕чого не друку╓', KeyText(LayoutUs, kLeft, 0) = '');
  Check('F1 н╕чого не друку╓', KeyText(LayoutUs, kF1, 0) = '');
end;

procedure TestFpByte;
var
  B: LongInt;
begin
  B := FpByteOfText('a');
  Check('ASCII a ма╓ байт', B = Ord('a'), IntToStr(B));
  B := FpByteOfText('Z');
  Check('ASCII Z ма╓ байт', B = Ord('Z'), IntToStr(B));
  B := FpByteOfText('');
  Check('порожн╕й рядок не ма╓ байта', B = 0, IntToStr(B));
  { Кирилиця йде слотами драйвера, не ASCII. }
  B := FpByteOfText('ф');
  Check('кирилиця ма╓ байт', B <> 0, IntToStr(B));
  Check('кирилиця не ASCII', B > 127, IntToStr(B));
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
    Check(Format('розкладка %d не назива╓ться ENG', [BadLayouts[I]]),
      Name <> 'ENG', Name);
    Check(Format('розкладка %d не назива╓ться УКР', [BadLayouts[I]]),
      Name <> 'УКР', Name);

    for J := Ord('a') to Ord('z') do
    begin
      Text := KeyText(BadLayouts[I], J, 0);
      if Text <> '' then
        Break;
    end;
    Check(Format('розкладка %d не друку╓ жодно╖ латинсько╖ л╕тери',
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
  Check('LayoutToggle не виводить стан за меж╕', Toggled,
    IntToStr(LayoutCur));
end;


begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_layout_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_layout: самоперев╕рка');
  TestNames;
  TestToggle;
  TestKeyText;
  TestFpByte;
  TestBoundaries;
  WriteLn;
  WriteLn(Format('Перев╕рок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('╢ невдач╕');
    Halt(1);
  end;
  WriteLn('ус╕ перев╕рки пройдено');
  Halt(0);
end.
