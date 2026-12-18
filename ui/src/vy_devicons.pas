{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Системн╕ гл╕фи WSM: 32x32, 1 б╕т, прозорий фон. }
unit vy_devicons;

{$mode objfpc}{$H+}

interface

uses
  vy_frame;

const
  DevIconSize = 32;
  DevIconCount = 12;
  DevIconNetwork = 0;
  DevIconAudio = 1;
  DevIconDisplay = 2;
  DevIconKeyboard = 3;
  DevIconStorage = 4;
  DevIconPower = 5;
  DevIconBattery = 6;
  DevIconLock = 7;
  DevIconCpu = 8;
  DevIconMemory = 9;
  DevIconGraphics = 10;
  DevIconUsb = 11;

function DevIconName(Icon: LongInt): string;
procedure DrawDevIcon(var F: TFrame; X, Y, Icon: LongInt; Inverse: Boolean);

implementation

const
  Names: array[0..DevIconCount - 1] of string =
    (#$ED#$C5#$D2#$C5#$D6#$C1'', #$FA#$D7#$D5#$CB'', #$E5#$CB#$D2#$C1#$CE'', #$EB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C1'',
     #$EE#$C1#$CB#$CF#$D0#$C9#$DE#$D5#$D7#$C1#$DE'', #$F6#$C9#$D7#$CC#$C5#$CE#$CE#$D1'', #$E2#$C1#$D4#$C1#$D2#$C5#$D1'', #$FA#$C1#$CD#$CF#$CB'',
     #$F0#$D2#$CF#$C3#$C5#$D3#$CF#$D2'', #$F0#$C1#$CD''''#$D1#$D4#$D8'', #$E7#$D2#$C1#$C6#$A6#$CB#$C1'', 'USB');

function DevIconName(Icon: LongInt): string;
begin
  if (Icon < 0) or (Icon >= DevIconCount) then
    Exit('');
  Result := Names[Icon];
end;

procedure LineAt(var F: TFrame; OX, OY, X1, Y1, X2, Y2: LongInt; Black: Boolean);
begin
  LineF(F, OX + X1, OY + Y1, OX + X2, OY + Y2, Black);
end;

procedure RectAt(var F: TFrame; OX, OY, X1, Y1, X2, Y2: LongInt; Black: Boolean);
begin
  FrameRect(F, OX + X1, OY + Y1, OX + X2 + 1, OY + Y2 + 1, Black);
end;

procedure CircleAt(var F: TFrame; OX, OY, CX, CY, Radius: LongInt;
  Black, GapTop: Boolean);
var
  X, Y, D: LongInt;

  procedure Plot(PX, PY: LongInt);
  begin
    if GapTop and (Abs(PX - CX) <= 2) and (PY < CY - Radius + 4) then
      Exit;
    FrameSet(F, OX + PX, OY + PY, Black);
  end;

begin
  if Radius < 1 then
    Exit;
  X := Radius;
  Y := 0;
  D := 1 - Radius;
  while X >= Y do
  begin
    Plot(CX + X, CY + Y);
    Plot(CX - X, CY + Y);
    Plot(CX + X, CY - Y);
    Plot(CX - X, CY - Y);
    Plot(CX + Y, CY + X);
    Plot(CX - Y, CY + X);
    Plot(CX + Y, CY - X);
    Plot(CX - Y, CY - X);
    Inc(Y);
    if D < 0 then
      D := D + 2 * Y + 1
    else
    begin
      Dec(X);
      D := D + 2 * (Y - X) + 1;
    end;
  end;
end;

procedure DrawDevIcon(var F: TFrame; X, Y, Icon: LongInt; Inverse: Boolean);
var
  Ink: Boolean;
begin
  if (Icon < 0) or (Icon >= DevIconCount) then
    Exit;
  Ink := not Inverse;

  case Icon of
    DevIconNetwork:
      begin
        LineAt(F, X, Y, 16, 16, 7, 7, Ink);
        LineAt(F, X, Y, 16, 16, 25, 7, Ink);
        LineAt(F, X, Y, 16, 16, 16, 26, Ink);
        CircleAt(F, X, Y, 16, 16, 4, Ink, False);
        CircleAt(F, X, Y, 7, 7, 3, Ink, False);
        CircleAt(F, X, Y, 25, 7, 3, Ink, False);
        CircleAt(F, X, Y, 16, 26, 3, Ink, False);
      end;

    DevIconAudio:
      begin
        LineAt(F, X, Y, 4, 12, 10, 12, Ink);
        LineAt(F, X, Y, 10, 12, 17, 6, Ink);
        LineAt(F, X, Y, 17, 6, 17, 26, Ink);
        LineAt(F, X, Y, 17, 26, 10, 20, Ink);
        LineAt(F, X, Y, 10, 20, 4, 20, Ink);
        LineAt(F, X, Y, 4, 20, 4, 12, Ink);
        LineAt(F, X, Y, 21, 12, 23, 14, Ink);
        LineAt(F, X, Y, 23, 14, 23, 18, Ink);
        LineAt(F, X, Y, 23, 18, 21, 20, Ink);
        LineAt(F, X, Y, 25, 8, 28, 12, Ink);
        LineAt(F, X, Y, 28, 12, 29, 16, Ink);
        LineAt(F, X, Y, 29, 16, 28, 20, Ink);
        LineAt(F, X, Y, 28, 20, 25, 24, Ink);
      end;

    DevIconDisplay:
      begin
        RectAt(F, X, Y, 3, 3, 28, 22, Ink);
        RectAt(F, X, Y, 6, 6, 25, 19, Ink);
        LineAt(F, X, Y, 16, 22, 16, 27, Ink);
        LineAt(F, X, Y, 10, 28, 22, 28, Ink);
      end;

    DevIconKeyboard:
      begin
        RectAt(F, X, Y, 2, 7, 29, 24, Ink);
        RectAt(F, X, Y, 5, 10, 8, 13, Ink);
        RectAt(F, X, Y, 10, 10, 13, 13, Ink);
        RectAt(F, X, Y, 15, 10, 18, 13, Ink);
        RectAt(F, X, Y, 20, 10, 23, 13, Ink);
        RectAt(F, X, Y, 25, 10, 27, 13, Ink);
        RectAt(F, X, Y, 5, 15, 8, 18, Ink);
        RectAt(F, X, Y, 10, 15, 13, 18, Ink);
        RectAt(F, X, Y, 15, 15, 18, 18, Ink);
        RectAt(F, X, Y, 20, 15, 23, 18, Ink);
        RectAt(F, X, Y, 25, 15, 27, 18, Ink);
        RectAt(F, X, Y, 9, 20, 23, 22, Ink);
      end;

    DevIconStorage:
      begin
        RectAt(F, X, Y, 4, 5, 27, 26, Ink);
        LineAt(F, X, Y, 5, 11, 26, 11, Ink);
        LineAt(F, X, Y, 5, 20, 26, 20, Ink);
        CircleAt(F, X, Y, 9, 8, 1, Ink, False);
        CircleAt(F, X, Y, 14, 8, 1, Ink, False);
        LineAt(F, X, Y, 9, 23, 22, 23, Ink);
        LineAt(F, X, Y, 9, 25, 22, 25, Ink);
        LineAt(F, X, Y, 28, 10, 30, 10, Ink);
        LineAt(F, X, Y, 28, 14, 30, 14, Ink);
        LineAt(F, X, Y, 28, 18, 30, 18, Ink);
      end;

    DevIconPower:
      begin
        CircleAt(F, X, Y, 16, 18, 11, Ink, True);
        LineAt(F, X, Y, 16, 3, 16, 17, Ink);
      end;

    DevIconBattery:
      begin
        RectAt(F, X, Y, 4, 8, 26, 25, Ink);
        RectAt(F, X, Y, 27, 13, 29, 20, Ink);
        LineAt(F, X, Y, 17, 10, 12, 17, Ink);
        LineAt(F, X, Y, 12, 17, 17, 17, Ink);
        LineAt(F, X, Y, 17, 17, 14, 23, Ink);
      end;

    DevIconLock:
      begin
        LineAt(F, X, Y, 9, 16, 9, 11, Ink);
        LineAt(F, X, Y, 9, 11, 11, 7, Ink);
        LineAt(F, X, Y, 11, 7, 14, 5, Ink);
        LineAt(F, X, Y, 14, 5, 18, 5, Ink);
        LineAt(F, X, Y, 18, 5, 21, 7, Ink);
        LineAt(F, X, Y, 21, 7, 23, 11, Ink);
        LineAt(F, X, Y, 23, 11, 23, 16, Ink);
        RectAt(F, X, Y, 5, 15, 26, 29, Ink);
        CircleAt(F, X, Y, 16, 21, 2, Ink, False);
        LineAt(F, X, Y, 16, 23, 16, 26, Ink);
      end;

    DevIconCpu:
      begin
        RectAt(F, X, Y, 7, 7, 24, 24, Ink);
        RectAt(F, X, Y, 11, 11, 20, 20, Ink);
        LineAt(F, X, Y, 11, 3, 11, 7, Ink);
        LineAt(F, X, Y, 16, 3, 16, 7, Ink);
        LineAt(F, X, Y, 21, 3, 21, 7, Ink);
        LineAt(F, X, Y, 11, 24, 11, 28, Ink);
        LineAt(F, X, Y, 16, 24, 16, 28, Ink);
        LineAt(F, X, Y, 21, 24, 21, 28, Ink);
        LineAt(F, X, Y, 3, 11, 7, 11, Ink);
        LineAt(F, X, Y, 3, 16, 7, 16, Ink);
        LineAt(F, X, Y, 3, 21, 7, 21, Ink);
        LineAt(F, X, Y, 24, 11, 28, 11, Ink);
        LineAt(F, X, Y, 24, 16, 28, 16, Ink);
        LineAt(F, X, Y, 24, 21, 28, 21, Ink);
      end;

    DevIconMemory:
      begin
        RectAt(F, X, Y, 3, 7, 28, 22, Ink);
        LineAt(F, X, Y, 4, 12, 27, 12, Ink);
        RectAt(F, X, Y, 7, 15, 11, 19, Ink);
        RectAt(F, X, Y, 14, 15, 18, 19, Ink);
        RectAt(F, X, Y, 21, 15, 25, 19, Ink);
        LineAt(F, X, Y, 7, 23, 7, 28, Ink);
        LineAt(F, X, Y, 12, 23, 12, 28, Ink);
        LineAt(F, X, Y, 17, 23, 17, 28, Ink);
        LineAt(F, X, Y, 22, 23, 22, 28, Ink);
        LineAt(F, X, Y, 27, 23, 27, 28, Ink);
      end;

    DevIconGraphics:
      begin
        RectAt(F, X, Y, 2, 6, 28, 25, Ink);
        CircleAt(F, X, Y, 13, 15, 7, Ink, False);
        CircleAt(F, X, Y, 13, 15, 2, Ink, False);
        LineAt(F, X, Y, 13, 8, 13, 13, Ink);
        LineAt(F, X, Y, 13, 17, 13, 22, Ink);
        LineAt(F, X, Y, 6, 15, 11, 15, Ink);
        LineAt(F, X, Y, 15, 15, 20, 15, Ink);
        LineAt(F, X, Y, 24, 10, 27, 10, Ink);
        LineAt(F, X, Y, 24, 14, 27, 14, Ink);
        LineAt(F, X, Y, 24, 18, 27, 18, Ink);
        LineAt(F, X, Y, 24, 22, 27, 22, Ink);
      end;

    DevIconUsb:
      begin
        LineAt(F, X, Y, 16, 7, 16, 26, Ink);
        LineAt(F, X, Y, 16, 7, 13, 11, Ink);
        LineAt(F, X, Y, 16, 7, 19, 11, Ink);
        LineAt(F, X, Y, 16, 14, 8, 14, Ink);
        CircleAt(F, X, Y, 8, 14, 3, Ink, False);
        LineAt(F, X, Y, 16, 19, 24, 19, Ink);
        RectAt(F, X, Y, 22, 16, 27, 22, Ink);
        LineAt(F, X, Y, 16, 26, 13, 22, Ink);
        LineAt(F, X, Y, 16, 26, 19, 22, Ink);
      end;
  end;
end;

end.
