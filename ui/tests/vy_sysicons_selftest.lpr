{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест системних знак╕в 32x32: меж╕, ун╕кальн╕сть, прозор╕сть, ╕нверс╕я та масштаб. }
program vy_sysicons_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
        'прозор╕сть збережена: ' + SystemIconName(Icon));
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
        'точна ╕нверс╕я: ' + SystemIconName(Icon));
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
            'точний масштаб 2x: ' + SystemIconName(Icon));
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
    Check(not FrameGet(Bounds, PX, 0), 'верхня межа 32x32: ' + SystemIconName(Icon));
    Check(not FrameGet(Bounds, PX, SystemIconSize + 1), 'нижня межа 32x32: ' + SystemIconName(Icon));
    Check(not FrameGet(Bounds, 0, PX), 'л╕ва межа 32x32: ' + SystemIconName(Icon));
    Check(not FrameGet(Bounds, SystemIconSize + 1, PX), 'права межа 32x32: ' + SystemIconName(Icon));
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
          'св╕тлий знак поважа╓ TRegion: ' + SystemIconName(Icon));

        Expected := FrameGet(FullInverse, PX, PY);
        Actual := FrameGet(PartialInverse, PX, PY);
        Check(Actual = Expected,
          '╕нверсний знак поважа╓ TRegion: ' + SystemIconName(Icon));
      end
      else
      begin
        Expected := ((PX + PY) mod 2) = 0;
        Actual := FrameGet(Partial, PX, PY);
        Check(Actual = Expected,
          'св╕тлий знак не малю╓ поза TRegion: ' + SystemIconName(Icon));

        Actual := FrameGet(PartialInverse, PX, PY);
        Check(Actual,
          '╕нверсний знак не малю╓ поза TRegion: ' + SystemIconName(Icon));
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
        'точне обр╕зання ' + SystemIconName(Icon) + ' (' +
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
    Result := TextWidth('Наступне');
    if TextWidth('в╕кно') > Result then
      Result := TextWidth('в╕кно');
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
    DrawCenteredText(CaptionFrame, 40, 0, 'Наступне');
    DrawCenteredText(CaptionFrame, 40, 9, 'в╕кно');
  end
  else
    DrawCenteredText(CaptionFrame, 40, 4, SystemIconName(Icon));
  Check(BlackPixels(CaptionFrame) > 0,
    'укра╖нський п╕дпис справд╕ малю╓ться: ' + SystemIconName(Icon));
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
  DrawText(Sheet, MarginX, 2, 'Системн╕ д╕╖ 32x32', True);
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
      DrawCenteredText(Sheet, CenterX, CellY + 34, 'Наступне');
      DrawCenteredText(Sheet, CenterX, CellY + 42, 'в╕кно');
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
  WriteLn('Збережено контактний аркуш 32x32 з укра╖нськими п╕дписами: ', Path);
end;


{ Нев╕дом╕ ╕ндекси - безпечна порожня операц╕я: кадр не зм╕ню╓ться. }
procedure CheckInvalidIcon(Index: LongInt);
var
  PX, PY: LongInt;
  InvalidIcon: TSystemIcon;
begin
  InvalidIcon := TSystemIcon(Index);
  Check(SystemIconName(InvalidIcon) = '',
    'нев╕домий ╕ндекс не ма╓ назви: ' + IntToStr(Index));
  Check(SystemIconInkCount(InvalidIcon) = 0,
    'нев╕домий ╕ндекс не ма╓ чорнильних п╕ксел╕в: ' + IntToStr(Index));

  FrameInit(Plain, SystemIconSize, SystemIconSize);
  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
      FrameSet(Plain, PX, PY, ((PX + PY) mod 2) = 0);
  BeforeInvalidDraw := Signature(Plain);
  DrawSystemIcon(Plain, 0, 0, InvalidIcon, False);
  Check(Signature(Plain) = BeforeInvalidDraw,
    'нев╕домий ╕ндекс не зм╕ню╓ кадр: ' + IntToStr(Index));
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 2) and (ParamStr(1) = '--preview') then
  begin
    WritePreview(ParamStr(2));
    Halt(0);
  end;
  if (ParamCount <> 0) and
     not ((ParamCount = 1) and (ParamStr(1) = '--selftest')) then
  begin
    WriteLn('Використання: sysicons-selftest [--selftest | --preview PATH]');
    Halt(2);
  end;

  Failures := 0;
  Check(SystemIconCount = Ord(High(TSystemIcon)) + 1, 'к╕льк╕сть в╕дпов╕да╓ перел╕ку');
  Check(HasAllGlyphs('Св╕тле'), 'шрифт ма╓ вс╕ символи м╕тки св╕тлого режиму');
  Check(HasAllGlyphs('Темне'), 'шрифт ма╓ вс╕ символи м╕тки темного режиму');
  Check(TextWidth('Св╕тле') <= 56, 'м╕тка св╕тлого режиму вм╕щу╓ться у свою колонку');
  Check(TextWidth('Темне') <= 56, 'м╕тка темного режиму вм╕щу╓ться у свою колонку');

  for I := Ord(Low(TSystemIcon)) to Ord(High(TSystemIcon)) do
  begin
    Icon := TSystemIcon(I);
    Check(SystemIconName(Icon) <> '', 'кожен знак ма╓ укра╖нську назву');
    Check(HasAllGlyphs(SystemIconName(Icon)),
      'шрифт Вишнева ма╓ вс╕ л╕тери п╕дпису: ' + SystemIconName(Icon));
    Check(PreviewCaptionWidth(Icon) <= 76,
      'назва вм╕щу╓ться в п╕дпис: ' + SystemIconName(Icon));
    CheckCaptionDrawing(Icon);

    FrameInit(Plain, SystemIconSize, SystemIconSize);
    DrawSystemIcon(Plain, 0, 0, Icon, False);
    Check(BlackPixels(Plain) > 0, 'знак не порожн╕й: ' + SystemIconName(Icon));
    Check(BlackPixels(Plain) = SystemIconInkCount(Icon),
      'п╕драхунок штрих╕в: ' + SystemIconName(Icon));
    Signatures[Icon] := Signature(Plain);
    if Icon = siCancel then
    begin
      Check(FrameGet(Plain, 16, 16), 'скасування ма╓ центральне перехрестя');
      Check(FrameGet(Plain, 10, 10) and FrameGet(Plain, 22, 22),
        'скасування ма╓ першу д╕агональ');
      Check(FrameGet(Plain, 22, 10) and FrameGet(Plain, 10, 22),
        'скасування ма╓ другу д╕агональ');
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
        'знаки не дублюються: ' + SystemIconName(TSystemIcon(I)) + ' / ' +
        SystemIconName(TSystemIcon(J)));

  CheckInvalidIcon(-1);
  CheckInvalidIcon(SystemIconCount);

  { Частково винесений за край знак в╕дс╕ка╓ться кадровим буфером. }
  FrameInit(F, 10, 10);
  DrawSystemIcon(F, -4, -4, siMenu, False);
  Check(BlackPixels(F) > 0, 'частковий знак обр╕за╓ться, а не зника╓');

  WriteLn('vy_sysicons selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
