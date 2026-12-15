{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перевіряє реальну сцену системних знаків, а не лише окремий модуль малювання. }
program vy_sysicons_scene_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_text, vy_scene, vy_sysicons;

const
  Columns = 4;
  CellWidth = 216;
  CellHeight = 148;
  CellGapX = 8;
  CellGapY = 8;
  Left = 32;
  Top = 60;

var
  F, Glyph: TFrame;
  Failures, I, Col, Row, CellX, CellY, IconX, InverseX, Ink, CaptionInk, LightLabelInk, DarkLabelInk, FooterInk, X, Y: LongInt;
  PixelsMatch: Boolean;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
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

function CountRect(const Frame: TFrame; X1, Y1, X2, Y2: LongInt): LongInt;
var
  X, Y: LongInt;
begin
  Result := 0;
  for Y := Y1 to Y2 - 1 do
    for X := X1 to X2 - 1 do
      if FrameGet(Frame, X, Y) then
        Inc(Result);
end;

begin
  Failures := 0;
  SceneScale := 1;
  Check(BuildScene('sysicons', F), 'сцена sysicons існує');
  Check((FrameW(F) = ShowcaseWidth) and (FrameH(F) = ShowcaseHeight),
    'сцена має полотно 960×540');
  Check(HasAllGlyphs(SystemIconsSceneTitle),
    'заголовок використовує наявні гліфи шрифту');
  Check(HasAllGlyphs(SystemIconsSceneSubtitle),
    'підзаголовок використовує наявні гліфи шрифту');
  Check(HasAllGlyphs(SystemIconsSceneFooter),
    'нижній підпис використовує наявні гліфи шрифту');
  Check(TextWidth(SystemIconsSceneTitle) <= ShowcaseWidth - Left * 2,
    'заголовок повністю вміщується у сцену');
  Check(TextWidth(SystemIconsSceneSubtitle) <= ShowcaseWidth - Left * 2,
    'підзаголовок повністю вміщується у сцену');
  Check(TextWidth(SystemIconsSceneFooter) <= ShowcaseWidth - Left * 2,
    'нижній підпис повністю вміщується у сцену');
  FooterInk := CountRect(F, Left, 525, ShowcaseWidth - Left, ShowcaseHeight);
  Check(FooterInk > 0, 'нижній підпис справді намальований');

  for I := 0 to SystemIconCount - 1 do
  begin
    Col := I mod Columns;
    Row := I div Columns;
    CellX := Left + Col * (CellWidth + CellGapX);
    CellY := Top + Row * (CellHeight + CellGapY);
    IconX := CellX + 50;
    InverseX := CellX + 134;

    FrameInit(Glyph, SystemIconSize, SystemIconSize);
    DrawSystemIcon(Glyph, 0, 0, TSystemIcon(I), False);
    PixelsMatch := True;
    Ink := 0;
    for Y := 0 to SystemIconSize - 1 do
      for X := 0 to SystemIconSize - 1 do
      begin
        if FrameGet(Glyph, X, Y) then
          Inc(Ink);
        if FrameGet(F, IconX + X, CellY + 17 + Y) <>
           FrameGet(Glyph, X, Y) then
          PixelsMatch := False;
        if FrameGet(F, InverseX + X, CellY + 17 + Y) =
           FrameGet(Glyph, X, Y) then
          PixelsMatch := False;
      end;
    Check(PixelsMatch,
      'сцена відтворює кожен піксель у звичайному й інверсному режимах: ' + SystemIconName(TSystemIcon(I)));
    Check(Ink = SystemIconInkCount(TSystemIcon(I)),
      'сцена зберігає кількість чорних пікселів: ' + SystemIconName(TSystemIcon(I)));

    CaptionInk := CountRect(F, CellX + 2, CellY + 61,
      CellX + CellWidth - 2, CellY + 74);
    LightLabelInk := CountRect(F, CellX + 40, CellY + 1,
      CellX + 92, CellY + 12);
    DarkLabelInk := CountRect(F, CellX + 126, CellY + 1,
      CellX + 177, CellY + 12);
    Check(CaptionInk > 0,
      'український підпис намальовано: ' + SystemIconName(TSystemIcon(I)));
    Check(LightLabelInk > 0, 'є мітка світлого тла: ' + SystemIconName(TSystemIcon(I)));
    Check(DarkLabelInk > 0, 'є мітка темного тла: ' + SystemIconName(TSystemIcon(I)));

    { Темна плитка чорна скрізь, окрім точного 32×32 білого знака. }
    for Y := 0 to 41 do
      for X := 0 to 41 do
      begin
        PixelsMatch := True;
        if (X >= 5) and (X < 37) and (Y >= 5) and (Y < 37) then
          PixelsMatch := FrameGet(F, InverseX - 5 + X, CellY + 12 + Y) =
            (not FrameGet(Glyph, X - 5, Y - 5))
        else
          PixelsMatch := FrameGet(F, InverseX - 5 + X, CellY + 12 + Y);
        Check(PixelsMatch, 'інверсна плитка без артефактів: ' + SystemIconName(TSystemIcon(I)));
      end;
  end;

  WriteLn('vy_sysicons_scene_selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
