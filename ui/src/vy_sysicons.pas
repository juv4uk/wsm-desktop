{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Системн╕ знаки Вишн╕: окрем╕ в╕д п╕ктограм програм (vy_icons) штрихов╕
  символи 32x32. Ус╕ координати ц╕л╕; растрування детерм╕новане й одноб╕тне.
  Знаки не тягнуть шрифти, сторонн╕ ресурси чи граф╕чн╕ б╕бл╕отеки.
}
unit vy_sysicons;

{$mode objfpc}{$H+}

interface

uses
  vy_frame;

type
  TSystemIcon = (
    siMenu,
    siMinimize,
    siMaximize,
    siRestore,
    siClose,
    siNextWindow,
    siDock,
    siPower,
    siConfirm,
    siCancel,
    siInfo,
    siWarning
  );

const
  SystemIconSize = 32;
  SystemIconCount = 12;

function SystemIconName(Icon: TSystemIcon): string;
{ Малю╓ штриховий знак у координатах 32x32. Inverse малю╓ б╕лим по темному тлу. }
procedure DrawSystemIcon(var F: TFrame; X, Y: LongInt; Icon: TSystemIcon; Inverse: Boolean);
{ К╕льк╕сть п╕ксел╕в штриха в нормальному (чорному) зображенн╕. }
function SystemIconInkCount(Icon: TSystemIcon): LongInt;

implementation

const
  Names: array[TSystemIcon] of string = (
    #$ED#$C5#$CE#$C0'',
    #$FA#$C7#$CF#$D2#$CE#$D5#$D4#$C9'',
    #$F2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C9'',
    #$F7#$A6#$C4#$CE#$CF#$D7#$C9#$D4#$C9'',
    #$FA#$C1#$CB#$D2#$C9#$D4#$C9'',
    #$EE#$C1#$D3#$D4#$D5#$D0#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF'',
    #$E4#$CF#$CB'',
    #$F6#$C9#$D7#$CC#$C5#$CE#$CE#$D1'',
    #$F0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$C9#$D4#$C9'',
    #$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'',
    #$F7#$A6#$C4#$CF#$CD#$CF#$D3#$D4#$A6'',
    #$FA#$C1#$D3#$D4#$C5#$D2#$C5#$D6#$C5#$CE#$CE#$D1''
  );

procedure SysPixel(var F: TFrame; OriginX, OriginY, PX, PY: LongInt; Inverse: Boolean);
begin
  FrameSet(F, OriginX + PX, OriginY + PY, not Inverse);
end;

procedure SysLine(var F: TFrame; OriginX, OriginY, X1, Y1, X2, Y2: LongInt; Inverse: Boolean);
var
  X, Y, DX, DY, SX, SY, ErrorValue, TwiceError: LongInt;
begin
  X := X1;
  Y := Y1;
  DX := Abs(X2 - X1);
  DY := -Abs(Y2 - Y1);
  if X1 < X2 then SX := 1 else SX := -1;
  if Y1 < Y2 then SY := 1 else SY := -1;
  ErrorValue := DX + DY;
  while True do
  begin
    SysPixel(F, OriginX, OriginY, X, Y, Inverse);
    if (X = X2) and (Y = Y2) then
      Break;
    TwiceError := ErrorValue * 2;
    if TwiceError >= DY then
    begin
      ErrorValue := ErrorValue + DY;
      X := X + SX;
    end;
    if TwiceError <= DX then
    begin
      ErrorValue := ErrorValue + DX;
      Y := Y + SY;
    end;
  end;
end;

procedure SysRect(var F: TFrame; OriginX, OriginY, X1, Y1, X2, Y2: LongInt; Inverse: Boolean);
begin
  SysLine(F, OriginX, OriginY, X1, Y1, X2, Y1, Inverse);
  SysLine(F, OriginX, OriginY, X2, Y1, X2, Y2, Inverse);
  SysLine(F, OriginX, OriginY, X2, Y2, X1, Y2, Inverse);
  SysLine(F, OriginX, OriginY, X1, Y2, X1, Y1, Inverse);
end;

procedure SysCirclePoint(var F: TFrame; OriginX, OriginY, CX, CY, DX, DY: LongInt;
  TopGap, Inverse: Boolean);
begin
  if TopGap and (DY < 0) and (Abs(DX) <= 5) then
    Exit;
  SysPixel(F, OriginX, OriginY, CX + DX, CY + DY, Inverse);
end;

procedure SysCircle(var F: TFrame; OriginX, OriginY, CX, CY, Radius: LongInt;
  TopGap, Inverse: Boolean);
var
  DX, DY, ErrorValue: LongInt;
begin
  DX := Radius;
  DY := 0;
  ErrorValue := 1 - Radius;
  while DX >= DY do
  begin
    SysCirclePoint(F, OriginX, OriginY, CX, CY, DX, DY, TopGap, Inverse);
    SysCirclePoint(F, OriginX, OriginY, CX, CY, DY, DX, TopGap, Inverse);
    SysCirclePoint(F, OriginX, OriginY, CX, CY, -DY, DX, TopGap, Inverse);
    SysCirclePoint(F, OriginX, OriginY, CX, CY, -DX, DY, TopGap, Inverse);
    SysCirclePoint(F, OriginX, OriginY, CX, CY, -DX, -DY, TopGap, Inverse);
    SysCirclePoint(F, OriginX, OriginY, CX, CY, -DY, -DX, TopGap, Inverse);
    SysCirclePoint(F, OriginX, OriginY, CX, CY, DY, -DX, TopGap, Inverse);
    SysCirclePoint(F, OriginX, OriginY, CX, CY, DX, -DY, TopGap, Inverse);
    Inc(DY);
    if ErrorValue < 0 then
      ErrorValue := ErrorValue + 2 * DY + 1
    else
    begin
      Dec(DX);
      ErrorValue := ErrorValue + 2 * (DY - DX) + 1;
    end;
  end;
end;

function SystemIconName(Icon: TSystemIcon): string;
begin
  if (Ord(Icon) < 0) or (Ord(Icon) >= SystemIconCount) then
    Exit('');
  Result := Names[Icon];
end;

procedure DrawSystemIcon(var F: TFrame; X, Y: LongInt; Icon: TSystemIcon; Inverse: Boolean);
begin
  if (Ord(Icon) < 0) or (Ord(Icon) >= SystemIconCount) then
    Exit;

  case Icon of
    siMenu:
      begin
        SysLine(F, X, Y, 7, 8, 25, 8, Inverse);
        SysLine(F, X, Y, 7, 16, 25, 16, Inverse);
        SysLine(F, X, Y, 7, 24, 25, 24, Inverse);
      end;

    siMinimize:
      begin
        SysRect(F, X, Y, 4, 5, 27, 25, Inverse);
        SysLine(F, X, Y, 5, 10, 26, 10, Inverse);
        SysLine(F, X, Y, 11, 19, 21, 19, Inverse);
      end;

    siMaximize:
      begin
        SysRect(F, X, Y, 5, 5, 26, 26, Inverse);
        SysLine(F, X, Y, 5, 10, 26, 10, Inverse);
        SysLine(F, X, Y, 10, 6, 10, 9, Inverse);
        SysLine(F, X, Y, 21, 6, 21, 9, Inverse);
      end;

    siRestore:
      begin
        SysRect(F, X, Y, 4, 4, 21, 21, Inverse);
        SysLine(F, X, Y, 5, 9, 20, 9, Inverse);
        SysRect(F, X, Y, 11, 11, 27, 27, Inverse);
        SysLine(F, X, Y, 12, 16, 26, 16, Inverse);
      end;

    siClose:
      begin
        SysRect(F, X, Y, 5, 5, 26, 26, Inverse);
        SysLine(F, X, Y, 11, 11, 21, 21, Inverse);
        SysLine(F, X, Y, 21, 11, 11, 21, Inverse);
      end;

    siNextWindow:
      begin
        SysRect(F, X, Y, 3, 5, 20, 22, Inverse);
        SysLine(F, X, Y, 4, 10, 19, 10, Inverse);
        SysRect(F, X, Y, 10, 12, 27, 29, Inverse);
        SysLine(F, X, Y, 13, 17, 24, 17, Inverse);
        SysLine(F, X, Y, 21, 14, 24, 17, Inverse);
        SysLine(F, X, Y, 21, 20, 24, 17, Inverse);
      end;

    siDock:
      begin
        SysLine(F, X, Y, 4, 26, 28, 26, Inverse);
        SysRect(F, X, Y, 5, 14, 11, 24, Inverse);
        SysRect(F, X, Y, 13, 8, 19, 24, Inverse);
        SysRect(F, X, Y, 21, 14, 27, 24, Inverse);
      end;

    siPower:
      begin
        SysCircle(F, X, Y, 16, 17, 11, True, Inverse);
        SysLine(F, X, Y, 16, 4, 16, 17, Inverse);
      end;

    siConfirm:
      begin
        SysLine(F, X, Y, 5, 16, 12, 23, Inverse);
        SysLine(F, X, Y, 12, 23, 27, 7, Inverse);
      end;

    siCancel:
      begin
        SysCircle(F, X, Y, 16, 16, 11, False, Inverse);
        SysLine(F, X, Y, 9, 9, 23, 23, Inverse);
        SysLine(F, X, Y, 23, 9, 9, 23, Inverse);
      end;

    siInfo:
      begin
        SysCircle(F, X, Y, 16, 16, 11, False, Inverse);
        SysLine(F, X, Y, 16, 14, 16, 22, Inverse);
        SysLine(F, X, Y, 15, 9, 17, 9, Inverse);
      end;

    siWarning:
      begin
        SysLine(F, X, Y, 16, 4, 28, 26, Inverse);
        SysLine(F, X, Y, 28, 26, 4, 26, Inverse);
        SysLine(F, X, Y, 4, 26, 16, 4, Inverse);
        SysLine(F, X, Y, 16, 12, 16, 19, Inverse);
        SysLine(F, X, Y, 15, 22, 17, 22, Inverse);
      end;
  end;
end;

function SystemIconInkCount(Icon: TSystemIcon): LongInt;
var
  F: TFrame;
  PX, PY: LongInt;
begin
  Result := 0;
  if (Ord(Icon) < 0) or (Ord(Icon) >= SystemIconCount) then
    Exit;
  FrameInit(F, SystemIconSize, SystemIconSize);
  DrawSystemIcon(F, 0, 0, Icon, False);
  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
      if FrameGet(F, PX, PY) then
        Inc(Result);
end;

end.
