{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест системних п╕ктограм 32x32: геометр╕я, прозор╕сть, ╕нверс╕я й меж╕. }
program vy_system_symbols_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_region, vy_frame, vy_system_symbols;

const
  ExpectedNames: array[0..SystemSymbolCount - 1] of string = (
    #$F3#$C9#$D3#$D4#$C5#$CD#$C1'', #$E5#$CB#$D2#$C1#$CE'', #$FA#$D7#$D5#$CB'', #$ED#$C5#$D2#$C5#$D6#$C1'', #$F6#$C9#$D7#$CC#$C5#$CE#$CE#$D1'', #$F3#$C8#$CF#$D7#$C9#$DD#$C5'',
    #$EB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C1'', #$ED#$CF#$D7#$C1'', #$E2#$C5#$DA#$D0#$C5#$CB#$C1'', #$EF#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1'', #$FE#$C1#$D3'', #$EB#$CF#$D2#$C9#$D3#$D4#$D5#$D7#$C1#$DE#$A6'',
    #$ED#$C9#$DB#$C1'', #$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1''
  );

var
  F, Scaled, Other: TFrame;
  Failures, I, J, X, Y, Ink, BlackCount, DX, DY: LongInt;
  ScaleExact, SameGlyph, OverlaySafe, ClipSafe, ExpectedPixel: Boolean;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function CountFramePixels(const AFrame: TFrame; AWidth, AHeight: LongInt): LongInt;
var
  PX, PY: LongInt;
begin
  Result := 0;
  for PY := 0 to AHeight - 1 do
    for PX := 0 to AWidth - 1 do
      if FrameGet(AFrame, PX, PY) then
        Inc(Result);
end;

begin
  Failures := 0;

  Check(SystemSymbolSize = 32, #$D2#$CF#$DA#$CD#$A6#$D2' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C9#$C8' '#$D0#$A6#$CB#$D4#$CF#$C7#$D2#$C1#$CD' 32x32');
  Check(SystemSymbolCount = 14, #$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C9#$C8' '#$D0#$A6#$CB#$D4#$CF#$C7#$D2#$C1#$CD'');
  Check(SystemSymbolName(SystemComputer) = #$F3#$C9#$D3#$D4#$C5#$CD#$C1'', #$CE#$C1#$DA#$D7#$C1' "'#$F3#$C9#$D3#$D4#$C5#$CD#$C1'"');
  Check(SystemSymbolName(SystemLanguage) = #$ED#$CF#$D7#$C1'', #$CE#$C1#$DA#$D7#$C1' "'#$ED#$CF#$D7#$C1'"');
  Check(SystemSymbolName(SystemUsers) = #$EB#$CF#$D2#$C9#$D3#$D4#$D5#$D7#$C1#$DE#$A6'', #$CE#$C1#$DA#$D7#$C1' "'#$EB#$CF#$D2#$C9#$D3#$D4#$D5#$D7#$C1#$DE#$A6'"');
  Check(SystemSymbolName(SystemSettings) = #$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1'', #$CE#$C1#$DA#$D7#$C1' "'#$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1'"');
  Check(SystemSymbolName(-1) = '', #$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');
  Check(SystemSymbolName(SystemSymbolCount) = '', #$A6#$CE#$C4#$C5#$CB#$D3' '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');
  Check(SystemSymbolInkCount(-1) = 0, #$CC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3'');
  Check(SystemSymbolInkCount(SystemSymbolCount) = 0,
    #$CC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0'');

  for I := 0 to SystemSymbolCount - 1 do
    Check(SystemSymbolName(I) = ExpectedNames[I],
      #$D3#$D4#$C1#$CC#$C5' '#$A6#$CD''''#$D1' '#$D4#$C1' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$CF#$C7#$CF' '#$DA#$CE#$C1#$CB#$C1' ' + IntToStr(I));

  { Кожна п╕ктограма мусить малюватися в межах свого полотна. }
  for I := 0 to SystemSymbolCount - 1 do
  begin
    Check(SystemSymbolName(I) <> '', #$CB#$CF#$D6#$CE#$C1' '#$D0#$A6#$CB#$D4#$CF#$C7#$D2#$C1#$CD#$C1' '#$CD#$C1#$A4' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$D5' '#$CE#$C1#$DA#$D7#$D5'');
    Ink := SystemSymbolInkCount(I);
    Check((Ink >= 24) and (Ink <= 500), #$D0#$A6#$CB#$D4#$CF#$C7#$D2#$C1#$CD#$C1' '#$CD#$C1#$A4' '#$D7#$C9#$D2#$C1#$DA#$CE#$D5' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7'');
  end;

  { Каталог не повинен м╕стити двох однакових растрових знак╕в або назв. }
  for I := 0 to SystemSymbolCount - 1 do
    for J := I + 1 to SystemSymbolCount - 1 do
    begin
      Check(SystemSymbolName(I) <> SystemSymbolName(J),
        #$D5#$CE#$A6#$CB#$C1#$CC#$D8#$CE#$A6' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$A6' '#$CE#$C1#$DA#$D7#$C9': ' + IntToStr(I) + ' / ' + IntToStr(J));
      FrameInit(F, SystemSymbolSize, SystemSymbolSize);
      FrameInit(Other, SystemSymbolSize, SystemSymbolSize);
      DrawSystemSymbol(F, 0, 0, I, False);
      DrawSystemSymbol(Other, 0, 0, J, False);
      SameGlyph := True;
      for Y := 0 to SystemSymbolSize - 1 do
        for X := 0 to SystemSymbolSize - 1 do
          if FrameGet(F, X, Y) <> FrameGet(Other, X, Y) then
            SameGlyph := False;
      Check(not SameGlyph,
        #$D5#$CE#$A6#$CB#$C1#$CC#$D8#$CE#$A6' '#$D3#$C9#$CC#$D5#$C5#$D4#$C9': ' + SystemSymbolName(I) + ' / ' +
        SystemSymbolName(J));
    end;

  { Прозор╕ п╕ксел╕ вс╕х 14 знак╕в збер╕гають в╕зерунок п╕д ними. }
  for I := 0 to SystemSymbolCount - 1 do
  begin
    FrameInit(F, SystemSymbolSize, SystemSymbolSize);
    for Y := 0 to SystemSymbolSize - 1 do
      for X := 0 to SystemSymbolSize - 1 do
        FrameSet(F, X, Y, ((X + Y) mod 3) = 0);
    FrameClone(F, Other);

    FrameInit(Scaled, SystemSymbolSize, SystemSymbolSize);
    DrawSystemSymbol(Scaled, 0, 0, I, False);
    DrawSystemSymbol(F, 0, 0, I, False);

    OverlaySafe := True;
    for Y := 0 to SystemSymbolSize - 1 do
      for X := 0 to SystemSymbolSize - 1 do
      begin
        ExpectedPixel := FrameGet(Other, X, Y) or FrameGet(Scaled, X, Y);
        if FrameGet(F, X, Y) <> ExpectedPixel then
          OverlaySafe := False;
      end;
    Check(OverlaySafe,
      #$D0#$D2#$CF#$DA#$CF#$D2#$C9#$CA' '#$C6#$CF#$CE' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$D7#$CD#$A6#$D3#$D4' '#$D0#$A6#$C4' '#$DA#$CE#$C1#$CB#$CF#$CD': ' + SystemSymbolName(I));
  end;

  { Часткове перемальовування не повинно виходити за TFrame.Clip. }
  for I := 0 to SystemSymbolCount - 1 do
  begin
    FrameInit(F, SystemSymbolSize, SystemSymbolSize);
    for Y := 0 to SystemSymbolSize - 1 do
      for X := 0 to SystemSymbolSize - 1 do
        FrameSet(F, X, Y, ((X + 2 * Y) mod 4) < 2);
    FrameClone(F, Other);

    FrameInit(Scaled, SystemSymbolSize, SystemSymbolSize);
    DrawSystemSymbol(Scaled, 0, 0, I, False);

    F.ClipOn := True;
    RgnAddRect(F.Clip, MakeRect(8, 8, 24, 24));
    DrawSystemSymbol(F, 0, 0, I, False);

    ClipSafe := True;
    for Y := 0 to SystemSymbolSize - 1 do
      for X := 0 to SystemSymbolSize - 1 do
      begin
        ExpectedPixel := FrameGet(Other, X, Y);
        if RgnContains(F.Clip, X, Y) and FrameGet(Scaled, X, Y) then
          ExpectedPixel := True;
        if FrameGet(F, X, Y) <> ExpectedPixel then
          ClipSafe := False;
      end;
    Check(ClipSafe,
      #$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$D0#$CF#$D7#$C1#$D6#$C1#$A4' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8' '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$CF#$C7#$CF' '#$CB#$C1#$C4#$D2#$D5': ' + SystemSymbolName(I));
  end;

  { Прозорий кут не стира╓ вже намальований вм╕ст. }
  FrameInit(F, 40, 40);
  FrameSet(F, 4, 4, True);
  DrawSystemSymbol(F, 4, 4, SystemComputer, False);
  Check(FrameGet(F, 4, 4), #$D0#$D2#$CF#$DA#$CF#$D2#$C9#$CA' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$D0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$A6#$CA' '#$C6#$CF#$CE'');

  { Кожна п╕ктограма залиша╓ прозорий одноп╕ксельний периметр. }
  for I := 0 to SystemSymbolCount - 1 do
  begin
    FrameInit(F, 32, 32);
    DrawSystemSymbol(F, 0, 0, I, False);
    BlackCount := 0;
    for X := 0 to 31 do
      if FrameGet(F, X, 0) or FrameGet(F, X, 31) then
        Inc(BlackCount);
    for Y := 1 to 30 do
      if FrameGet(F, 0, Y) or FrameGet(F, 31, Y) then
        Inc(BlackCount);
    Check(BlackCount = 0, #$D0#$D2#$CF#$DA#$CF#$D2#$C9#$CA' '#$D0#$C5#$D2#$C9#$CD#$C5#$D4#$D2': ' + SystemSymbolName(I));
  end;
  { Масштаб 2x ма╓ точно повторювати кожен лог╕чний п╕ксель блоком 2x2. }
  for I := 0 to SystemSymbolCount - 1 do
  begin
    FrameInit(F, SystemSymbolSize, SystemSymbolSize);
    FrameInitScaled(Scaled, SystemSymbolSize, SystemSymbolSize, 2);
    DrawSystemSymbol(F, 0, 0, I, False);
    DrawSystemSymbol(Scaled, 0, 0, I, False);
    ScaleExact := True;
    for Y := 0 to SystemSymbolSize - 1 do
      for X := 0 to SystemSymbolSize - 1 do
        for DY := 0 to 1 do
          for DX := 0 to 1 do
            if FrameGet(F, X, Y) <>
               FrameGetPhys(Scaled, X * 2 + DX, Y * 2 + DY) then
              ScaleExact := False;
    Check(ScaleExact, #$CD#$C1#$D3#$DB#$D4#$C1#$C2' 2x '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$C6#$CF#$D2#$CD#$D5': ' + SystemSymbolName(I));
  end;

  { ╤нверс╕я кожного знака залиша╓ чорним лише фон поза штрихами. }
  for I := 0 to SystemSymbolCount - 1 do
  begin
    FrameInit(F, 32, 32);
    for Y := 0 to 31 do
      for X := 0 to 31 do
        FrameSet(F, X, Y, True);
    DrawSystemSymbol(F, 0, 0, I, True);
    BlackCount := 0;
    for Y := 0 to 31 do
      for X := 0 to 31 do
        if FrameGet(F, X, Y) then
          Inc(BlackCount);
    Check(BlackCount = (32 * 32) - SystemSymbolInkCount(I),
      #$A6#$CE#$D7#$C5#$D2#$D3#$A6#$D1' '#$C2#$C5#$DA' '#$DA#$C1#$CC#$C9#$D7#$CB#$C9' '#$D0#$D2#$CF#$DA#$CF#$D2#$CF#$C7#$CF' '#$C6#$CF#$CE#$D5': ' + SystemSymbolName(I));
  end;

  { Кожен знак коректно обр╕за╓ться з ус╕х чотирьох бок╕в кадру. }
  for I := 0 to SystemSymbolCount - 1 do
  begin
    Ink := SystemSymbolInkCount(I);

    FrameInit(F, 16, 32);
    DrawSystemSymbol(F, -16, 0, I, False);
    BlackCount := CountFramePixels(F, 16, 32);
    Check((BlackCount > 0) and (BlackCount < Ink),
      #$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CE#$D1' '#$DA#$CC#$A6#$D7#$C1': ' + SystemSymbolName(I));

    FrameInit(F, 16, 32);
    DrawSystemSymbol(F, 0, 0, I, False);
    BlackCount := CountFramePixels(F, 16, 32);
    Check((BlackCount > 0) and (BlackCount < Ink),
      #$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CE#$D1' '#$D3#$D0#$D2#$C1#$D7#$C1': ' + SystemSymbolName(I));

    FrameInit(F, 32, 16);
    DrawSystemSymbol(F, 0, -16, I, False);
    BlackCount := CountFramePixels(F, 32, 16);
    Check((BlackCount > 0) and (BlackCount < Ink),
      #$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CE#$D1' '#$DA#$C7#$CF#$D2#$C9': ' + SystemSymbolName(I));

    FrameInit(F, 32, 16);
    DrawSystemSymbol(F, 0, 0, I, False);
    BlackCount := CountFramePixels(F, 32, 16);
    Check((BlackCount > 0) and (BlackCount < Ink),
      #$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CE#$D1' '#$DA#$CE#$C9#$DA#$D5': ' + SystemSymbolName(I));
  end;

  { Нев╕домий знак не повинен зм╕нювати кадр. }
  FrameInit(F, 32, 32);
  DrawSystemSymbol(F, 0, 0, -1, False);
  BlackCount := 0;
  for Y := 0 to 31 do
    for X := 0 to 31 do
      if FrameGet(F, X, Y) then
        Inc(BlackCount);
  Check(BlackCount = 0, #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$CD#$C1#$CC#$C0#$A4'');

  { Перев╕рки вставки знак╕в у в╕кно "Налаштування" повернуться разом ╕з нею (PR #1344). }
  WriteLn('vy_system_symbols selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7'');
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(Failures);
end.
