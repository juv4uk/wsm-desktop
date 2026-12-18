{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_seed: детерм╕нован╕сть з╕рок, меж╕ с╕ду, буфер.

  Модуль не мав перев╕рок. Покрито граничн╕ значення с╕ду,
  повторюван╕сть результату, повагу до розм╕ру буфера й
  вироджен╕ входи.

  Запуск: vy_seed_selftest --selftest }

program vy_seed_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_seed;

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

function SameStar(const A, B: TStar): Boolean;
begin
  Result := (A.WX = B.WX) and (A.WY = B.WY) and
            (A.Name = B.Name) and (A.Cls = B.Cls);
end;

var
  A, B: array[0..15] of TStar;
  Tiny: array[0..0] of TStar;
  N1, N2, N3: LongInt;
  i: LongInt;
  Same: Boolean;
begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_seed_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== '#$ED#$C5#$D6#$A6' '#$D3#$A6#$C4#$D5' ==');

  Check(#$D3#$A6#$C4' 0 '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', SeedApply(0));
  Check(#$D3#$A6#$C4' 1 '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', SeedApply(1));
  Check(#$D3#$A6#$C4' SeedMax '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', SeedApply(SeedMax));
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$D3#$A6#$C4' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not SeedApply(-1));
  Check(#$D3#$A6#$C4' '#$D0#$CF#$CE#$C1#$C4' SeedMax '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not SeedApply(SeedMax + 1));
  Check(#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$D3#$A6#$C4' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not SeedApply(-2147483648));

  WriteLn('== '#$E4#$C5#$D4#$C5#$D2#$CD#$A6#$CE#$CF#$D7#$C1#$CE#$A6#$D3#$D4#$D8' ==');

  SeedApply(12345);
  N1 := SeedCellStars(0, 0, A);
  N2 := SeedCellStars(0, 0, B);
  Check(#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA' '#$D3#$A6#$C4' '#$C4#$C1#$A4' '#$D4#$D5' '#$D3#$C1#$CD#$D5' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8'', N1 = N2,
    Format('%d '#$D0#$D2#$CF#$D4#$C9' %d', [N1, N2]));

  Same := True;
  for i := 0 to N1 - 1 do
    if not SameStar(A[i], B[i]) then
      Same := False;
  Check(#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA' '#$D3#$A6#$C4' '#$C4#$C1#$A4' '#$D4#$A6' '#$D3#$C1#$CD#$A6' '#$DA#$A6#$D2#$CB#$C9'', Same);

  { ╤нший с╕д ма╓ дати ╕нший вм╕ст - ╕накше с╕д не працю╓. }
  SeedApply(999);
  N3 := SeedCellStars(0, 0, B);
  Same := (N1 = N3);
  if Same then
    for i := 0 to N1 - 1 do
      if not SameStar(A[i], B[i]) then
        Same := False;
  Check(#$A6#$CE#$DB#$C9#$CA' '#$D3#$A6#$C4' '#$C4#$C1#$A4' '#$A6#$CE#$DB#$C9#$CA' '#$D7#$CD#$A6#$D3#$D4'', not Same);

  WriteLn('== '#$F2#$CF#$DA#$CD#$A6#$D2' '#$C2#$D5#$C6#$C5#$D2#$C1' ==');

  SeedApply(1);
  N1 := SeedCellStars(0, 0, A);
  Check(#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D7#$C9#$DD#$D5#$A4' '#$C2#$D5#$C6#$C5#$D2'', N1 <= Length(A),
    Format('%d > %d', [N1, Length(A)]));
  Check(#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$CE#$C5' '#$D7#$A6#$C4''''#$A4#$CD#$CE#$C1'', N1 >= 0);

  { Буфер з одного елемента не мусить переповнитись. }
  N2 := SeedCellStars(0, 0, Tiny);
  Check(#$C2#$D5#$C6#$C5#$D2' '#$DA' '#$CF#$C4#$CE#$CF#$C7#$CF' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$C1' '#$CE#$C5' '#$D0#$C1#$C4#$C1#$A4'', (N2 >= 0) and (N2 <= 1));

  WriteLn('== '#$F7#$A6#$C4#$D3#$D4#$C1#$CE#$D8' ==');

  SeedApply(1);
  N1 := SeedCellStars(0, 0, A);
  if N1 > 0 then
  begin
    Check(#$D7#$A6#$C4#$D3#$D4#$C1#$CE#$D8' '#$C4#$CF' '#$D3#$C1#$CD#$CF#$A7' '#$D3#$C5#$C2#$C5' '#$CE#$D5#$CC#$D8#$CF#$D7#$C1'',
      SeedDistPc10(A[0], A[0].WX, A[0].WY) = 0);
    Check(#$D7#$A6#$C4#$D3#$D4#$C1#$CE#$D8' '#$D3#$C9#$CD#$C5#$D4#$D2#$C9#$DE#$CE#$C1'',
      SeedDistPc10(A[0], A[0].WX + 1000, A[0].WY) =
      SeedDistPc10(A[0], A[0].WX - 1000, A[0].WY));
    Check(#$D7#$A6#$C4#$D3#$D4#$C1#$CE#$D8' '#$CE#$C5' '#$D7#$A6#$C4''''#$A4#$CD#$CE#$C1'',
      SeedDistPc10(A[0], A[0].WX + 999999, A[0].WY) >= 0);
    Check(#$D2#$D1#$C4#$CF#$CB' '#$DA#$A6#$D2#$CB#$C9' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$A6#$CD''''#$D1'',
      Pos(A[0].Name, SeedLine(A[0], 0, 0)) > 0);
  end
  else
    Check(#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C1' 0,0 '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1'', False, #$DA#$A6#$D2#$CF#$CB' '#$CE#$C5#$CD#$C1#$A4' - '#$C4#$C1#$CC#$A6' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$C9#$D4#$C9'');

  WriteLn('== '#$EE#$C1#$CA#$C2#$CC#$C9#$D6#$DE#$A6' ==');

  SeedApply(7);
  N1 := SeedNearest(0, 0, A);
  Check(#$D0#$CF#$DB#$D5#$CB' '#$CE#$C1#$CA#$C2#$CC#$C9#$D6#$DE#$C9#$C8' '#$CE#$C5' '#$D0#$C1#$C4#$C1#$A4'', N1 >= 0);
  Check(#$CE#$C1#$CA#$C2#$CC#$C9#$D6#$DE#$C9#$C8' '#$CE#$C5' '#$C2#$A6#$CC#$D8#$DB#$C5' '#$DA#$C1' '#$C2#$D5#$C6#$C5#$D2'', N1 <= Length(A));
  Check(#$CE#$C1#$CA#$C2#$CC#$C9#$D6#$DE#$C9#$C8' '#$CE#$C5' '#$C2#$A6#$CC#$D8#$DB#$C5' '#$DA#$C1' NearMax', N1 <= NearMax,
    Format('%d > %d', [N1, NearMax]));

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
