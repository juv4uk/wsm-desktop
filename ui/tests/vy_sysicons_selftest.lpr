{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест системних знаків 32x32: межі, унікальність, прозорість, інверсія та масштаб. }
program vy_sysicons_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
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
  { Прозорі пікселі мусять зберігати шахівницю під знаком. }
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
        'прозорість збережена: ' + SystemIconName(Icon));
    end;
end;

procedure CheckInverseDrawing(Icon: TSystemIcon; const Glyph: TFrame);
var
  PX, PY: LongInt;
begin
  { На чорному тлі інверсія має змінити лише пікселі штриха. }
  FrameInit(Inverse, SystemIconSize, SystemIconSize);
  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
      FrameSet(Inverse, PX, PY, True);

  DrawSystemIcon(Inverse, 0, 0, Icon, True);
  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
      Check(FrameGet(Inverse, PX, PY) = (not FrameGet(Glyph, PX, PY)),
        'точна інверсія: ' + SystemIconName(Icon));
end;

procedure CheckScaledDrawing(Icon: TSystemIcon; const Glyph: TFrame);
var
  PX, PY, SX, SY: LongInt;
begin
  { Кожен логічний піксель мусить стати точним блоком 2x2. }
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
  { Один піксель запасу з кожного боку: жоден штрих не виходить за 32x32. }
  FrameInit(Bounds, SystemIconSize + 2, SystemIconSize + 2);
  DrawSystemIcon(Bounds, 1, 1, Icon, False);
  for PX := 0 to SystemIconSize + 1 do
  begin
    Check(not FrameGet(Bounds, PX, 0), 'верхня межа 32x32: ' + SystemIconName(Icon));
    Check(not FrameGet(Bounds, PX, SystemIconSize + 1), 'нижня межа 32x32: ' + SystemIconName(Icon));
    Check(not FrameGet(Bounds, 0, PX), 'ліва межа 32x32: ' + SystemIconName(Icon));
    Check(not FrameGet(Bounds, SystemIconSize + 1, PX), 'права межа 32x32: ' + SystemIconName(Icon));
  end;
end;



{ Малювання поважає TRegion: поза областю пошкодження кадр не змінюється. }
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

  { Дві окремі ділянки імітують неперервну й острівну шкоду кадру. }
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
          'світлий знак поважає TRegion: ' + SystemIconName(Icon));

        Expected := FrameGet(FullInverse, PX, PY);
        Actual := FrameGet(PartialInverse, PX, PY);
        Check(Actual = Expected,
          'інверсний знак поважає TRegion: ' + SystemIconName(Icon));
      end
      else
      begin
        Expected := ((PX + PY) mod 2) = 0;
        Actual := FrameGet(Partial, PX, PY);
        Check(Actual = Expected,
          'світлий знак не малює поза TRegion: ' + SystemIconName(Icon));

        Actual := FrameGet(PartialInverse, PX, PY);
        Check(Actual,
          'інверсний знак не малює поза TRegion: ' + SystemIconName(Icon));
      end;
    end;
end;

{ Перевіряємо точне обрізання з усіх чотирьох сторін і чотирьох кутів. }
procedure CheckClippedDrawing(Icon: TSystemIcon; OffsetX, OffsetY: LongInt);
const
  Margin = 16;
var
  Clipped, Reference: TFrame;
  PX, PY: LongInt;
begin
  FrameInit(Clipped, SystemIconSize, SystemIconSize);
  DrawSystemIcon(Clipped, OffsetX, OffsetY, Icon, False);

  { Велике полотно зберігає повний знак; мале мусить бути його точним вікном. }
  FrameInit(Reference, SystemIconSize + Margin * 2,
    SystemIconSize + Margin * 2);
  DrawSystemIcon(Reference, Margin + OffsetX, Margin + OffsetY, Icon, False);

  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
      Check(FrameGet(Clipped, PX, PY) =
        FrameGet(Reference, PX + Margin, PY + Margin),
        'точне обрізання ' + SystemIconName(Icon) + ' (' +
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


{ Підписуємо реальне полотно шрифтом Вишнева; гліфи лишаються 32x32. }
procedure DrawCenteredText(var Sheet: TFrame; CenterX, Y: LongInt; const S: string);
begin
  DrawText(Sheet, CenterX - TextWidth(S) div 2, Y, S, True);
end;

function PreviewCaptionWidth(Icon: TSystemIcon): LongInt;
begin
  if Icon = siNextWindow then
  begin
    Result := TextWidth('Наступне');
    if TextWidth('вікно') > Result then
      Result := TextWidth('вікно');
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
    DrawCenteredText(CaptionFrame, 40, 9, 'вікно');
  end
  else
    DrawCenteredText(CaptionFrame, 40, 4, SystemIconName(Icon));
  Check(BlackPixels(CaptionFrame) > 0,
    'український підпис справді малюється: ' + SystemIconName(Icon));
end;

{ Записує реальне полотно всіх знаків у PBM P1; дві колонки дають місце українським назвам. }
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
  DrawText(Sheet, MarginX, 2, 'Системні дії 32x32', True);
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
      DrawCenteredText(Sheet, CenterX, CellY + 42, 'вікно');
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
  WriteLn('Збережено контактний аркуш 32x32 з українськими підписами: ', Path);
end;


{ Невідомі індекси - безпечна порожня операція: кадр не змінюється. }
procedure CheckInvalidIcon(Index: LongInt);
var
  PX, PY: LongInt;
  InvalidIcon: TSystemIcon;
begin
  InvalidIcon := TSystemIcon(Index);
  Check(SystemIconName(InvalidIcon) = '',
    'невідомий індекс не має назви: ' + IntToStr(Index));
  Check(SystemIconInkCount(InvalidIcon) = 0,
    'невідомий індекс не має чорнильних пікселів: ' + IntToStr(Index));

  FrameInit(Plain, SystemIconSize, SystemIconSize);
  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
      FrameSet(Plain, PX, PY, ((PX + PY) mod 2) = 0);
  BeforeInvalidDraw := Signature(Plain);
  DrawSystemIcon(Plain, 0, 0, InvalidIcon, False);
  Check(Signature(Plain) = BeforeInvalidDraw,
    'невідомий індекс не змінює кадр: ' + IntToStr(Index));
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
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
  Check(SystemIconCount = Ord(High(TSystemIcon)) + 1, 'кількість відповідає переліку');
  Check(HasAllGlyphs('Світле'), 'шрифт має всі символи мітки світлого режиму');
  Check(HasAllGlyphs('Темне'), 'шрифт має всі символи мітки темного режиму');
  Check(TextWidth('Світле') <= 56, 'мітка світлого режиму вміщується у свою колонку');
  Check(TextWidth('Темне') <= 56, 'мітка темного режиму вміщується у свою колонку');

  for I := Ord(Low(TSystemIcon)) to Ord(High(TSystemIcon)) do
  begin
    Icon := TSystemIcon(I);
    Check(SystemIconName(Icon) <> '', 'кожен знак має українську назву');
    Check(HasAllGlyphs(SystemIconName(Icon)),
      'шрифт Вишнева має всі літери підпису: ' + SystemIconName(Icon));
    Check(PreviewCaptionWidth(Icon) <= 76,
      'назва вміщується в підпис: ' + SystemIconName(Icon));
    CheckCaptionDrawing(Icon);

    FrameInit(Plain, SystemIconSize, SystemIconSize);
    DrawSystemIcon(Plain, 0, 0, Icon, False);
    Check(BlackPixels(Plain) > 0, 'знак не порожній: ' + SystemIconName(Icon));
    Check(BlackPixels(Plain) = SystemIconInkCount(Icon),
      'підрахунок штрихів: ' + SystemIconName(Icon));
    Signatures[Icon] := Signature(Plain);
    if Icon = siCancel then
    begin
      Check(FrameGet(Plain, 16, 16), 'скасування має центральне перехрестя');
      Check(FrameGet(Plain, 10, 10) and FrameGet(Plain, 22, 22),
        'скасування має першу діагональ');
      Check(FrameGet(Plain, 22, 10) and FrameGet(Plain, 10, 22),
        'скасування має другу діагональ');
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

  { Частково винесений за край знак відсікається кадровим буфером. }
  FrameInit(F, 10, 10);
  DrawSystemIcon(F, -4, -4, siMenu, False);
  Check(BlackPixels(F) > 0, 'частковий знак обрізається, а не зникає');

  WriteLn('vy_sysicons selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
