{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самоперев╕рка областей в╕дс╕кання (vy_region).

  Кожна перев╕рка ловить конкретну регрес╕ю: без виправлення вона
  червона, з виправленням зелена.

  Запуск: vy_region_selftest --selftest }

program vy_region_selftest;

{$mode objfpc}{$H+}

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
  Check(#$CE#$D5#$CC#$D8#$CF#$D7#$C1' '#$DB#$C9#$D2#$C9#$CE#$C1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1'', RectIsEmpty(MakeRect(5, 0, 5, 10)));
  Check(#$CE#$D5#$CC#$D8#$CF#$D7#$C1' '#$D7#$C9#$D3#$CF#$D4#$C1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1'', RectIsEmpty(MakeRect(0, 7, 10, 7)));
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C1' '#$DB#$C9#$D2#$C9#$CE#$C1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1'', RectIsEmpty(MakeRect(10, 0, 5, 10)));
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C1' '#$D7#$C9#$D3#$CF#$D4#$C1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1'', RectIsEmpty(MakeRect(0, 10, 10, 5)));

  { Прямокутник нап╕вв╕дкритий: правий ╕ нижн╕й кра╖ не входять. }
  A := MakeRect(0, 0, 10, 10);
  Check(#$CC#$A6#$D7#$C9#$CA' '#$D7#$C5#$D2#$C8#$CE#$A6#$CA' '#$D7#$C8#$CF#$C4#$C9#$D4#$D8'', RectContains(A, 0, 0));
  Check(#$D0#$D2#$C1#$D7#$C9#$CA' '#$CB#$D2#$C1#$CA' '#$CE#$C5' '#$D7#$C8#$CF#$C4#$C9#$D4#$D8'', not RectContains(A, 10, 5));
  Check(#$CE#$C9#$D6#$CE#$A6#$CA' '#$CB#$D2#$C1#$CA' '#$CE#$C5' '#$D7#$C8#$CF#$C4#$C9#$D4#$D8'', not RectContains(A, 5, 10));
  Check(#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$D7#$C8#$CF#$C4#$C9#$D4#$D8'', RectContains(A, 9, 9));

  { В╕д''╓мн╕ координати: область може виходити за початок екрана. }
  A := MakeRect(-5, -5, 5, 5);
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$A6' '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$C9' '#$D7#$C8#$CF#$C4#$D1#$D4#$D8'', RectContains(A, -5, -5));
  Check(#$CE#$D5#$CC#$D8' '#$D5' '#$D7#$A6#$C4''''#$A4#$CD#$CE#$A6#$CA' '#$CF#$C2#$CC#$C1#$D3#$D4#$A6' '#$D7#$C8#$CF#$C4#$C9#$D4#$D8'', RectContains(A, 0, 0));

  { Перетин прямокутник╕в, що не торкаються, порожн╕й. }
  A := MakeRect(0, 0, 10, 10);
  B := MakeRect(20, 20, 30, 30);
  C := RectIntersect(A, B);
  Check(#$D0#$C5#$D2#$C5#$D4#$C9#$CE' '#$C4#$C1#$CC#$C5#$CB#$C9#$C8' '#$D0#$D2#$D1#$CD#$CF#$CB#$D5#$D4#$CE#$C9#$CB#$A6#$D7' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'', RectIsEmpty(C), RectText(C));

  { Дотик краями да╓ порожн╕й перетин (нап╕вв╕дкритий ╕нтервал). }
  B := MakeRect(10, 0, 20, 10);
  C := RectIntersect(A, B);
  Check(#$C4#$CF#$D4#$C9#$CB' '#$CB#$D2#$C1#$D1#$CD#$C9' '#$CE#$C5' '#$C4#$C1#$A4' '#$D0#$C5#$D2#$C5#$D4#$C9#$CE#$D5'', RectIsEmpty(C), RectText(C));

  { Частковий перетин. }
  B := MakeRect(5, 5, 15, 15);
  C := RectIntersect(A, B);
  Check(#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$C9#$CA' '#$D0#$C5#$D2#$C5#$D4#$C9#$CE'',
    (C.L = 5) and (C.T = 5) and (C.R = 10) and (C.B = 10), RectText(C));
end;

procedure TestRegions;
var
  R, S: TRegion;
  A: TRect;
begin
  RgnClear(R);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1'', RgnIsEmpty(R));
  Check(#$D0#$CC#$CF#$DD#$C1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$A7' '#$CE#$D5#$CC#$D8#$CF#$D7#$C1'', RgnArea(R) = 0);
  A := RgnBounds(R);
  Check(#$CD#$C5#$D6#$A6' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$A7' '#$CE#$D5#$CC#$D8#$CF#$D7#$A6'',
    (A.L = 0) and (A.T = 0) and (A.R = 0) and (A.B = 0), RectText(A));

  { Додавання прямокутника. }
  RgnAddRect(R, MakeRect(0, 0, 10, 10));
  Check(#$D0#$CC#$CF#$DD#$C1' 100', RgnArea(R) = 100, IntToStr(RgnArea(R)));
  Check(#$D4#$CF#$DE#$CB#$C1' '#$D7#$D3#$C5#$D2#$C5#$C4#$C9#$CE#$A6'', RgnContains(R, 5, 5));
  Check(#$D4#$CF#$DE#$CB#$C1' '#$DA#$CF#$D7#$CE#$A6'', not RgnContains(R, 15, 5));

  { Повторне додавання того самого не дублю╓ п╕ксел╕в. }
  RgnAddRect(R, MakeRect(0, 0, 10, 10));
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$C4#$CF#$C4#$C1#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$C4#$D5#$C2#$CC#$C0#$A4'', RgnArea(R) = 100, IntToStr(RgnArea(R)));

  { Додавання прямокутника, що перекрива╓ться частково. }
  RgnAddRect(R, MakeRect(5, 5, 15, 15));
  Check(#$CF#$C2''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$C2#$C5#$DA' '#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$CF#$C7#$CF' '#$CF#$C2#$CC#$A6#$CB#$D5'', RgnArea(R) = 175, IntToStr(RgnArea(R)));

  { В╕дн╕мання: в╕др╕з в╕д центру робить д╕рку. }
  RgnClear(R);
  RgnAddRect(R, MakeRect(0, 0, 10, 10));
  RgnSubtractRect(R, MakeRect(4, 4, 6, 6));
  Check(#$D7#$A6#$C4#$CE#$A6#$CD#$C1#$CE#$CE#$D1' '#$D7#$A6#$C4#$D2#$A6#$DA#$D5'', RgnArea(R) = 96, IntToStr(RgnArea(R)));
  Check(#$C4#$A6#$D2#$CB#$C1' '#$CE#$C5' '#$CE#$C1#$CC#$C5#$D6#$C9#$D4#$D8'', not RgnContains(R, 4, 4));
  Check(#$CB#$D2#$C1#$CA' '#$CE#$C1#$CC#$C5#$D6#$C9#$D4#$D8'', RgnContains(R, 3, 3));

  { В╕дн╕мання ц╕лого лиша╓ порожню область. }
  RgnSubtractRect(R, MakeRect(-100, -100, 100, 100));
  Check(#$D7#$A6#$C4#$CE#$A6#$CD#$C1#$CE#$CE#$D1' '#$D7#$D3#$D8#$CF#$C7#$CF'', RgnIsEmpty(R), RgnText(R));

  { Зсув. }
  RgnClear(R);
  RgnAddRect(R, MakeRect(0, 0, 10, 10));
  RgnOffset(R, 5, 7);
  Check(#$DA#$D3#$D5#$D7' '#$D2#$D5#$C8#$C1#$A4' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8'', RgnContains(R, 5, 7) and not RgnContains(R, 0, 0));
  A := RgnBounds(R);
  Check(#$CD#$C5#$D6#$A6' '#$D0#$A6#$D3#$CC#$D1' '#$DA#$D3#$D5#$D7#$D5'',
    (A.L = 5) and (A.T = 7) and (A.R = 15) and (A.B = 17), RectText(A));

  { Перетин област╕ з прямокутником. }
  RgnIntersectRect(R, MakeRect(0, 0, 100, 100));
  Check(#$D0#$C5#$D2#$C5#$D4#$C9#$CE' '#$DA' '#$C2#$A6#$CC#$D8#$DB#$C9#$CD' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4'', RgnArea(R) = 100, IntToStr(RgnArea(R)));
  { Область п╕сля зсуву: [5,7,15,17], площа 100. Обр╕за╓мо до x>=10, y>=10:
    лиша╓ться [10,10,15,17] - 5 на 7, тобто 35. }
  RgnIntersectRect(R, MakeRect(10, 10, 100, 100));
  Check(#$D0#$C5#$D2#$C5#$D4#$C9#$CE' '#$DA' '#$CD#$C5#$CE#$DB#$C9#$CD' '#$CF#$C2#$D2#$A6#$DA#$C1#$A4'', RgnArea(R) = 35, IntToStr(RgnArea(R)));

  { Об''╓днання двох областей. }
  RgnClear(R);
  RgnClear(S);
  RgnAddRect(R, MakeRect(0, 0, 10, 10));
  RgnAddRect(S, MakeRect(5, 5, 15, 15));
  RgnUnionRegion(R, S);
  Check(#$CF#$C2''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$CF#$C2#$CC#$C1#$D3#$D4#$C5#$CA'', RgnArea(R) = 175, IntToStr(RgnArea(R)));

  { В╕дн╕мання област╕. }
  RgnClear(S);
  RgnAddRect(S, MakeRect(0, 0, 5, 10));
  RgnSubtractRegion(R, S);
  Check(#$D7#$A6#$C4#$CE#$A6#$CD#$C1#$CE#$CE#$D1' '#$CF#$C2#$CC#$C1#$D3#$D4#$A6'', RgnArea(R) = 125, IntToStr(RgnArea(R)));
  Check(#$D7#$A6#$C4#$D2#$A6#$DA#$C1#$CE#$C1' '#$DE#$C1#$D3#$D4#$C9#$CE#$C1' '#$CE#$C5' '#$CE#$C1#$CC#$C5#$D6#$C9#$D4#$D8'', not RgnContains(R, 2, 2));
end;

var
  WantSelftest: Boolean;
  I: Integer;

begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_region_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_region: '#$D3#$C1#$CD#$CF#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1'');
  TestRects;
  TestRegions;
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
