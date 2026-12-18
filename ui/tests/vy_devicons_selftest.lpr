{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест системних гл╕ф╕в WSM: меж╕, розм╕ри, видим╕сть та ╕нверс╕я. }
program vy_devicons_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_devicons, vy_out;

var
  F, Atlas: TFrame;
  I, X, Y, BlackPixels, WhitePixels, Failures: LongInt;
  PreviewPath, Err: string;

procedure Check(const Name: string; Ok: Boolean);
begin
  if Ok then
    WriteLn('PASS ', Name)
  else
  begin
    WriteLn('FAIL ', Name);
    Inc(Failures);
  end;
end;

begin
  if (ParamCount <> 0) and ((ParamCount <> 2) or (ParamStr(1) <> '--preview')) then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_devicons_selftest [--preview '#$FB#$EC#$F1#$E8']');
    Halt(2);
  end;

  Failures := 0;
  Check(#$D2#$A6#$D7#$CE#$CF' '#$C4#$D7#$C1#$CE#$C1#$C4#$C3#$D1#$D4#$D8' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C9#$C8' '#$C7#$CC#$A6#$C6#$A6#$D7'', DevIconCount = 12);
  Check(#$D2#$CF#$DA#$CD#$A6#$D2' '#$D0#$CF#$CC#$CF#$D4#$CE#$C1' 32', DevIconSize = 32);
  Check(#$A6#$CE#$C4#$C5#$CB#$D3' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'', DevIconName(-1) = '');
  Check(#$A6#$CE#$C4#$C5#$CB#$D3' '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'', DevIconName(DevIconCount) = '');
  Check(#$A4' '#$D0#$D2#$CF#$C3#$C5#$D3#$CF#$D2'', DevIconName(DevIconCpu) = #$F0#$D2#$CF#$C3#$C5#$D3#$CF#$D2'');
  Check(#$A4' '#$CF#$D0#$C5#$D2#$C1#$D4#$C9#$D7#$CE#$C1' '#$D0#$C1#$CD''''#$D1#$D4#$D8'', DevIconName(DevIconMemory) = #$F0#$C1#$CD''''#$D1#$D4#$D8'');
  Check(#$A4' '#$C7#$D2#$C1#$C6#$A6#$DE#$CE#$C9#$CA' '#$C1#$C4#$C1#$D0#$D4#$C5#$D2'', DevIconName(DevIconGraphics) = #$E7#$D2#$C1#$C6#$A6#$CB#$C1'');
  Check(#$A4' USB', DevIconName(DevIconUsb) = 'USB');

  for I := 0 to DevIconCount - 1 do
  begin
    Check(#$A4' '#$CE#$C1#$DA#$D7#$C1' ' + IntToStr(I), DevIconName(I) <> '');
    FrameInit(F, DevIconSize, DevIconSize);
    DrawDevIcon(F, 0, 0, I, False);
    BlackPixels := 0;
    for Y := 0 to DevIconSize - 1 do
      for X := 0 to DevIconSize - 1 do
        if FrameGet(F, X, Y) then
          Inc(BlackPixels);
    Check(#$C7#$CC#$A6#$C6' ' + IntToStr(I) + ' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'', BlackPixels > 12);
    Check(#$C7#$CC#$A6#$C6' ' + IntToStr(I) + ' '#$CE#$C5' '#$DA#$C1#$CC#$C9#$D7' '#$D5#$D3#$C5' '#$D0#$CF#$CC#$CF#$D4#$CE#$CF'', BlackPixels < 500);
  end;

  { Значок ╕з в╕дступом не торка╓ться зовн╕шнього 2-п╕ксельного поля. }
  for I := 0 to DevIconCount - 1 do
  begin
    FrameInit(F, DevIconSize + 4, DevIconSize + 4);
    DrawDevIcon(F, 2, 2, I, False);
    BlackPixels := 0;
    for Y := 0 to DevIconSize + 3 do
      for X := 0 to DevIconSize + 3 do
        if (X < 2) or (Y < 2) or (X >= DevIconSize + 2) or (Y >= DevIconSize + 2) then
          if FrameGet(F, X, Y) then
            Inc(BlackPixels);
    Check(#$C7#$CC#$A6#$C6' ' + IntToStr(I) + ' '#$CE#$C5' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$C1' '#$CD#$C5#$D6#$A6' '#$D0#$CF#$CC#$CF#$D4#$CE#$C1'', BlackPixels = 0);
  end;

  FrameInit(F, DevIconSize + 4, DevIconSize + 4);
  DrawDevIcon(F, 2, 2, DevIconNetwork, False);
  Check(#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$CD#$C1#$A4' '#$DA#$CD#$A6#$DD#$C5#$CE#$CE#$D1' 2,2', FrameGet(F, 22, 18));
  Check(#$D0#$CF#$DA#$C1' '#$DA#$CE#$C1#$DE#$CB#$CF#$CD' '#$C6#$CF#$CE' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4#$D4#$D8#$D3#$D1'', not FrameGet(F, 0, 0));

  FrameInit(F, DevIconSize, DevIconSize);
  FillRect(F, 0, 0, DevIconSize, DevIconSize, PatBlack);
  DrawDevIcon(F, 0, 0, DevIconPower, True);
  WhitePixels := 0;
  for Y := 0 to DevIconSize - 1 do
    for X := 0 to DevIconSize - 1 do
      if not FrameGet(F, X, Y) then
        Inc(WhitePixels);
  Check(#$A6#$CE#$D7#$C5#$D2#$D3#$CE#$C9#$CA' '#$C7#$CC#$A6#$C6' '#$CD#$C1#$CC#$C0#$A4' '#$D3#$D7#$A6#$D4#$CC#$A6' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6'', WhitePixels > 12);

  { Одне PBM-полотно для в╕зуального огляду вс╕╓╖ сер╕╖: 4 колонки x 3 рядки. }
  if ParamCount = 2 then
  begin
    PreviewPath := ParamStr(2);
    FrameInit(Atlas, DevIconSize * 4, DevIconSize * 3);
    for I := 0 to DevIconCount - 1 do
      DrawDevIcon(Atlas, (I mod 4) * DevIconSize,
        (I div 4) * DevIconSize, I, False);
    Err := WritePbm(Atlas, PreviewPath);
    Check(#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF' PBM-'#$D0#$D2#$C5#$D7''''#$C0' 4x3', Err = '');
  end;

  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB' '#$DA#$C1#$D7#$C5#$D2#$DB#$C5#$CE#$CF'; '#$DA#$C2#$CF#$A7#$D7': ', Failures);
  Halt(Failures);
end.
