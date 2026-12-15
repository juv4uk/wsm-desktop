{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перевіряє реальну сцену системних знаків, а не лише окремий модуль малювання. }
program vy_sysicons_scene_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_scene, vy_sysicons;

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
  Failures, I, Col, Row, CellX, CellY, IconX, Ink, CaptionInk, X, Y: LongInt;
  PixelsMatch: Boolean;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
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

  for I := 0 to SystemIconCount - 1 do
  begin
    Col := I mod Columns;
    Row := I div Columns;
    CellX := Left + Col * (CellWidth + CellGapX);
    CellY := Top + Row * (CellHeight + CellGapY);
    IconX := CellX + (CellWidth - SystemIconSize) div 2;

    FrameInit(Glyph, SystemIconSize, SystemIconSize);
    DrawSystemIcon(Glyph, 0, 0, TSystemIcon(I), False);
    PixelsMatch := True;
    Ink := 0;
    for Y := 0 to SystemIconSize - 1 do
      for X := 0 to SystemIconSize - 1 do
      begin
        if FrameGet(Glyph, X, Y) then
          Inc(Ink);
        if FrameGet(F, IconX + X, CellY + 8 + Y) <>
           FrameGet(Glyph, X, Y) then
          PixelsMatch := False;
      end;
    Check(PixelsMatch,
      'сцена відтворює кожен піксель знака: ' + SystemIconName(TSystemIcon(I)));
    Check(Ink = SystemIconInkCount(TSystemIcon(I)),
      'сцена зберігає кількість чорних пікселів: ' + SystemIconName(TSystemIcon(I)));

    CaptionInk := CountRect(F, CellX + 2, CellY + 49,
      CellX + CellWidth - 2, CellY + 61);
    Check(CaptionInk > 0,
      'український підпис намальовано: ' + SystemIconName(TSystemIcon(I)));
  end;

  WriteLn('vy_sysicons_scene_selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
