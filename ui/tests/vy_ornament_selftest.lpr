{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперевірка орнаменту SENS (ui/src/vy_ornament.pas).

  Орнамент це відображення SENS-програми на площину: трити за основою 3
  в трикутній спіралі від центру назовні. Дані лежать у генерованому
  vy_ornament_data.inc, тож людина їх не читає.

  Перевіряємо не «чи гарна картинка», а інваріанти відображення:

    - сторона парна й додатна (інакше центр не має цілої точки);
    - кожен трит у межах 0..2 — іншого значення не існує;
    - точка поза стороною дає OrnWhite, а не сміття;
    - відображення детерміноване;
    - площина повторюється з періодом 2 * Side (це видно з Reflect:
      M := V mod (2 * Period));
    - Count не перевищує Side * Side — інакше індекс вийшов би за дані.
}

program vy_ornament_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  SysUtils, vy_ornament;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

procedure TestShape;
var
  Side, Count: LongInt;
begin
  Side := OrnamentSide;
  Count := OrnamentTritCount;
  Check('сторона додатна', Side > 0, IntToStr(Side));
  Check('сторона парна', (Side mod 2) = 0, IntToStr(Side));
  Check('тритів більше нуля', Count > 0, IntToStr(Count));
  Check('тритів не більше ніж точок', Int64(Count) <= Int64(Side) * Int64(Side),
    Format('%d > %d', [Count, Int64(Side) * Int64(Side)]));
end;

procedure TestOutside;
var
  Side: LongInt;
begin
  Side := OrnamentSide;
  Check('ліворуч поза межами — білий', OrnamentTritAt(-1, 0) = OrnWhite);
  Check('вгорі поза межами — білий', OrnamentTritAt(0, -1) = OrnWhite);
  Check('праворуч поза межами — білий', OrnamentTritAt(Side, 0) = OrnWhite);
  Check('внизу поза межами — білий', OrnamentTritAt(0, Side) = OrnWhite);
  Check('далеко поза межами — білий', OrnamentTritAt(100000, 100000) = OrnWhite);
end;

procedure TestTritRange;
var
  Side, X, Y, T, Bad: LongInt;
begin
  Side := OrnamentSide;
  Bad := 0;
  for Y := 0 to Side - 1 do
    for X := 0 to Side - 1 do
    begin
      T := OrnamentTritAt(X, Y);
      if (T < OrnBlack) or (T > OrnWhite) then
        Inc(Bad);
    end;
  Check('усі трити в межах 0..2', Bad = 0, Format('%d поза межами', [Bad]));
end;

procedure TestDeterministic;
var
  Side, X, Y, Bad: LongInt;
begin
  Side := OrnamentSide;
  Bad := 0;
  for Y := 0 to Side - 1 do
    for X := 0 to Side - 1 do
      if OrnamentTritAt(X, Y) <> OrnamentTritAt(X, Y) then
        Inc(Bad);
  Check('відображення детерміноване', Bad = 0, IntToStr(Bad));
end;

procedure TestWorldPeriod;
var
  Side, OX, OY, Bad: LongInt;
begin
  Side := OrnamentSide;
  Bad := 0;
  for OY := -Side to Side do
    for OX := -Side to Side do
      if OrnamentTritWorld(OX, OY) <> OrnamentTritWorld(OX + 2 * Side, OY) then
        Inc(Bad);
  Check('площина повторюється з періодом 2 * Side', Bad = 0, IntToStr(Bad));
end;

procedure TestWorldRange;
var
  Side, OX, OY, T, Bad: LongInt;
begin
  Side := OrnamentSide;
  Bad := 0;
  for OY := -2 * Side to 2 * Side do
    for OX := -2 * Side to 2 * Side do
    begin
      T := OrnamentTritWorld(OX, OY);
      if (T < OrnBlack) or (T > OrnWhite) then
        Inc(Bad);
    end;
  Check('світові трити в межах 0..2', Bad = 0, Format('%d поза межами', [Bad]));
end;

begin
  WriteLn('vy_ornament: самоперевірка');
  TestShape;
  TestOutside;
  TestTritRange;
  TestDeterministic;
  TestWorldPeriod;
  TestWorldRange;
  WriteLn;
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('Є невдачі');
    Halt(1);
  end;
  WriteLn('WSM_ORNAMENT_SELFTEST_OK');
  Halt(0);
end.
