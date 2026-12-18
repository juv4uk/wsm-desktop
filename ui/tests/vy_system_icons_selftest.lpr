{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест б╕бл╕отеки системних п╕ктограм: каталог, розм╕ри, ╕нверс╕я та меж╕ кадру. }
program vy_system_icons_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_system_icons;

var
  Failures, Icon, X, Y, BlackCount, WhiteCount: LongInt;
  NormalFrame, InverseFrame, ClippedFrame: TFrame;

procedure Check(const Condition: Boolean; const MessageText: string);
begin
  if not Condition then
  begin
    Inc(Failures);
    WriteLn('FAIL ', MessageText);
  end;
end;

begin
  Failures := 0;
  Check(SystemIconCount = 32, #$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' 32 '#$D0#$A6#$CB#$D4#$CF#$C7#$D2#$C1#$CD#$C9'');
  Check(SystemIconName(SystemIconHome) = #$E4#$CF#$CD#$A6#$D7#$CB#$C1'', #$D0#$C5#$D2#$DB#$C1' '#$CE#$C1#$DA#$D7#$C1' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7#$D5'');
  Check(SystemIconName(SystemIconCamera) = #$EB#$C1#$CD#$C5#$D2#$C1'', #$CF#$D3#$D4#$C1#$CE#$CE#$D1' '#$CE#$C1#$DA#$D7#$C1' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7#$D5'');
  Check(SystemIconName(-1) = '', #$D7#$A6#$C4'' + #39 + #$A4#$CD#$CE#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$C0' '#$CE#$C1#$DA#$D7#$D5'');
  Check(SystemIconName(SystemIconCount) = '', #$A6#$CE#$C4#$C5#$CB#$D3' '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$C0' '#$CE#$C1#$DA#$D7#$D5'');
  Check(SystemIconInkCount(-1) = 0, #$D0#$A6#$C4#$D2#$C1#$C8#$D5#$CE#$CF#$CB' '#$D0#$CF#$DA#$C1' '#$CE#$C9#$D6#$CE#$D8#$CF#$C0' '#$CD#$C5#$D6#$C5#$C0' '#$C2#$C5#$DA#$D0#$C5#$DE#$CE#$C9#$CA'');
  Check(SystemIconInkCount(SystemIconCount) = 0, #$D0#$A6#$C4#$D2#$C1#$C8#$D5#$CE#$CF#$CB' '#$D0#$CF#$DA#$C1' '#$D7#$C5#$D2#$C8#$CE#$D8#$CF#$C0' '#$CD#$C5#$D6#$C5#$C0' '#$C2#$C5#$DA#$D0#$C5#$DE#$CE#$C9#$CA'');

  for Icon := 0 to SystemIconCount - 1 do
  begin
    Check(SystemIconName(Icon) <> '', #$CE#$C1#$DA#$D7#$C1' '#$D0#$A6#$CB#$D4#$CF#$C7#$D2#$C1#$CD#$C9' ' + IntToStr(Icon));
    Check(SystemIconInkCount(Icon) > 0, #$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$D0#$A6#$CB#$D4#$CF#$C7#$D2#$C1#$CD#$C1' ' + IntToStr(Icon));

    FrameInit(NormalFrame, SystemIconSize, SystemIconSize);
    DrawSystemIcon(NormalFrame, 0, 0, Icon, False);
    BlackCount := 0;
    for Y := 0 to SystemIconSize - 1 do
      for X := 0 to SystemIconSize - 1 do
        if FrameGet(NormalFrame, X, Y) then
          Inc(BlackCount);
    Check(BlackCount = SystemIconInkCount(Icon), #$CB#$C1#$C4#$D2' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$DE#$CF#$D2#$CE#$C9#$CC#$CF#$CD' ' + IntToStr(Icon));

    FrameInit(InverseFrame, SystemIconSize, SystemIconSize);
    for Y := 0 to SystemIconSize - 1 do
      for X := 0 to SystemIconSize - 1 do
        FrameSet(InverseFrame, X, Y, True);
    DrawSystemIcon(InverseFrame, 0, 0, Icon, True);
    WhiteCount := 0;
    for Y := 0 to SystemIconSize - 1 do
      for X := 0 to SystemIconSize - 1 do
        if not FrameGet(InverseFrame, X, Y) then
          Inc(WhiteCount);
    Check(WhiteCount = SystemIconInkCount(Icon), #$A6#$CE#$D7#$C5#$D2#$D3#$A6#$D1' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$CC#$C9#$DB#$C5' '#$DB#$D4#$D2#$C9#$C8#$C9' ' + IntToStr(Icon));
  end;

  { Рендерер ма╓ показати частину знака та в╕дс╕кти решту за кра╓м кадру. }
  FrameInit(ClippedFrame, 12, 12);
  DrawSystemIcon(ClippedFrame, -8, -8, SystemIconHome, False);
  BlackCount := 0;
  for Y := 0 to 11 do
    for X := 0 to 11 do
      if FrameGet(ClippedFrame, X, Y) then
        Inc(BlackCount);
  Check((BlackCount > 0) and (BlackCount < SystemIconInkCount(SystemIconHome)),
    #$DE#$C1#$D3#$D4#$CB#$CF#$D7#$C9#$CA' '#$CD#$C1#$CC#$C0#$CE#$CF#$CB' '#$D7#$A6#$C4#$D3#$A6#$CB#$C1#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$D7#$C9#$C8#$CF#$C4#$D5' '#$DA#$C1' '#$CB#$C1#$C4#$D2'');

  WriteLn('vy_system_icons selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7'');
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(Failures);
end.
