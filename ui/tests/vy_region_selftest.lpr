{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самоперев╕рка областей в╕дс╕кання (vy_region).

  Кожна перев╕рка ловить конкретну регрес╕ю: без виправлення вона
  червона, з виправленням зелена.

  Запуск: vy_region_selftest --selftest }

program vy_region_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_region;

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

function RectText(const A: TRect): string;
begin
  Result := Format('[%d,%d,%d,%d]', [A.L, A.T, A.R, A.B]);
end;

function RgnText(const R: TRegion): string;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to High(R) do
    Result := Result + Format('[%d,%d,%d,%d]', [R[I].L, R[I].T, R[I].R, R[I].B]);
end;

procedure TestRects;
var
  A, B, C: TRect;
begin
  { Об╕рваний вх╕д: нульова ширина або висота не ╓ прямокутником. }
  Check('нульова ширина порожня', RectIsEmpty(MakeRect(5, 0, 5, 10)));
  Check('нульова висота порожня', RectIsEmpty(MakeRect(0, 7, 10, 7)));
  Check('в╕д''╓мна ширина порожня', RectIsEmpty(MakeRect(10, 0, 5, 10)));
  Check('в╕д''╓мна висота порожня', RectIsEmpty(MakeRect(0, 10, 10, 5)));

  { Прямокутник нап╕вв╕дкритий: правий ╕ нижн╕й кра╖ не входять. }
  A := MakeRect(0, 0, 10, 10);
  Check('л╕вий верхн╕й входить', RectContains(A, 0, 0));
  Check('правий край не входить', not RectContains(A, 10, 5));
  Check('нижн╕й край не входить', not RectContains(A, 5, 10));
  Check('останн╕й п╕ксель входить', RectContains(A, 9, 9));

  { В╕д''╓мн╕ координати: область може виходити за початок екрана. }
  A := MakeRect(-5, -5, 5, 5);
  Check('в╕д''╓мн╕ координати входять', RectContains(A, -5, -5));
  Check('нуль у в╕д''╓мн╕й област╕ входить', RectContains(A, 0, 0));

  { Перетин прямокутник╕в, що не торкаються, порожн╕й. }
  A := MakeRect(0, 0, 10, 10);
  B := MakeRect(20, 20, 30, 30);
  C := RectIntersect(A, B);
  Check('перетин далеких прямокутник╕в порожн╕й', RectIsEmpty(C), RectText(C));

  { Дотик краями да╓ порожн╕й перетин (нап╕вв╕дкритий ╕нтервал). }
  B := MakeRect(10, 0, 20, 10);
  C := RectIntersect(A, B);
  Check('дотик краями не да╓ перетину', RectIsEmpty(C), RectText(C));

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
begin
  RgnClear(R);
  Check('порожня область порожня', RgnIsEmpty(R));
  Check('площа порожньо╖ нульова', RgnArea(R) = 0);
  A := RgnBounds(R);
  Check('меж╕ порожньо╖ нульов╕',
    (A.L = 0) and (A.T = 0) and (A.R = 0) and (A.B = 0), RectText(A));

  { Додавання прямокутника. }
  RgnAddRect(R, MakeRect(0, 0, 10, 10));
  Check('площа 100', RgnArea(R) = 100, IntToStr(RgnArea(R)));
  Check('точка всередин╕', RgnContains(R, 5, 5));
  Check('точка зовн╕', not RgnContains(R, 15, 5));

  { Повторне додавання того самого не дублю╓ п╕ксел╕в. }
  RgnAddRect(R, MakeRect(0, 0, 10, 10));
  Check('повторне додавання не дублю╓', RgnArea(R) = 100, IntToStr(RgnArea(R)));

  { Додавання прямокутника, що перекрива╓ться частково. }
  RgnAddRect(R, MakeRect(5, 5, 15, 15));
  Check('об''╓днання без подв╕йного обл╕ку', RgnArea(R) = 175, IntToStr(RgnArea(R)));

  { В╕дн╕мання: в╕др╕з в╕д центру робить д╕рку. }
  RgnClear(R);
  RgnAddRect(R, MakeRect(0, 0, 10, 10));
  RgnSubtractRect(R, MakeRect(4, 4, 6, 6));
  Check('в╕дн╕мання в╕др╕зу', RgnArea(R) = 96, IntToStr(RgnArea(R)));
  Check('д╕рка не належить', not RgnContains(R, 4, 4));
  Check('край належить', RgnContains(R, 3, 3));

  { В╕дн╕мання ц╕лого лиша╓ порожню область. }
  RgnSubtractRect(R, MakeRect(-100, -100, 100, 100));
  Check('в╕дн╕мання всього', RgnIsEmpty(R), RgnText(R));

  { Зсув. }
  RgnClear(R);
  RgnAddRect(R, MakeRect(0, 0, 10, 10));
  RgnOffset(R, 5, 7);
  Check('зсув руха╓ область', RgnContains(R, 5, 7) and not RgnContains(R, 0, 0));
  A := RgnBounds(R);
  Check('меж╕ п╕сля зсуву',
    (A.L = 5) and (A.T = 7) and (A.R = 15) and (A.B = 17), RectText(A));

  { Перетин област╕ з прямокутником. }
  RgnIntersectRect(R, MakeRect(0, 0, 100, 100));
  Check('перетин з б╕льшим не зм╕ню╓', RgnArea(R) = 100, IntToStr(RgnArea(R)));
  { Область п╕сля зсуву: [5,7,15,17], площа 100. Обр╕за╓мо до x>=10, y>=10:
    лиша╓ться [10,10,15,17] - 5 на 7, тобто 35. }
  RgnIntersectRect(R, MakeRect(10, 10, 100, 100));
  Check('перетин з меншим обр╕за╓', RgnArea(R) = 35, IntToStr(RgnArea(R)));

  { Об''╓днання двох областей. }
  RgnClear(R);
  RgnClear(S);
  RgnAddRect(R, MakeRect(0, 0, 10, 10));
  RgnAddRect(S, MakeRect(5, 5, 15, 15));
  RgnUnionRegion(R, S);
  Check('об''╓днання областей', RgnArea(R) = 175, IntToStr(RgnArea(R)));

  { В╕дн╕мання област╕. }
  RgnClear(S);
  RgnAddRect(S, MakeRect(0, 0, 5, 10));
  RgnSubtractRegion(R, S);
  Check('в╕дн╕мання област╕', RgnArea(R) = 125, IntToStr(RgnArea(R)));
  Check('в╕др╕зана частина не належить', not RgnContains(R, 2, 2));
end;

var
  WantSelftest: Boolean;
  I: Integer;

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
    WriteLn('usage: vy_region_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_region: самоперев╕рка');
  TestRects;
  TestRegions;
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
