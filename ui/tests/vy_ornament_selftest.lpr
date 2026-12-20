{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперев╕рка орнаменту SENS (ui/src/vy_ornament.pas).

  Орнамент це в╕дображення SENS-програми на площину: трити за основою 3
  в трикутн╕й сп╕рал╕ в╕д центру назовн╕. Дан╕ лежать у генерованому
  vy_ornament_data.inc, тож людина ╖х не чита╓.

  Перев╕ря╓мо не "чи гарна картинка", а ╕нвар╕анти в╕дображення:

    - сторона парна й додатна (╕накше центр не ма╓ ц╕ло╖ точки);
    - кожен трит у межах 0..2 - ╕ншого значення не ╕сну╓;
    - точка поза стороною да╓ OrnWhite, а не см╕ття;
    - в╕дображення детерм╕новане;
    - площина повторю╓ться з пер╕одом 2 * Side (це видно з Reflect:
      M := V mod (2 * Period));
    - Count не перевищу╓ Side * Side - ╕накше ╕ндекс вийшов би за дан╕.
}

program vy_ornament_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  {$ifdef unix}cwstring,{$endif}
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
  SectorCapacity: Int64;
begin
  Side := OrnamentSide;
  Count := OrnamentTritCount;
  SectorCapacity := Int64(Side div 2) * (Int64(Side div 2) + 1) div 2;
  Check('сторона додатна', Side > 0, IntToStr(Side));
  Check('сторона парна', (Side mod 2) = 0, IntToStr(Side));
  Check('трит╕в б╕льше нуля', Count > 0, IntToStr(Count));
  Check('трит╕в ум╕щаються в трикутному сектор╕',
    Int64(Count) <= SectorCapacity,
    Format('%d > %d', [Count, SectorCapacity]));
end;

procedure TestOutside;
var
  Side: LongInt;
begin
  Side := OrnamentSide;
  Check('л╕воруч поза межами - б╕лий', OrnamentTritAt(-1, 0) = OrnWhite);
  Check('вгор╕ поза межами - б╕лий', OrnamentTritAt(0, -1) = OrnWhite);
  Check('праворуч поза межами - б╕лий', OrnamentTritAt(Side, 0) = OrnWhite);
  Check('внизу поза межами - б╕лий', OrnamentTritAt(0, Side) = OrnWhite);
  Check('далеко поза межами - б╕лий', OrnamentTritAt(100000, 100000) = OrnWhite);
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
  Check('ус╕ трити в межах 0..2', Bad = 0, Format('%d поза межами', [Bad]));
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
      { Незалежно визнача╓мо номер позиц╕╖ трикутного сектора для точки. }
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
  Check('у трикутному сектор╕ ╓ хв╕ст п╕сля останнього триту',
    Checked > 0, IntToStr(Checked));
  Check('ус╕ позиц╕╖ хвоста б╕л╕', Bad = 0, IntToStr(Bad));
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
  Check('повторний прох╕д да╓ т╕ сам╕ трити', Bad = 0, IntToStr(Bad));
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
  Check('горизонтальна площина повторю╓ться з пер╕одом 2 * Side',
    BadX = 0, IntToStr(BadX));
  Check('вертикальна площина повторю╓ться з пер╕одом 2 * Side',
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
  Check('св╕тов╕ трити в межах 0..2', Bad = 0, Format('%d поза межами', [Bad]));
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  WriteLn('vy_ornament: самоперев╕рка');
  TestShape;
  TestOutside;
  TestTritRange;
  TestTrailingPaddingWhite;
  TestDeterministic;
  TestWorldPeriod;
  TestWorldRange;
  WriteLn;
  WriteLn(Format('Перев╕рок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('╢ невдач╕');
    Halt(1);
  end;
  WriteLn('WSM_ORNAMENT_SELFTEST_OK');
  Halt(0);
end.
