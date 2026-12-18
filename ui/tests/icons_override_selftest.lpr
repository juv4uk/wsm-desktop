{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перев╕ря╓ фактичне п╕дключення двох незалежних user override-матриць у vy_icons,
  пр╕оритет значка теми та атомарну в╕дмову на некоректн╕й матриц╕. }
program icons_override_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_icons;

type
  TIconRows = array[0..IconSize - 1] of string;

var
  ThemeRows: TIconRows;
  I: LongInt;

procedure Check(const Condition: Boolean; const LabelText: string);
begin
  if not Condition then
  begin
    WriteLn(StdErr, 'FAIL: ', LabelText);
    Halt(1);
  end;
  WriteLn('PASS: ', LabelText);
end;

begin
  Check(IconStyleApply(0), #$D0#$CC#$C1#$D3#$CB#$C9#$CA' '#$D3#$D4#$C9#$CC#$D8' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA'');
  Check(IconInkCount(IconCommander) = IconSize * IconSize,
    #$D0#$CC#$C1#$D3#$CB#$C9#$CA' override '#$CD#$C1#$A4' '#$D7#$CC#$C1#$D3#$CE#$D5' '#$DE#$CF#$D2#$CE#$D5' '#$CD#$C1#$D4#$D2#$C9#$C3#$C0' '#$CE#$C1' 1024 '#$D0#$A6#$CB#$D3#$C5#$CC#$A6'');

  Check(IconStyleApply(1), #$DA#$CD#$A6#$DB#$C1#$CE#$C9#$CA' '#$D3#$D4#$C9#$CC#$D8' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA'');
  Check(IconInkCount(IconCommander) = 0,
    #$DA#$CD#$A6#$DB#$C1#$CE#$C9#$CA' override '#$CE#$C5#$DA#$C1#$CC#$C5#$D6#$CE#$C9#$CA': '#$CA#$CF#$C7#$CF' '#$C2#$A6#$CC#$C1' '#$CD#$C1#$D4#$D2#$C9#$C3#$D1' '#$CE#$C5' '#$D0#$A6#$C4#$CD#$A6#$CE#$D1#$A4#$D4#$D8#$D3#$D1' '#$D0#$CC#$C1#$D3#$CB#$CF#$C0'');

  for I := 0 to IconSize - 1 do
    ThemeRows[I] := StringOfChar('#', IconSize);
  Check(IconThemeSet(IconCommander, ThemeRows),
    #$D0#$CF#$D7#$CE#$C1' '#$CD#$C1#$D4#$D2#$C9#$C3#$D1' '#$D4#$C5#$CD#$C9' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'');
  Check(IconInkCount(IconCommander) = IconSize * IconSize,
    #$DA#$CE#$C1#$DE#$CF#$CB' '#$D4#$C5#$CD#$C9' '#$CD#$C1#$A4' '#$D0#$D2#$A6#$CF#$D2#$C9#$D4#$C5#$D4' '#$CE#$C1#$C4' '#$DA#$CD#$A6#$DB#$C1#$CE#$C9#$CD' override');

  ThemeRows[0] := '#';
  Check(not IconThemeSet(IconCommander, ThemeRows),
    #$CD#$C1#$D4#$D2#$C9#$C3#$D1' '#$D4#$C5#$CD#$C9' '#$DA' '#$CE#$C5#$D0#$D2#$C1#$D7#$C9#$CC#$D8#$CE#$CF#$C0' '#$DB#$C9#$D2#$C9#$CE#$CF#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');
  Check(IconInkCount(IconCommander) = IconSize * IconSize,
    #$CE#$C5#$D7#$C4#$C1#$CC#$C1' '#$DA#$C1#$CD#$A6#$CE#$C1' '#$D4#$C5#$CD#$C9' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$D0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$C0' '#$CD#$C1#$D4#$D2#$C9#$C3#$C0'');

  IconThemeClear;
  Check(IconInkCount(IconCommander) = 0,
    #$CF#$DE#$C9#$DD#$C5#$CE#$CE#$D1' '#$D4#$C5#$CD#$C9' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$DA#$CD#$A6#$DB#$C1#$CE#$C9#$CA' '#$CB#$CF#$D2#$C9#$D3#$D4#$D5#$D7#$C1#$C3#$D8#$CB#$C9#$CA' override');

  Check(IconStyleApply(0), #$D0#$CF#$D7#$C5#$D2#$CE#$C5#$CE#$CE#$D1' '#$C4#$CF' '#$D0#$CC#$C1#$D3#$CB#$CF#$C7#$CF' '#$D3#$D4#$C9#$CC#$C0'');
  Check(IconInkCount(IconCommander) = IconSize * IconSize,
    #$D0#$CC#$C1#$D3#$CB#$C9#$CA' override '#$DA#$C2#$C5#$D2#$A6#$C7#$D3#$D1' '#$CE#$C5#$DA#$C1#$CC#$C5#$D6#$CE#$CF' '#$D7#$A6#$C4' '#$DA#$CD#$A6#$DB#$C1#$CE#$CF#$C7#$CF' '#$CA' '#$D4#$C5#$CD#$C9'');

  WriteLn('vy_icons override selftest: OK');
end.
