{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.gop_surface: ц╕лочисельний масштаб поверхн╕.
  Чита╓ лише Width ╕ Height, тому поверхню можна заповнити в пам'ят╕. }
program wsm_gop_scale_selftest;

{$mode objfpc}{$H+}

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
  Check(WsmGopIntegerScale(S, 100, 50) = 2, #$D7#$C4#$D7#$A6#$DE#$A6' '#$C2#$A6#$CC#$D8#$DB#$C1' '#$D0#$CF#$D7#$C5#$D2#$C8#$CE#$D1' '#$2D#$3E' 2');

  { 2. Поверхня р╕вно вчетверо б╕льша - масштаб 4. }
  S := Surface(400, 200);
  Check(WsmGopIntegerScale(S, 100, 50) = 4, #$D7#$DE#$C5#$D4#$D7#$C5#$D2#$CF' '#$C2#$A6#$CC#$D8#$DB#$C1' '#$D0#$CF#$D7#$C5#$D2#$C8#$CE#$D1' '#$2D#$3E' 4');

  { 3. Поверхня завелика - масштаб усе одно не б╕льший за 4. }
  S := Surface(800, 400);
  Check(WsmGopIntegerScale(S, 100, 50) = 4, #$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C1' '#$D0#$CF#$D7#$C5#$D2#$C8#$CE#$D1' '#$2D#$3E' 4 ('#$CD#$C5#$D6#$C1')');

  { 4. Поверхня замала - масштаб 1. }
  S := Surface(50, 25);
  Check(WsmGopIntegerScale(S, 100, 50) = 1, #$DA#$C1#$CD#$C1#$CC#$C1' '#$D0#$CF#$D7#$C5#$D2#$C8#$CE#$D1' '#$2D#$3E' 1');

  { 5. Поверхня р╕вно в розм╕р - масштаб 1. }
  S := Surface(100, 50);
  Check(WsmGopIntegerScale(S, 100, 50) = 1, #$D0#$CF#$D7#$C5#$D2#$C8#$CE#$D1' '#$D7' '#$D2#$CF#$DA#$CD#$A6#$D2' '#$2D#$3E' 1');

  { 6. Обмежу╓ менший вим╕р: по ширин╕ вм╕ща╓ться 4, по висот╕ 2. }
  S := Surface(400, 100);
  Check(WsmGopIntegerScale(S, 100, 50) = 2, #$CF#$C2#$CD#$C5#$D6#$D5#$A4' '#$CD#$C5#$CE#$DB#$C9#$CA' '#$D7#$C9#$CD#$A6#$D2' '#$2D#$3E' 2');

  WriteLn('wsm.gop_surface selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7);
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF);
  Halt(Failures);
end.
