{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.gop_surface: ц╕лочисельний масштаб поверхн╕.
  Чита╓ лише Width ╕ Height, тому поверхню можна заповнити в пам'ят╕. }
program wsm_gop_scale_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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

  { 1. Поверхня р╕вно вдв╕ч╕ б╕льша - масштаб 2. }
  S := Surface(200, 100);
  Check(WsmGopIntegerScale(S, 100, 50) = 2, 'вдв╕ч╕ б╕льша поверхня -> 2');

  { 2. Поверхня р╕вно вчетверо б╕льша - масштаб 4. }
  S := Surface(400, 200);
  Check(WsmGopIntegerScale(S, 100, 50) = 4, 'вчетверо б╕льша поверхня -> 4');

  { 3. Поверхня завелика - масштаб усе одно не б╕льший за 4. }
  S := Surface(800, 400);
  Check(WsmGopIntegerScale(S, 100, 50) = 4, 'завелика поверхня -> 4 (межа)');

  { 4. Поверхня замала - масштаб 1. }
  S := Surface(50, 25);
  Check(WsmGopIntegerScale(S, 100, 50) = 1, 'замала поверхня -> 1');

  { 5. Поверхня р╕вно в розм╕р - масштаб 1. }
  S := Surface(100, 50);
  Check(WsmGopIntegerScale(S, 100, 50) = 1, 'поверхня в розм╕р -> 1');

  { 6. Обмежу╓ менший вим╕р: по ширин╕ вм╕ща╓ться 4, по висот╕ 2. }
  S := Surface(400, 100);
  Check(WsmGopIntegerScale(S, 100, 50) = 2, 'обмежу╓ менший вим╕р -> 2');

  WriteLn('wsm.gop_surface selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
