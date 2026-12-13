{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Інтерактивний цикл на фреймбуфері Linux (віха M1, #948): менеджер вікон,
  миша з /dev/input, малювання лише пошкоджених областей, курсор при поданні.
}
unit vy_run;

{$mode objfpc}{$H+}

interface

{ Працює, поки процес не зупинять. Повертає текст помилки, якщо не вдалося почати. }
function RunDesktop(const Dev: string): string;

implementation

uses
  SysUtils, vy_region, vy_frame, vy_fb, vy_input, vy_wm, vy_scene;

function RunDesktop(const Dev: string): string;
var
  D: TFbDev;
  F, Tmp: TFrame;
  Wm: TWm;
  Inp: TInput;
  Ev: array[0..63] of TInEvent;
  Damage: TRegion;
  Scale, OffX, OffY, N, K, FX, FY, Devs: LongInt;
  Dirty: Boolean;

  procedure Present;
  begin
    FrameClone(F, Tmp);
    DrawCursor(Tmp, FX, FY);
    FbShow(D, Tmp);
  end;

  procedure ToFrame(PX, PY: LongInt);
  begin
    FX := (PX - OffX) div Scale;
    FY := (PY - OffY) div Scale;
    if FX < 0 then FX := 0;
    if FY < 0 then FY := 0;
    if FX >= F.Width then FX := F.Width - 1;
    if FY >= F.Height then FY := F.Height - 1;
  end;

begin
  Result := FbOpen(Dev, D);
  if Result <> '' then
    Exit;
  BuildDesktop(Wm, F);
  if not FbScale(D.Info, F, Scale, OffX, OffY) then
  begin
    FbClose(D);
    Exit('екран менший за кадр');
  end;
  Devs := OpenInput(Inp, D.Info.Width, D.Info.Height);
  Inp.MinX := OffX; Inp.MaxX := OffX + F.Width * Scale - 1;
  Inp.MinY := OffY; Inp.MaxY := OffY + F.Height * Scale - 1;
  Inp.PX := (Inp.MinX + Inp.MaxX) div 2;
  Inp.PY := (Inp.MinY + Inp.MaxY) div 2;
  WriteLn('пристроїв введення: ', Devs, '; масштаб ', Scale, 'x');
  SetLength(Damage, 0);
  ToFrame(Inp.PX, Inp.PY);
  Present;
  while True do
  begin
    N := PollInput(Inp, Ev);
    Dirty := False;
    for K := 0 to N - 1 do
    begin
      ToFrame(Ev[K].X, Ev[K].Y);
      case Ev[K].Kind of
        0: WmPointerMove(Wm, FX, FY, Damage);
        1: WmPointerDown(Wm, FX, FY, Damage);
        2: WmPointerUp(Wm);
      end;
      Dirty := True;
    end;
    if Length(Damage) > 0 then
    begin
      WmPaint(Wm, F, Damage);
      SetLength(Damage, 0);
    end;
    if Dirty then
      Present;
    Sleep(8);
  end;
end;

end.
