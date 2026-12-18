{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_text: повернене курсора на порожньому рядку.

  DrawText ╕ DrawTextDim ран╕ше повертали X - GlyphGap нав╕ть тод╕,
  коли н╕чого не малювали (PR #1483, #1494). Тут це заф╕ксовано,
  щоб дефект не повернувся.

  Запуск: vy_text_draw_selftest --selftest }

program vy_text_draw_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_text;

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

var
  F: TFrame;
  R: LongInt;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_text_draw_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== DrawText ==');

  FrameInit(F, 40, 12);
  R := DrawText(F, 5, 2, '', True);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' X', R = 5, Format('%d', [R]));
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$CD#$C1#$CC#$C0#$A4' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7'', not FrameGet(F, 4, 2));

  FrameInit(F, 40, 12);
  R := DrawText(F, 0, 0, '', True);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C1' '#$CE#$D5#$CC#$A6' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' 0', R = 0, Format('%d', [R]));

  FrameInit(F, 40, 12);
  R := DrawText(F, 5, 2, 'A', True);
  Check(#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$DA#$D3#$D5#$D7#$C1#$A4' '#$CB#$D5#$D2#$D3#$CF#$D2' '#$D0#$D2#$C1#$D7#$CF#$D2#$D5#$DE'', R > 5,
    Format('%d', [R]));
  Check(#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' X + TextWidth',
    R = 5 + TextWidth('A'), Format('%d '#$D0#$D2#$CF#$D4#$C9' %d', [R, 5 + TextWidth('A')]));

  WriteLn('== DrawTextDim ==');

  FrameInit(F, 40, 12);
  R := DrawTextDim(F, 5, 2, '');
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' X', R = 5, Format('%d', [R]));

  FrameInit(F, 40, 12);
  R := DrawTextDim(F, 0, 0, '');
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C1' '#$CE#$D5#$CC#$A6' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' 0', R = 0, Format('%d', [R]));

  FrameInit(F, 40, 12);
  R := DrawTextDim(F, 5, 2, 'A');
  Check(#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' X + TextWidth',
    R = 5 + TextWidth('A'), Format('%d '#$D0#$D2#$CF#$D4#$C9' %d', [R, 5 + TextWidth('A')]));

  WriteLn('== '#$F5#$DA#$C7#$CF#$C4#$D6#$C5#$CE#$A6#$D3#$D4#$D8' '#$A6#$DA' TextWidth ==');

  FrameInit(F, 40, 12);
  Check('TextWidth '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$C7#$CF' '#$C4#$CF#$D2#$A6#$D7#$CE#$C0#$A4' 0', TextWidth('') = 0,
    Format('%d', [TextWidth('')]));

  FrameInit(F, 40, 12);
  R := DrawText(F, 3, 3, #$E1#$E2'', True);
  Check(#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1': '#$CB#$D5#$D2#$D3#$CF#$D2' = X + TextWidth',
    R = 3 + TextWidth(#$E1#$E2''), Format('%d '#$D0#$D2#$CF#$D4#$C9' %d', [R, 3 + TextWidth(#$E1#$E2'')]));

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
