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

{$mode objfpc}{$H+}{$codepage UTF8}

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
  Check(#$D3#$D4#$CF#$D2#$CF#$CE#$C1' '#$C4#$CF#$C4#$C1#$D4#$CE#$C1'', Side > 0, IntToStr(Side));
  Check(#$D3#$D4#$CF#$D2#$CF#$CE#$C1' '#$D0#$C1#$D2#$CE#$C1'', (Side mod 2) = 0, IntToStr(Side));
  Check(#$D4#$D2#$C9#$D4#$A6#$D7' '#$C2#$A6#$CC#$D8#$DB#$C5' '#$CE#$D5#$CC#$D1'', Count > 0, IntToStr(Count));
  Check(#$D4#$D2#$C9#$D4#$A6#$D7' '#$D5#$CD#$A6#$DD#$C1#$C0#$D4#$D8#$D3#$D1' '#$D7' '#$D4#$D2#$C9#$CB#$D5#$D4#$CE#$CF#$CD#$D5' '#$D3#$C5#$CB#$D4#$CF#$D2#$A6'',
    Int64(Count) <= SectorCapacity,
    Format('%d > %d', [Count, SectorCapacity]));
end;

procedure TestOutside;
var
  Side: LongInt;
begin
  Side := OrnamentSide;
  Check(#$CC#$A6#$D7#$CF#$D2#$D5#$DE' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' - '#$C2#$A6#$CC#$C9#$CA'', OrnamentTritAt(-1, 0) = OrnWhite);
  Check(#$D7#$C7#$CF#$D2#$A6' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' - '#$C2#$A6#$CC#$C9#$CA'', OrnamentTritAt(0, -1) = OrnWhite);
  Check(#$D0#$D2#$C1#$D7#$CF#$D2#$D5#$DE' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' - '#$C2#$A6#$CC#$C9#$CA'', OrnamentTritAt(Side, 0) = OrnWhite);
  Check(#$D7#$CE#$C9#$DA#$D5' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' - '#$C2#$A6#$CC#$C9#$CA'', OrnamentTritAt(0, Side) = OrnWhite);
  Check(#$C4#$C1#$CC#$C5#$CB#$CF' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' - '#$C2#$A6#$CC#$C9#$CA'', OrnamentTritAt(100000, 100000) = OrnWhite);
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
  Check(#$D5#$D3#$A6' '#$D4#$D2#$C9#$D4#$C9' '#$D7' '#$CD#$C5#$D6#$C1#$C8' 0..2', Bad = 0, Format('%d '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9'', [Bad]));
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
  Check(#$D5' '#$D4#$D2#$C9#$CB#$D5#$D4#$CE#$CF#$CD#$D5' '#$D3#$C5#$CB#$D4#$CF#$D2#$A6' '#$A4' '#$C8#$D7#$A6#$D3#$D4' '#$D0#$A6#$D3#$CC#$D1' '#$CF#$D3#$D4#$C1#$CE#$CE#$D8#$CF#$C7#$CF' '#$D4#$D2#$C9#$D4#$D5'',
    Checked > 0, IntToStr(Checked));
  Check(#$D5#$D3#$A6' '#$D0#$CF#$DA#$C9#$C3#$A6#$A7' '#$C8#$D7#$CF#$D3#$D4#$C1' '#$C2#$A6#$CC#$A6'', Bad = 0, IntToStr(Bad));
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
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CA' '#$D0#$D2#$CF#$C8#$A6#$C4' '#$C4#$C1#$A4' '#$D4#$A6' '#$D3#$C1#$CD#$A6' '#$D4#$D2#$C9#$D4#$C9'', Bad = 0, IntToStr(Bad));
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
  Check(#$C7#$CF#$D2#$C9#$DA#$CF#$CE#$D4#$C1#$CC#$D8#$CE#$C1' '#$D0#$CC#$CF#$DD#$C9#$CE#$C1' '#$D0#$CF#$D7#$D4#$CF#$D2#$C0#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$C5#$D2#$A6#$CF#$C4#$CF#$CD' 2 * Side',
    BadX = 0, IntToStr(BadX));
  Check(#$D7#$C5#$D2#$D4#$C9#$CB#$C1#$CC#$D8#$CE#$C1' '#$D0#$CC#$CF#$DD#$C9#$CE#$C1' '#$D0#$CF#$D7#$D4#$CF#$D2#$C0#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$C5#$D2#$A6#$CF#$C4#$CF#$CD' 2 * Side',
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
  Check(#$D3#$D7#$A6#$D4#$CF#$D7#$A6' '#$D4#$D2#$C9#$D4#$C9' '#$D7' '#$CD#$C5#$D6#$C1#$C8' 0..2', Bad = 0, Format('%d '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9'', [Bad]));
end;

begin
  WriteLn('vy_ornament: '#$D3#$C1#$CD#$CF#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1'');
  TestShape;
  TestOutside;
  TestTritRange;
  TestTrailingPaddingWhite;
  TestDeterministic;
  TestWorldPeriod;
  TestWorldRange;
  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$CE#$C5#$D7#$C4#$C1#$DE': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$B4' '#$CE#$C5#$D7#$C4#$C1#$DE#$A6'');
    Halt(1);
  end;
  WriteLn('WSM_ORNAMENT_SELFTEST_OK');
  Halt(0);
end.
