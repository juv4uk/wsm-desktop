{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест DrawMaskedIcon: малюнок видно лише там, де в масц╕ '#'. }
program vy_icons_mask_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_icons;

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

const
  Art: array[0..3] of string = (
    '####',
    '####',
    '####',
    '####');
  Mask: array[0..3] of string = (
    ' ## ',
    '####',
    '####',
    ' ## ');

var
  F: TFrame;
  R, C: LongInt;
begin
  Failures := 0;

  FrameInit(F, 32, 32);

  { 1. Маска звужу╓ силует: кути прозор╕, центр чорний. }
  DrawMaskedIcon(F, 0, 0, Art, Mask, False);
  Check(not FrameGet(F, 0, 0), #$CC#$A6#$D7#$C9#$CA' '#$D7#$C5#$D2#$C8#$CE#$A6#$CA' '#$CB#$D5#$D4' '#$D0#$D2#$CF#$DA#$CF#$D2#$C9#$CA' ('#$CD#$C1#$D3#$CB#$C1')');
  Check(not FrameGet(F, 3, 0), #$D0#$D2#$C1#$D7#$C9#$CA' '#$D7#$C5#$D2#$C8#$CE#$A6#$CA' '#$CB#$D5#$D4' '#$D0#$D2#$CF#$DA#$CF#$D2#$C9#$CA' ('#$CD#$C1#$D3#$CB#$C1')');
  Check(not FrameGet(F, 0, 3), #$CC#$A6#$D7#$C9#$CA' '#$CE#$C9#$D6#$CE#$A6#$CA' '#$CB#$D5#$D4' '#$D0#$D2#$CF#$DA#$CF#$D2#$C9#$CA' ('#$CD#$C1#$D3#$CB#$C1')');
  Check(not FrameGet(F, 3, 3), #$D0#$D2#$C1#$D7#$C9#$CA' '#$CE#$C9#$D6#$CE#$A6#$CA' '#$CB#$D5#$D4' '#$D0#$D2#$CF#$DA#$CF#$D2#$C9#$CA' ('#$CD#$C1#$D3#$CB#$C1')');
  Check(FrameGet(F, 1, 1), #$C3#$C5#$CE#$D4#$D2' '#$DE#$CF#$D2#$CE#$C9#$CA' ('#$CD#$C1#$CC#$C0#$CE#$CF#$CB' '#$A6' '#$CD#$C1#$D3#$CB#$C1')');

  { 2. Inverse м╕ня╓ чорне на б╕ле. }
  FrameInit(F, 32, 32);
  DrawMaskedIcon(F, 0, 0, Art, Mask, True);
  Check(not FrameGet(F, 1, 1), 'inverse: '#$C3#$C5#$CE#$D4#$D2' '#$C2#$A6#$CC#$C9#$CA'');

  { 3. Рядок 0 маски - ' ## ': видно лише стовпц╕ 1 ╕ 2. }
  FrameInit(F, 32, 32);
  DrawMaskedIcon(F, 0, 0, Art, Mask, False);
  Check(FrameGet(F, 1, 0), #$D2#$D1#$C4#$CF#$CB' 0, '#$D3#$D4#$CF#$D7#$D0#$C5#$C3#$D8' 1 '#$D7#$C9#$C4#$CE#$CF'');
  Check(FrameGet(F, 2, 0), #$D2#$D1#$C4#$CF#$CB' 0, '#$D3#$D4#$CF#$D7#$D0#$C5#$C3#$D8' 2 '#$D7#$C9#$C4#$CE#$CF'');
  Check(not FrameGet(F, 0, 0), #$D2#$D1#$C4#$CF#$CB' 0, '#$D3#$D4#$CF#$D7#$D0#$C5#$C3#$D8' 0 '#$CE#$C5' '#$D7#$C9#$C4#$CE#$CF'');
  Check(not FrameGet(F, 3, 0), #$D2#$D1#$C4#$CF#$CB' 0, '#$D3#$D4#$CF#$D7#$D0#$C5#$C3#$D8' 3 '#$CE#$C5' '#$D7#$C9#$C4#$CE#$CF'');

  WriteLn('vy_icons_mask selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7'');
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(Failures);
end.
