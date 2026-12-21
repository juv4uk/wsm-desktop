{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самоперевірка розкладок клавіатури (vy_layout).

  Кожна перевірка ловить конкретну регресію: без виправлення вона
  червона, з виправленням зелена.

  Запуск: vy_layout_selftest --selftest }

program vy_layout_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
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
  { Хибний вхід: індекс поза межами не має повертати назву реальної розкладки. }
  Check('індекс поза межами не ENG і не УКР',
    (LayoutName(-1) <> 'ENG') and (LayoutName(-1) <> 'УКР'), LayoutName(-1));
  Check('великий індекс не ENG і не УКР',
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
  Check('повне коло повертає початкову', LayoutCur = Start, IntToStr(LayoutCur));

  { Один крок змінює розкладку, якщо розкладок більше однієї. }
  LayoutToggle;
  Check('крок змінює розкладку', LayoutCur <> Start, IntToStr(LayoutCur));
  LayoutToggle;
  Check('після двох кроків знову початкова', LayoutCur = Start, IntToStr(LayoutCur));
end;

procedure TestKeyText;
begin
  { Ctrl і Alt глушать друк: сполучення мають працювати за фізичною клавішею
    в будь-якій розкладці. }
  Check('Ctrl глушить друк', KeyText(LayoutUs, Ord('a'), modCtrl) = '',
    KeyText(LayoutUs, Ord('a'), modCtrl));
  Check('Alt глушить друк', KeyText(LayoutUs, Ord('a'), modAlt) = '',
    KeyText(LayoutUs, Ord('a'), modAlt));
  Check('Ctrl+Shift теж глушить', KeyText(LayoutUk, Ord('a'), modCtrl or modShift) = '',
    KeyText(LayoutUk, Ord('a'), modCtrl or modShift));

  { Хибний вхід: невідома розкладка не має друкувати нічого.
    Без охорони KeyText мовчки працював як US - та сама вада, що
    була в LayoutName. }
  Check('невідома розкладка не друкує', KeyText(-1, Ord('a'), 0) = '',
    KeyText(-1, Ord('a'), 0));
  Check('великий індекс розкладки не друкує', KeyText(99, Ord('a'), 0) = '',
    KeyText(99, Ord('a'), 0));

  { США: мала літера без Shift, велика з Shift. }
  Check('US a без Shift', KeyText(LayoutUs, Ord('a'), 0) = 'a', KeyText(LayoutUs, Ord('a'), 0));
  Check('US a з Shift', KeyText(LayoutUs, Ord('a'), modShift) = 'A',
    KeyText(LayoutUs, Ord('a'), modShift));

  { Українська: та сама фізична клавіша дає кирилицю. }
  Check('УКР a без Shift не латинська', KeyText(LayoutUk, Ord('a'), 0) <> 'a',
    KeyText(LayoutUk, Ord('a'), 0));
  Check('УКР a без Shift не порожня', KeyText(LayoutUk, Ord('a'), 0) <> '',
    KeyText(LayoutUk, Ord('a'), 0));
  Check('УКР a з Shift відрізняється від без Shift',
    KeyText(LayoutUk, Ord('a'), modShift) <> KeyText(LayoutUk, Ord('a'), 0),
    KeyText(LayoutUk, Ord('a'), modShift));

  { Клавіші без друку. }
  Check('Tab нічого не друкує', KeyText(LayoutUs, kTab, 0) = '');
  Check('стрілка нічого не друкує', KeyText(LayoutUs, kLeft, 0) = '');
  Check('F1 нічого не друкує', KeyText(LayoutUs, kF1, 0) = '');
end;

procedure TestFpByte;
var
  B: LongInt;
  S: string;
begin
  B := FpByteOfText('a');
  Check('ASCII a зберігає слот', B = Ord('a'), IntToStr(B));
  B := FpByteOfText('Z');
  Check('ASCII Z зберігає слот', B = Ord('Z'), IntToStr(B));
  B := FpByteOfText('');
  Check('порожній рядок не має слота', B = 0, IntToStr(B));
  { Кириличні кодові точки мають стабільні слоти драйвера. }
  S := 'ф';
  B := FpByteOfText(S);
  Check('UTF-8 ф відповідає слоту $E9', B = $E9, IntToStr(B));
  S := 'Ф';
  B := FpByteOfText(S);
  Check('UTF-8 Ф відповідає слоту $98', B = $98, IntToStr(B));
  S := 'фі';
  B := FpByteOfText(S);
  Check('два кодові знаки не мають одного слота', B = 0, IntToStr(B));
  S := #$D0;
  B := FpByteOfText(S);
  Check('обірвана UTF-8 послідовність відхиляється', B = 0, IntToStr(B));
end;

var
  WantSelftest: Boolean;
  I: Integer;

{ Межі: жодна експортована функція не має мовчки поводитись як
  валідний вхід. Саме ця форма двічі дала баг - LayoutName і KeyText
  на невідомій розкладці повертали 'ENG' і латинські літери. }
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
    Check(Format('розкладка %d не називається ENG', [BadLayouts[I]]),
      Name <> 'ENG', Name);
    Check(Format('розкладка %d не називається УКР', [BadLayouts[I]]),
      Name <> 'УКР', Name);

    for J := Ord('a') to Ord('z') do
    begin
      Text := KeyText(BadLayouts[I], J, 0);
      if Text <> '' then
        Break;
    end;
    Check(Format('розкладка %d не друкує жодної латинської літери',
      [BadLayouts[I]]), Text = '', Text);
  end;

  { LayoutToggle мусить лишати стан у межах - інакше наступний виклик
    LayoutName отримає індекс, якого не існує. }
  Toggled := True;
  for I := 1 to 4 * LayoutCount do
  begin
    LayoutToggle;
    if (LayoutCur < 0) or (LayoutCur >= LayoutCount) then
      Toggled := False;
  end;
  Check('LayoutToggle не виводить стан за межі', Toggled,
    IntToStr(LayoutCur));
end;


begin
  DefaultSystemCodePage := 65001;
  SetMultiByteConversionCodePage(65001);
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_layout_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_layout: самоперевірка');
  TestNames;
  TestToggle;
  TestKeyText;
  TestFpByte;
  TestBoundaries;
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
