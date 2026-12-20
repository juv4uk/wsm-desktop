{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.gop_surface: цілочисельний масштаб поверхні.
  Читає лише Width і Height, тому поверхню можна заповнити в пам'яті. }
program wsm_gop_scale_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, wsm.gop_surface;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function Surface(AWidth, AHeight: LongInt): TWsmGopSurface;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Width := AWidth;
  Result.Height := AHeight;
end;

var
  S: TWsmGopSurface;
begin
  Failures := 0;

  { 1. Поверхня рівно вдвічі більша - масштаб 2. }
  S := Surface(200, 100);
  Check(WsmGopIntegerScale(S, 100, 50) = 2, 'вдвічі більша поверхня -> 2');

  { 2. Поверхня рівно вчетверо більша - масштаб 4. }
  S := Surface(400, 200);
  Check(WsmGopIntegerScale(S, 100, 50) = 4, 'вчетверо більша поверхня -> 4');

  { 3. Поверхня завелика - масштаб усе одно не більший за 4. }
  S := Surface(800, 400);
  Check(WsmGopIntegerScale(S, 100, 50) = 4, 'завелика поверхня -> 4 (межа)');

  { 4. Поверхня замала - масштаб 1. }
  S := Surface(50, 25);
  Check(WsmGopIntegerScale(S, 100, 50) = 1, 'замала поверхня -> 1');

  { 5. Поверхня рівно в розмір - масштаб 1. }
  S := Surface(100, 50);
  Check(WsmGopIntegerScale(S, 100, 50) = 1, 'поверхня в розмір -> 1');

  { 6. Обмежує менший вимір: по ширині вміщається 4, по висоті 2. }
  S := Surface(400, 100);
  Check(WsmGopIntegerScale(S, 100, 50) = 2, 'обмежує менший вимір -> 2');

  WriteLn('wsm.gop_surface selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
