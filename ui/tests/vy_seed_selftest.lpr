{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_seed: детерм╕нован╕сть з╕рок, меж╕ с╕ду, буфер.

  Модуль не мав перев╕рок. Покрито граничн╕ значення с╕ду,
  повторюван╕сть результату, повагу до розм╕ру буфера й
  вироджен╕ входи.

  Запуск: vy_seed_selftest --selftest }

program vy_seed_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_seed_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Меж╕ с╕ду ==');

  Check('с╕д 0 прийма╓ться', SeedApply(0));
  Check('с╕д 1 прийма╓ться', SeedApply(1));
  Check('с╕д SeedMax прийма╓ться', SeedApply(SeedMax));
  Check('в╕д''╓мний с╕д в╕дхиля╓ться', not SeedApply(-1));
  Check('с╕д понад SeedMax в╕дхиля╓ться', not SeedApply(SeedMax + 1));
  Check('великий в╕д''╓мний с╕д в╕дхиля╓ться', not SeedApply(-2147483648));

  WriteLn('== Детерм╕нован╕сть ==');

  SeedApply(12345);
  N1 := SeedCellStars(0, 0, A);
  N2 := SeedCellStars(0, 0, B);
  Check('той самий с╕д да╓ ту саму к╕льк╕сть', N1 = N2,
    Format('%d проти %d', [N1, N2]));

  Same := True;
  for i := 0 to N1 - 1 do
    if not SameStar(A[i], B[i]) then
      Same := False;
  Check('той самий с╕д да╓ т╕ сам╕ з╕рки', Same);

  { ╤нший с╕д ма╓ дати ╕нший вм╕ст - ╕накше с╕д не працю╓. }
  SeedApply(999);
  N3 := SeedCellStars(0, 0, B);
  Same := (N1 = N3);
  if Same then
    for i := 0 to N1 - 1 do
      if not SameStar(A[i], B[i]) then
        Same := False;
  Check('╕нший с╕д да╓ ╕нший вм╕ст', not Same);

  WriteLn('== Розм╕р буфера ==');

  SeedApply(1);
  N1 := SeedCellStars(0, 0, A);
  Check('к╕льк╕сть не перевищу╓ буфер', N1 <= Length(A),
    Format('%d > %d', [N1, Length(A)]));
  Check('к╕льк╕сть не в╕д''╓мна', N1 >= 0);

  { Буфер з одного елемента не мусить переповнитись. }
  N2 := SeedCellStars(0, 0, Tiny);
  Check('буфер з одного елемента не пада╓', (N2 >= 0) and (N2 <= 1));

  WriteLn('== В╕дстань ==');

  SeedApply(1);
  N1 := SeedCellStars(0, 0, A);
  if N1 > 0 then
  begin
    Check('в╕дстань до само╖ себе нульова',
      SeedDistPc10(A[0], A[0].WX, A[0].WY) = 0);
    Check('в╕дстань симетрична',
      SeedDistPc10(A[0], A[0].WX + 1000, A[0].WY) =
      SeedDistPc10(A[0], A[0].WX - 1000, A[0].WY));
    Check('в╕дстань не в╕д''╓мна',
      SeedDistPc10(A[0], A[0].WX + 999999, A[0].WY) >= 0);
    Check('рядок з╕рки м╕стить ╕м''я',
      Pos(A[0].Name, SeedLine(A[0], 0, 0)) > 0);
  end
  else
    Check('кл╕тинка 0,0 не порожня', False, 'з╕рок нема╓ - дал╕ не перев╕рити');

  WriteLn('== Найближч╕ ==');

  SeedApply(7);
  N1 := SeedNearest(0, 0, A);
  Check('пошук найближчих не пада╓', N1 >= 0);
  Check('найближчих не б╕льше за буфер', N1 <= Length(A));
  Check('найближчих не б╕льше за NearMax', N1 <= NearMax,
    Format('%d > %d', [N1, NearMax]));

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
