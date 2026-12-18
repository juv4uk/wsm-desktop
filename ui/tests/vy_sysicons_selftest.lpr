{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест системних знак╕в 32x32: меж╕, ун╕кальн╕сть, прозор╕сть, ╕нверс╕я та масштаб. }
program vy_sysicons_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_region, vy_frame, vy_text, vy_sysicons;

var
  Failures: LongInt;
  F, Plain, Scaled, Inverse, Bounds: TFrame;
  I, J: LongInt;
  Icon: TSystemIcon;
  Signatures: array[TSystemIcon] of string;
  BeforeInvalidDraw: string;
  
procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function BlackPixels(const Frame: TFrame): LongInt;
var
  PX, PY: LongInt;
begin
  Result := 0;
  for PY := 0 to FrameH(Frame) - 1 do
    for PX := 0 to FrameW(Frame) - 1 do
      if FrameGet(Frame, PX, PY) then
        Inc(Result);
end;

function HasAllGlyphs(const S: string): Boolean;
var
  At, CodePoint: LongInt;
begin
  Result := True;
  At := 1;
  while At <= Length(S) do
  begin
    CodePoint := NextCodePoint(S, At);
    if not HasGlyph(CodePoint) then
      Exit(False);
  end;
end;

function Signature(const Frame: TFrame): string;
var
  PX, PY, At: LongInt;
begin
  SetLength(Result, FrameW(Frame) * FrameH(Frame));
  At := 1;
  for PY := 0 to FrameH(Frame) - 1 do
    for PX := 0 to FrameW(Frame) - 1 do
    begin
      if FrameGet(Frame, PX, PY) then
        Result[At] := '1'
      else
        Result[At] := '0';
      Inc(At);
    end;
end;

procedure CheckTransparentDrawing(Icon: TSystemIcon; const Glyph: TFrame);
var
  PX, PY: LongInt;
  Wanted: Boolean;
begin
  { Прозор╕ п╕ксел╕ мусять збер╕гати шах╕вницю п╕д знаком. }
  FrameInit(F, SystemIconSize, SystemIconSize);
  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
      FrameSet(F, PX, PY, ((PX + PY) mod 2) = 0);

  DrawSystemIcon(F, 0, 0, Icon, False);
  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
    begin
      Wanted := FrameGet(Glyph, PX, PY) or (((PX + PY) mod 2) = 0);
      Check(FrameGet(F, PX, PY) = Wanted,
        #$D0#$D2#$CF#$DA#$CF#$D2#$A6#$D3#$D4#$D8' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$C1': ' + SystemIconName(Icon));
    end;
end;

procedure CheckInverseDrawing(Icon: TSystemIcon; const Glyph: TFrame);
var
  PX, PY: LongInt;
begin
  { На чорному тл╕ ╕нверс╕я ма╓ зм╕нити лише п╕ксел╕ штриха. }
  FrameInit(Inverse, SystemIconSize, SystemIconSize);
  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
      FrameSet(Inverse, PX, PY, True);

  DrawSystemIcon(Inverse, 0, 0, Icon, True);
  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
      Check(FrameGet(Inverse, PX, PY) = (not FrameGet(Glyph, PX, PY)),
        #$D4#$CF#$DE#$CE#$C1' '#$A6#$CE#$D7#$C5#$D2#$D3#$A6#$D1': ' + SystemIconName(Icon));
end;

procedure CheckScaledDrawing(Icon: TSystemIcon; const Glyph: TFrame);
var
  PX, PY, SX, SY: LongInt;
begin
  { Кожен лог╕чний п╕ксель мусить стати точним блоком 2x2. }
  FrameInitScaled(Scaled, SystemIconSize, SystemIconSize, 2);
  DrawSystemIcon(Scaled, 0, 0, Icon, False);
  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
      for SY := 0 to 1 do
        for SX := 0 to 1 do
          Check(FrameGetPhys(Scaled, PX * 2 + SX, PY * 2 + SY) =
            FrameGet(Glyph, PX, PY),
            #$D4#$CF#$DE#$CE#$C9#$CA' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2' 2x: ' + SystemIconName(Icon));
end;

procedure CheckIconBounds(Icon: TSystemIcon);
var
  PX: LongInt;
begin
  { Один п╕ксель запасу з кожного боку: жоден штрих не виходить за 32x32. }
  FrameInit(Bounds, SystemIconSize + 2, SystemIconSize + 2);
  DrawSystemIcon(Bounds, 1, 1, Icon, False);
  for PX := 0 to SystemIconSize + 1 do
  begin
    Check(not FrameGet(Bounds, PX, 0), #$D7#$C5#$D2#$C8#$CE#$D1' '#$CD#$C5#$D6#$C1' 32x32: ' + SystemIconName(Icon));
    Check(not FrameGet(Bounds, PX, SystemIconSize + 1), #$CE#$C9#$D6#$CE#$D1' '#$CD#$C5#$D6#$C1' 32x32: ' + SystemIconName(Icon));
    Check(not FrameGet(Bounds, 0, PX), #$CC#$A6#$D7#$C1' '#$CD#$C5#$D6#$C1' 32x32: ' + SystemIconName(Icon));
    Check(not FrameGet(Bounds, SystemIconSize + 1, PX), #$D0#$D2#$C1#$D7#$C1' '#$CD#$C5#$D6#$C1' 32x32: ' + SystemIconName(Icon));
  end;
end;



{ Малювання поважа╓ TRegion: поза областю пошкодження кадр не зм╕ню╓ться. }
procedure CheckRegionClipping(Icon: TSystemIcon);
var
  Full, Partial, FullInverse, PartialInverse: TFrame;
  PX, PY: LongInt;
  BackgroundPixel, Expected, Actual, InsideClip: Boolean;
begin
  FrameInit(Full, SystemIconSize, SystemIconSize);
  FrameInit(Partial, SystemIconSize, SystemIconSize);
  FrameInit(FullInverse, SystemIconSize, SystemIconSize);
  FrameInit(PartialInverse, SystemIconSize, SystemIconSize);
  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
    begin
      BackgroundPixel := ((PX + PY) mod 2) = 0;
      FrameSet(Full, PX, PY, BackgroundPixel);
      FrameSet(Partial, PX, PY, BackgroundPixel);
      FrameSet(FullInverse, PX, PY, True);
      FrameSet(PartialInverse, PX, PY, True);
    end;

  { Дв╕ окрем╕ д╕лянки ╕м╕тують неперервну й остр╕вну шкоду кадру. }
  SetLength(Partial.Clip, 2);
  Partial.Clip[0] := MakeRect(2, 3, 14, 29);
  Partial.Clip[1] := MakeRect(20, 5, 30, 24);
  Partial.ClipOn := True;
  PartialInverse.Clip := Copy(Partial.Clip, 0, Length(Partial.Clip));
  PartialInverse.ClipOn := True;

  DrawSystemIcon(Full, 0, 0, Icon, False);
  DrawSystemIcon(Partial, 0, 0, Icon, False);
  DrawSystemIcon(FullInverse, 0, 0, Icon, True);
  DrawSystemIcon(PartialInverse, 0, 0, Icon, True);

  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
    begin
      InsideClip := ((PX >= 2) and (PX < 14) and (PY >= 3) and (PY < 29)) or
        ((PX >= 20) and (PX < 30) and (PY >= 5) and (PY < 24));
      if InsideClip then
      begin
        Expected := FrameGet(Full, PX, PY);
        Actual := FrameGet(Partial, PX, PY);
        Check(Actual = Expected,
          #$D3#$D7#$A6#$D4#$CC#$C9#$CA' '#$DA#$CE#$C1#$CB' '#$D0#$CF#$D7#$C1#$D6#$C1#$A4' TRegion: ' + SystemIconName(Icon));

        Expected := FrameGet(FullInverse, PX, PY);
        Actual := FrameGet(PartialInverse, PX, PY);
        Check(Actual = Expected,
          #$A6#$CE#$D7#$C5#$D2#$D3#$CE#$C9#$CA' '#$DA#$CE#$C1#$CB' '#$D0#$CF#$D7#$C1#$D6#$C1#$A4' TRegion: ' + SystemIconName(Icon));
      end
      else
      begin
        Expected := ((PX + PY) mod 2) = 0;
        Actual := FrameGet(Partial, PX, PY);
        Check(Actual = Expected,
          #$D3#$D7#$A6#$D4#$CC#$C9#$CA' '#$DA#$CE#$C1#$CB' '#$CE#$C5' '#$CD#$C1#$CC#$C0#$A4' '#$D0#$CF#$DA#$C1' TRegion: ' + SystemIconName(Icon));

        Actual := FrameGet(PartialInverse, PX, PY);
        Check(Actual,
          #$A6#$CE#$D7#$C5#$D2#$D3#$CE#$C9#$CA' '#$DA#$CE#$C1#$CB' '#$CE#$C5' '#$CD#$C1#$CC#$C0#$A4' '#$D0#$CF#$DA#$C1' TRegion: ' + SystemIconName(Icon));
      end;
    end;
end;

{ Перев╕ря╓мо точне обр╕зання з ус╕х чотирьох стор╕н ╕ чотирьох кут╕в. }
procedure CheckClippedDrawing(Icon: TSystemIcon; OffsetX, OffsetY: LongInt);
const
  Margin = 16;
var
  Clipped, Reference: TFrame;
  PX, PY: LongInt;
begin
  FrameInit(Clipped, SystemIconSize, SystemIconSize);
  DrawSystemIcon(Clipped, OffsetX, OffsetY, Icon, False);

  { Велике полотно збер╕га╓ повний знак; мале мусить бути його точним в╕кном. }
  FrameInit(Reference, SystemIconSize + Margin * 2,
    SystemIconSize + Margin * 2);
  DrawSystemIcon(Reference, Margin + OffsetX, Margin + OffsetY, Icon, False);

  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
      Check(FrameGet(Clipped, PX, PY) =
        FrameGet(Reference, PX + Margin, PY + Margin),
        #$D4#$CF#$DE#$CE#$C5' '#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CE#$D1' ' + SystemIconName(Icon) + ' (' +
        IntToStr(OffsetX) + ',' + IntToStr(OffsetY) + ')');
end;

procedure CheckIconClipping(Icon: TSystemIcon);
const
  Offsets: array[0..7, 0..1] of LongInt = (
    (-8, 0), (8, 0), (0, -8), (0, 8),
    (-8, -8), (8, -8), (-8, 8), (8, 8)
  );
var
  I: LongInt;
begin
  for I := Low(Offsets) to High(Offsets) do
    CheckClippedDrawing(Icon, Offsets[I, 0], Offsets[I, 1]);
end;


{ П╕дпису╓мо реальне полотно шрифтом Вишнева; гл╕фи лишаються 32x32. }
procedure DrawCenteredText(var Sheet: TFrame; CenterX, Y: LongInt; const S: string);
begin
  DrawText(Sheet, CenterX - TextWidth(S) div 2, Y, S, True);
end;

function PreviewCaptionWidth(Icon: TSystemIcon): LongInt;
begin
  if Icon = siNextWindow then
  begin
    Result := TextWidth(#$EE#$C1#$D3#$D4#$D5#$D0#$CE#$C5'');
    if TextWidth(#$D7#$A6#$CB#$CE#$CF'') > Result then
      Result := TextWidth(#$D7#$A6#$CB#$CE#$CF'');
  end
  else
    Result := TextWidth(SystemIconName(Icon));
end;

procedure CheckCaptionDrawing(Icon: TSystemIcon);
var
  CaptionFrame: TFrame;
begin
  FrameInit(CaptionFrame, 80, 18);
  if Icon = siNextWindow then
  begin
    DrawCenteredText(CaptionFrame, 40, 0, #$EE#$C1#$D3#$D4#$D5#$D0#$CE#$C5'');
    DrawCenteredText(CaptionFrame, 40, 9, #$D7#$A6#$CB#$CE#$CF'');
  end
  else
    DrawCenteredText(CaptionFrame, 40, 4, SystemIconName(Icon));
  Check(BlackPixels(CaptionFrame) > 0,
    #$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$C9#$CA' '#$D0#$A6#$C4#$D0#$C9#$D3' '#$D3#$D0#$D2#$C1#$D7#$C4#$A6' '#$CD#$C1#$CC#$C0#$A4#$D4#$D8#$D3#$D1': ' + SystemIconName(Icon));
end;

{ Запису╓ реальне полотно вс╕х знак╕в у PBM P1; дв╕ колонки дають м╕сце укра╖нським назвам. }
procedure WritePreview(const Path: string);
const
  PreviewColumns = 2;
  PreviewRows = (SystemIconCount + PreviewColumns - 1) div PreviewColumns;
  CellWidth = 80;
  CellHeight = 52;
  CellGap = 8;
  MarginX = 4;
  GridTop = 17;
  PreviewWidth = MarginX * 2 + PreviewColumns * CellWidth + (PreviewColumns - 1) * CellGap;
  PreviewHeight = GridTop + PreviewRows * CellHeight;
var
  Sheet: TFrame;
  PBM: TextFile;
  K, X, Y, CellX, CellY, IconX, CenterX: LongInt;
  Icon: TSystemIcon;
  Caption: string;
begin
  FrameInit(Sheet, PreviewWidth, PreviewHeight);
  DrawText(Sheet, MarginX, 2, #$F3#$C9#$D3#$D4#$C5#$CD#$CE#$A6' '#$C4#$A6#$A7' 32x32', True);
  HLine(Sheet, MarginX, PreviewWidth - MarginX, 13, True);

  for K := 0 to SystemIconCount - 1 do
  begin
    Icon := TSystemIcon(K);
    CellX := MarginX + (K mod PreviewColumns) * (CellWidth + CellGap);
    CellY := GridTop + (K div PreviewColumns) * CellHeight;
    IconX := CellX + (CellWidth - SystemIconSize) div 2;
    CenterX := CellX + CellWidth div 2;

    DrawSystemIcon(Sheet, IconX, CellY, Icon, False);
    Caption := SystemIconName(Icon);
    if Icon = siNextWindow then
    begin
      DrawCenteredText(Sheet, CenterX, CellY + 34, #$EE#$C1#$D3#$D4#$D5#$D0#$CE#$C5'');
      DrawCenteredText(Sheet, CenterX, CellY + 42, #$D7#$A6#$CB#$CE#$CF'');
    end
    else
      DrawCenteredText(Sheet, CenterX, CellY + 36, Caption);
  end;

  AssignFile(PBM, Path);
  Rewrite(PBM);
  try
    Writeln(PBM, 'P1');
    Writeln(PBM, '# WSM system icons; each glyph is 32x32; two columns; Ukrainian captions');
    for K := 0 to SystemIconCount - 1 do
      Writeln(PBM, '# ', K, ' ', SystemIconName(TSystemIcon(K)));
    Writeln(PBM, PreviewWidth, ' ', PreviewHeight);
    for Y := 0 to PreviewHeight - 1 do
    begin
      for X := 0 to PreviewWidth - 1 do
      begin
        if X > 0 then
          Write(PBM, ' ');
        if FrameGet(Sheet, X, Y) then
          Write(PBM, '1')
        else
          Write(PBM, '0');
      end;
      Writeln(PBM);
    end;
  finally
    CloseFile(PBM);
  end;
  WriteLn(#$FA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF' '#$CB#$CF#$CE#$D4#$C1#$CB#$D4#$CE#$C9#$CA' '#$C1#$D2#$CB#$D5#$DB' 32x32 '#$DA' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$C9#$CD#$C9' '#$D0#$A6#$C4#$D0#$C9#$D3#$C1#$CD#$C9': ', Path);
end;


{ Нев╕дом╕ ╕ндекси - безпечна порожня операц╕я: кадр не зм╕ню╓ться. }
procedure CheckInvalidIcon(Index: LongInt);
var
  PX, PY: LongInt;
  InvalidIcon: TSystemIcon;
begin
  InvalidIcon := TSystemIcon(Index);
  Check(SystemIconName(InvalidIcon) = '',
    #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$CE#$C5' '#$CD#$C1#$A4' '#$CE#$C1#$DA#$D7#$C9': ' + IntToStr(Index));
  Check(SystemIconInkCount(InvalidIcon) = 0,
    #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$CE#$C5' '#$CD#$C1#$A4' '#$DE#$CF#$D2#$CE#$C9#$CC#$D8#$CE#$C9#$C8' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7': ' + IntToStr(Index));

  FrameInit(Plain, SystemIconSize, SystemIconSize);
  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
      FrameSet(Plain, PX, PY, ((PX + PY) mod 2) = 0);
  BeforeInvalidDraw := Signature(Plain);
  DrawSystemIcon(Plain, 0, 0, InvalidIcon, False);
  Check(Signature(Plain) = BeforeInvalidDraw,
    #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$CB#$C1#$C4#$D2': ' + IntToStr(Index));
end;

begin
  if (ParamCount = 2) and (ParamStr(1) = '--preview') then
  begin
    WritePreview(ParamStr(2));
    Halt(0);
  end;
  if (ParamCount <> 0) and
     not ((ParamCount = 1) and (ParamStr(1) = '--selftest')) then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': sysicons-selftest [--selftest | --preview PATH]');
    Halt(2);
  end;

  Failures := 0;
  Check(SystemIconCount = Ord(High(TSystemIcon)) + 1, #$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$C1#$A4' '#$D0#$C5#$D2#$C5#$CC#$A6#$CB#$D5'');
  Check(HasAllGlyphs(#$F3#$D7#$A6#$D4#$CC#$C5''), #$DB#$D2#$C9#$C6#$D4' '#$CD#$C1#$A4' '#$D7#$D3#$A6' '#$D3#$C9#$CD#$D7#$CF#$CC#$C9' '#$CD#$A6#$D4#$CB#$C9' '#$D3#$D7#$A6#$D4#$CC#$CF#$C7#$CF' '#$D2#$C5#$D6#$C9#$CD#$D5'');
  Check(HasAllGlyphs(#$F4#$C5#$CD#$CE#$C5''), #$DB#$D2#$C9#$C6#$D4' '#$CD#$C1#$A4' '#$D7#$D3#$A6' '#$D3#$C9#$CD#$D7#$CF#$CC#$C9' '#$CD#$A6#$D4#$CB#$C9' '#$D4#$C5#$CD#$CE#$CF#$C7#$CF' '#$D2#$C5#$D6#$C9#$CD#$D5'');
  Check(TextWidth(#$F3#$D7#$A6#$D4#$CC#$C5'') <= 56, #$CD#$A6#$D4#$CB#$C1' '#$D3#$D7#$A6#$D4#$CC#$CF#$C7#$CF' '#$D2#$C5#$D6#$C9#$CD#$D5' '#$D7#$CD#$A6#$DD#$D5#$A4#$D4#$D8#$D3#$D1' '#$D5' '#$D3#$D7#$CF#$C0' '#$CB#$CF#$CC#$CF#$CE#$CB#$D5'');
  Check(TextWidth(#$F4#$C5#$CD#$CE#$C5'') <= 56, #$CD#$A6#$D4#$CB#$C1' '#$D4#$C5#$CD#$CE#$CF#$C7#$CF' '#$D2#$C5#$D6#$C9#$CD#$D5' '#$D7#$CD#$A6#$DD#$D5#$A4#$D4#$D8#$D3#$D1' '#$D5' '#$D3#$D7#$CF#$C0' '#$CB#$CF#$CC#$CF#$CE#$CB#$D5'');

  for I := Ord(Low(TSystemIcon)) to Ord(High(TSystemIcon)) do
  begin
    Icon := TSystemIcon(I);
    Check(SystemIconName(Icon) <> '', #$CB#$CF#$D6#$C5#$CE' '#$DA#$CE#$C1#$CB' '#$CD#$C1#$A4' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$D5' '#$CE#$C1#$DA#$D7#$D5'');
    Check(HasAllGlyphs(SystemIconName(Icon)),
      #$DB#$D2#$C9#$C6#$D4' '#$F7#$C9#$DB#$CE#$C5#$D7#$C1' '#$CD#$C1#$A4' '#$D7#$D3#$A6' '#$CC#$A6#$D4#$C5#$D2#$C9' '#$D0#$A6#$C4#$D0#$C9#$D3#$D5': ' + SystemIconName(Icon));
    Check(PreviewCaptionWidth(Icon) <= 76,
      #$CE#$C1#$DA#$D7#$C1' '#$D7#$CD#$A6#$DD#$D5#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$D0#$A6#$C4#$D0#$C9#$D3': ' + SystemIconName(Icon));
    CheckCaptionDrawing(Icon);

    FrameInit(Plain, SystemIconSize, SystemIconSize);
    DrawSystemIcon(Plain, 0, 0, Icon, False);
    Check(BlackPixels(Plain) > 0, #$DA#$CE#$C1#$CB' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA': ' + SystemIconName(Icon));
    Check(BlackPixels(Plain) = SystemIconInkCount(Icon),
      #$D0#$A6#$C4#$D2#$C1#$C8#$D5#$CE#$CF#$CB' '#$DB#$D4#$D2#$C9#$C8#$A6#$D7': ' + SystemIconName(Icon));
    Signatures[Icon] := Signature(Plain);
    if Icon = siCancel then
    begin
      Check(FrameGet(Plain, 16, 16), #$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$CD#$C1#$A4' '#$C3#$C5#$CE#$D4#$D2#$C1#$CC#$D8#$CE#$C5' '#$D0#$C5#$D2#$C5#$C8#$D2#$C5#$D3#$D4#$D1'');
      Check(FrameGet(Plain, 10, 10) and FrameGet(Plain, 22, 22),
        #$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$CD#$C1#$A4' '#$D0#$C5#$D2#$DB#$D5' '#$C4#$A6#$C1#$C7#$CF#$CE#$C1#$CC#$D8'');
      Check(FrameGet(Plain, 22, 10) and FrameGet(Plain, 10, 22),
        #$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$CD#$C1#$A4' '#$C4#$D2#$D5#$C7#$D5' '#$C4#$A6#$C1#$C7#$CF#$CE#$C1#$CC#$D8'');
    end;

    CheckTransparentDrawing(Icon, Plain);
    CheckInverseDrawing(Icon, Plain);
    CheckScaledDrawing(Icon, Plain);
    CheckIconBounds(Icon);
    CheckIconClipping(Icon);
    CheckRegionClipping(Icon);
  end;

  for I := Ord(Low(TSystemIcon)) to Ord(High(TSystemIcon)) do
    for J := I + 1 to Ord(High(TSystemIcon)) do
      Check(Signatures[TSystemIcon(I)] <> Signatures[TSystemIcon(J)],
        #$DA#$CE#$C1#$CB#$C9' '#$CE#$C5' '#$C4#$D5#$C2#$CC#$C0#$C0#$D4#$D8#$D3#$D1': ' + SystemIconName(TSystemIcon(I)) + ' / ' +
        SystemIconName(TSystemIcon(J)));

  CheckInvalidIcon(-1);
  CheckInvalidIcon(SystemIconCount);

  { Частково винесений за край знак в╕дс╕ка╓ться кадровим буфером. }
  FrameInit(F, 10, 10);
  DrawSystemIcon(F, -4, -4, siMenu, False);
  Check(BlackPixels(F) > 0, #$DE#$C1#$D3#$D4#$CB#$CF#$D7#$C9#$CA' '#$DA#$CE#$C1#$CB' '#$CF#$C2#$D2#$A6#$DA#$C1#$A4#$D4#$D8#$D3#$D1', '#$C1' '#$CE#$C5' '#$DA#$CE#$C9#$CB#$C1#$A4'');

  WriteLn('vy_sysicons selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7'');
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(Failures);
end.
