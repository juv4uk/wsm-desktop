{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Стіл «Вишні» в ядрі: той самий vy_wm, що й на хості (одна віконна система, #1326).
  Тут лише місток: кадр vy_wm на GOP і події миші в vy_wm. Клавіатура йде через
  vy_core і зʼявиться після #1484.
}
unit wsm.desktop;

{$mode objfpc}{$H+}{$J-}

interface

uses
  wsm.input;

{ 0 = гаразд; інакше крок, на якому відмовило. }
function WsmDesktopInit(BootInfo: Pointer): LongInt;
procedure WsmDesktopEvent(const Event: TWsmInputEvent);
var
  Damage: TRegion;
  UiEvent: TEvent;
  I, Count, Id, X, Y: LongInt;
  NowMs: Int64;
begin
  { Convert the freestanding PS/2 event into the exact shared UI event model. }
  case Event.Kind of
    WSM_EV_MOUSE_MOVE, WSM_EV_MOUSE_UP, WSM_EV_MOUSE_MENU:
      UiEvent := MakeMouse(Event.Kind, Event.X, Event.Y);
    WSM_EV_MOUSE_DOWN:
      begin
        UiEvent := MakeMouse(evMouseDown, Event.X, Event.Y);
        NowMs := Int64(WsmKernelIrqTicksRead);  { PIT is pinned at 1000 Hz }
        if ClickIsDouble(Clicks, Event.X, Event.Y, NowMs) then
          UiEvent.Kind := evMouseDouble;
      end;
    WSM_EV_KEY:
      UiEvent := MakeKey(Event.Key, Event.Mods);
  else
    Exit;
  end;

  if Wm.Count > 0 then
  begin
    Id := Wm.Win[Wm.Count - 1].Id;
    X := Wm.Win[Wm.Count - 1].X;
    Y := Wm.Win[Wm.Count - 1].Y;
  end
  else
  begin
    Id := 0;
    X := 0;
    Y := 0;
  end;
  Count := Wm.Count;
  Damage := nil;
  NowMs := Int64(WsmKernelIrqTicksRead);
  CoreHandleAt(Wm, Commands, UiEvent, NowMs, Damage);

  if Wm.Count < Count then
    SayWindow('CLOSED', Id, X, Y)
  else if Wm.Count > 0 then
  begin
    if Wm.Win[Wm.Count - 1].Id <> Id then
      SayWindow('FOCUSED', Wm.Win[Wm.Count - 1].Id, Wm.Win[Wm.Count - 1].X, Wm.Win[Wm.Count - 1].Y)
    else if (Wm.Win[Wm.Count - 1].X <> X) or (Wm.Win[Wm.Count - 1].Y <> Y) then
      SayWindow('MOVED', Id, Wm.Win[Wm.Count - 1].X, Wm.Win[Wm.Count - 1].Y);
  end;
  WsmKernelInputHideCursor;
  if Length(Damage) > 0 then
  begin
    if Length(Damage) > 4 then
      RgnCoalesce(Damage);
    WmPaint(Wm, Frame, Damage);
    for I := 0 to High(Damage) do
      Blit(Damage[I]);
  end;
end;

end.
