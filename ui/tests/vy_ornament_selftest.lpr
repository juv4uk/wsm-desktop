{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперевірка орнаменту SENS (ui/src/vy_ornament.pas).

  Орнамент це відображення SENS-програми на площину: трити за основою 3
  в трикутній спіралі від центру назовні. Дані лежать у генерованому
  vy_ornament_data.inc, тож людина їх не читає.

  Перевіряємо не "чи гарна картинка", а інваріанти відображення:

    - сторона парна й додатна (інакше центр не має цілої точки);
    - кожен трит у межах 0..2 - іншого значення не існує;
    - точка поза стороною дає OrnWhite, а не сміття;
    - відображення детерміноване;
    - площина повторюється з періодом 2 * Side (це видно з Reflect:
      M := V mod (2 * Period));
    - Count не перевищує Side * Side - інакше індекс вийшов би за дані.
}

program vy_ornament_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_ornament;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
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
  SectorCapacity: Int64;
begin
  Side := OrnamentSide;
  Count := OrnamentTritCount;
  SectorCapacity := Int64(Side div 2) * (Int64(Side div 2) + 1) div 2;
  Check('сторона додатна', Side > 0, IntToStr(Side));
  Check('сторона парна', (Side mod 2) = 0, IntToStr(Side));
  Check('тритів більше нуля', Count > 0, IntToStr(Count));
  Check('тритів уміщаються в трикутному секторі',
    Int64(Count) <= SectorCapacity,
    Format('%d > %d', [Count, SectorCapacity]));
end;

procedure TestOutside;
var
  Side: LongInt;
begin
  Side := OrnamentSide;
  Check('ліворуч поза межами - білий', OrnamentTritAt(-1, 0) = OrnWhite, '');
  Check('вгорі поза межами - білий', OrnamentTritAt(0, -1) = OrnWhite, '');
  Check('праворуч поза межами - білий', OrnamentTritAt(Side, 0) = OrnWhite, '');
  Check('внизу поза межами - білий', OrnamentTritAt(0, Side) = OrnWhite, '');
  Check('далеко поза межами - білий', OrnamentTritAt(100000, 100000) = OrnWhite, '');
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

procedure TestTrailingPaddingWhite;
var
  Side, Count, X, Y, Checked, Bad: LongInt;
  DX, DY, Hi, Lo, Row, Col, Index: Int64;
begin
  Side := OrnamentSide;
  Count := OrnamentTritCount;
  Checked := 0;
  Bad := 0;
  for Y := 0 to Side - 1 do
    for X := 0 to Side - 1 do
    begin
      { Незалежно визначаємо номер позиції трикутного сектора для точки. }
      DX := Abs(2 * Int64(X) + 1 - Side);
      DY := Abs(2 * Int64(Y) + 1 - Side);
      if DX > DY then
      begin
        Hi := DX;
        Lo := DY;
      end
      else
      begin
        Hi := DY;
        Lo := DX;
      end;
      Row := (Hi - 1) div 2;
      Col := (Lo - 1) div 2;
      Index := Row * (Row + 1) div 2 + Col;

      if Index >= Count then
      begin
        Inc(Checked);
        if OrnamentTritAt(X, Y) <> OrnWhite then
          Inc(Bad);
      end;
    end;
  Check('у трикутному секторі є хвіст після останнього триту',
    Checked > 0, IntToStr(Checked));
  Check('усі позиції хвоста білі', Bad = 0, IntToStr(Bad));
end;

procedure TestDeterministic;
var
  Side, X, Y, Index, Bad: LongInt;
  FirstPass: array of LongInt;
begin
  Side := OrnamentSide;
  SetLength(FirstPass, Side * Side);
  Index := 0;
  for Y := 0 to Side - 1 do
    for X := 0 to Side - 1 do
    begin
      FirstPass[Index] := OrnamentTritAt(X, Y);
      Inc(Index);
    end;

  Bad := 0;
  Index := 0;
  for Y := 0 to Side - 1 do
    for X := 0 to Side - 1 do
    begin
      if FirstPass[Index] <> OrnamentTritAt(X, Y) then
        Inc(Bad);
      Inc(Index);
    end;
  Check('повторний прохід дає ті самі трити', Bad = 0, IntToStr(Bad));
end;

procedure TestWorldPeriod;
var
  Side, OX, OY, BadX, BadY: LongInt;
begin
  Side := OrnamentSide;
  BadX := 0;
  BadY := 0;
  for OY := -Side to Side do
    for OX := -Side to Side do
    begin
      if OrnamentTritWorld(OX, OY) <> OrnamentTritWorld(OX + 2 * Side, OY) then
        Inc(BadX);
      if OrnamentTritWorld(OX, OY) <> OrnamentTritWorld(OX, OY + 2 * Side) then
        Inc(BadY);
    end;
  Check('горизонтальна площина повторюється з періодом 2 * Side',
    BadX = 0, IntToStr(BadX));
  Check('вертикальна площина повторюється з періодом 2 * Side',
    BadY = 0, IntToStr(BadY));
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
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  WriteLn('vy_ornament: самоперевірка');
  TestShape;
  TestOutside;
  TestTritRange;
  TestTrailingPaddingWhite;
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
