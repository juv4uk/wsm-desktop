{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самоперевірка областей відсікання (vy_region).

  Кожна перевірка ловить конкретну регресію: без виправлення вона
  червона, з виправленням зелена.

  Запуск: vy_region_selftest --selftest }

program vy_region_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_region;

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

function RectText(const A: TRect): string;
begin
  RectText := Format('[%d,%d,%d,%d]', [A.L, A.T, A.R, A.B]);
end;

function RgnText(const R: TRegion): string;
var
  I: LongInt;
begin
  RgnText := '';
  for I := 0 to R.Count - 1 do
    RgnText := RgnText + Format('[%d,%d,%d,%d]', [R.Items[I].L, R.Items[I].T, R.Items[I].R, R.Items[I].B]);
end;

procedure TestRects;
var
  A, B, C: TRect;
begin
  { Обірваний вхід: нульова ширина або висота не є прямокутником. }
  Check('нульова ширина порожня', RectIsEmpty(MakeRect(5, 0, 5, 10)), '');
  Check('нульова висота порожня', RectIsEmpty(MakeRect(0, 7, 10, 7)), '');
  Check('від''ємна ширина порожня', RectIsEmpty(MakeRect(10, 0, 5, 10)), '');
  Check('від''ємна висота порожня', RectIsEmpty(MakeRect(0, 10, 10, 5)), '');

  { Прямокутник напіввідкритий: правий і нижній краї не входять. }
  A := MakeRect(0, 0, 10, 10);
  Check('лівий верхній входить', RectContains(A, 0, 0), '');
  Check('правий край не входить', not RectContains(A, 10, 5), '');
  Check('нижній край не входить', not RectContains(A, 5, 10), '');
  Check('останній піксель входить', RectContains(A, 9, 9), '');

  { Від''ємні координати: область може виходити за початок екрана. }
  A := MakeRect(-5, -5, 5, 5);
  Check('від''ємні координати входять', RectContains(A, -5, -5), '');
  Check('нуль у від''ємній області входить', RectContains(A, 0, 0), '');

  { Перетин прямокутників, що не торкаються, порожній. }
  A := MakeRect(0, 0, 10, 10);
  B := MakeRect(20, 20, 30, 30);
  C := RectIntersect(A, B);
  Check('перетин далеких прямокутників порожній', RectIsEmpty(C), RectText(C));

  { Дотик краями дає порожній перетин (напіввідкритий інтервал). }
  B := MakeRect(10, 0, 20, 10);
  C := RectIntersect(A, B);
  Check('дотик краями не дає перетину', RectIsEmpty(C), RectText(C));

  { Частковий перетин. }
  B := MakeRect(5, 5, 15, 15);
  C := RectIntersect(A, B);
  Check('частковий перетин',
    (C.L = 5) and (C.T = 5) and (C.R = 10) and (C.B = 10), RectText(C));
end;

procedure TestRegions;
var
  R, S: TRegion;
  A: TRect;
  I: LongInt;
begin
  RgnClear(R);
  Check('порожня область порожня', RgnIsEmpty(R), '');
  Check('очищена область має нульовий лічильник', (R.Count = 0) and not R.Overflow, '');
  Check('площа порожньої нульова', RgnArea(R) = 0, '');
  A := RgnBounds(R);
  Check('межі порожньої нульові',
    (A.L = 0) and (A.T = 0) and (A.R = 0) and (A.B = 0), RectText(A));

  { Додавання прямокутника. }
  RgnAddRect(R, MakeRect(0, 0, 10, 10));
  Check('площа 100', RgnArea(R) = 100, IntToStr(RgnArea(R)));
  Check('точка всередині', RgnContains(R, 5, 5), '');
  Check('точка зовні', not RgnContains(R, 15, 5), '');

  { Повторне додавання того самого не дублює пікселів. }
  RgnAddRect(R, MakeRect(0, 0, 10, 10));
  Check('повторне додавання не дублює', RgnArea(R) = 100, IntToStr(RgnArea(R)));

  { Додавання прямокутника, що перекривається частково. }
  RgnAddRect(R, MakeRect(5, 5, 15, 15));
  Check('об''єднання без подвійного обліку', RgnArea(R) = 175, IntToStr(RgnArea(R)));

  { Віднімання: відріз від центру робить дірку. }
  RgnClear(R);
  RgnAddRect(R, MakeRect(0, 0, 10, 10));
  RgnSubtractRect(R, MakeRect(4, 4, 6, 6));
  Check('віднімання відрізу', RgnArea(R) = 96, IntToStr(RgnArea(R)));
  Check('дірка не належить', not RgnContains(R, 4, 4), '');
  Check('край належить', RgnContains(R, 3, 3), '');

  { Віднімання цілого лишає порожню область. }
  RgnSubtractRect(R, MakeRect(-100, -100, 100, 100));
  Check('віднімання всього', RgnIsEmpty(R), RgnText(R));

  { Зсув. }
  RgnClear(R);
  RgnAddRect(R, MakeRect(0, 0, 10, 10));
  RgnOffset(R, 5, 7);
  Check('зсув рухає область', RgnContains(R, 5, 7) and not RgnContains(R, 0, 0), '');
  A := RgnBounds(R);
  Check('межі після зсуву',
    (A.L = 5) and (A.T = 7) and (A.R = 15) and (A.B = 17), RectText(A));

  { Перетин області з прямокутником. }
  RgnIntersectRect(R, MakeRect(0, 0, 100, 100));
  Check('перетин з більшим не змінює', RgnArea(R) = 100, IntToStr(RgnArea(R)));
  { Область після зсуву: [5,7,15,17], площа 100. Обрізаємо до x>=10, y>=10:
    лишається [10,10,15,17] - 5 на 7, тобто 35. }
  RgnIntersectRect(R, MakeRect(10, 10, 100, 100));
  Check('перетин з меншим обрізає', RgnArea(R) = 35, IntToStr(RgnArea(R)));

  { Об''єднання двох областей. }
  RgnClear(R);
  RgnClear(S);
  RgnAddRect(R, MakeRect(0, 0, 10, 10));
  RgnAddRect(S, MakeRect(5, 5, 15, 15));
  RgnUnionRegion(R, S);
  Check('об''єднання областей', RgnArea(R) = 175, IntToStr(RgnArea(R)));

  { Віднімання області. }
  RgnClear(S);
  RgnAddRect(S, MakeRect(0, 0, 5, 10));
  RgnSubtractRegion(R, S);
  Check('віднімання області', RgnArea(R) = 125, IntToStr(RgnArea(R)));
  Check('відрізана частина не належить', not RgnContains(R, 2, 2), '');

  { Переповнення місткості не губить потрібні пікселі: область стає
    консервативним прямокутником і може намалювати зайве, але не менше. }
  RgnClear(R);
  for I := 0 to RegionMaxRects do
    RgnAddRect(R, MakeRect(I * 2, 0, I * 2 + 1, 1));
  Check('переповнення області помітне', RgnOverflowed(R), '');
  Check('переповнення зберігає перший і останній прямокутник',
    RgnContains(R, 0, 0) and RgnContains(R, RegionMaxRects * 2, 0), RgnText(R));
  Check('переповнення консервативно покриває проміжок',
    RgnContains(R, 1, 0), RgnText(R));
end;

var
  WantSelftest: Boolean;
  I: LongInt;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_region_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_region: самоперевірка');
  TestRects;
  TestRegions;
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
