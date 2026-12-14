{ SPDX-License-Identifier: LicenseRef-Volnist }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Еталонний кадр інсталятора: малює фіксований макет і друкує digest.
  Використовує лише перевірені примітиви vy_frame — без віконного менеджера,
  без власного циклу подій. }
program vy_installer_frame;

{$MODE OBJFPC}{$H+}

uses
  SysUtils, vy_frame;

const
  W = 40;
  H = 12;

{ Макет кроку інсталятора: рамка, рядок заголовка, розділювач, рядок дій. }
procedure DrawLayout(var F: TFrame);
begin
  FrameInit(F, W, H);
  FrameRect(F, 0, 0, W - 1, H - 1, True);      { зовнішня рамка }
  HLine(F, 0, W - 1, 2, True);                  { під заголовком }
  HLine(F, 0, W - 1, H - 3, True);              { над рядком дій }
  VLine(F, 20, 3, H - 4, True);                 { поділ області даних }
end;

function Digest(const F: TFrame): LongWord;
var
  X, Y: LongInt;
  D: LongWord;
begin
  D := 2166136261;
  for Y := 0 to H - 1 do
    for X := 0 to W - 1 do
    begin
      D := D xor Ord(FrameGet(F, X, Y));
      D := D * 16777619;
    end;
  Result := D;
end;

var
  F: TFrame;
begin
  if (ParamCount >= 1) and (ParamStr(1) = '--frame') then
  begin
    DrawLayout(F);
    WriteLn('frame digest: ', Digest(F));
    Halt(0);
  end;
  WriteLn('usage: vy_installer_frame --frame');
  Halt(2);
end.
