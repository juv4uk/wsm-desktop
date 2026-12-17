{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_space_selftest;

{$mode objfpc}{$H+}
{$B-}

uses
  SysUtils, vy_space;

var
  Checks, Failures: LongInt;
  Camera, Saved: TSpaceCamera;
  WorldX, WorldY, AnchorX, AnchorY: Int64;
  ScreenX, ScreenY: LongInt;

procedure Check(const Name: string; Passed: Boolean);
begin
  Inc(Checks);
  if Passed then
    WriteLn('PASS: ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL: ', Name);
  end;
end;

begin
  Checks := 0;
  Failures := 0;
  Camera.OriginX := 0;
  Camera.OriginY := 0;
  Camera.Zoom := 0;

  Check('camera initializes at origin', SpaceCameraInit(Camera, 100, -50, 0));
  Check('initialized camera is valid', SpaceCameraValid(Camera));
  Check('screen origin maps to world origin',
    SpaceScreenToWorld(Camera, 0, 0, WorldX, WorldY) and
    (WorldX = 100) and (WorldY = -50));
  Check('integer screen/world round trip',
    SpaceScreenToWorld(Camera, -7, 9, WorldX, WorldY) and
    SpaceWorldToScreen(Camera, WorldX, WorldY, ScreenX, ScreenY) and
    (ScreenX = -7) and (ScreenY = 9));

  Check('zoom scale is a power of two',
    SpaceCameraInit(Camera, 1000, -2000, 3) and
    SpaceScreenToWorld(Camera, -2, 4, WorldX, WorldY) and
    (WorldX = 984) and (WorldY = -1968));

  Check('negative coordinates use floor division',
    SpaceCameraInit(Camera, 0, 0, 2) and
    SpaceWorldToScreen(Camera, -1, 0, ScreenX, ScreenY) and
    (ScreenX = -1) and
    SpaceWorldToScreen(Camera, -4, 0, ScreenX, ScreenY) and
    (ScreenX = -1) and
    SpaceWorldToScreen(Camera, -5, 0, ScreenX, ScreenY) and
    (ScreenX = -2));

  Check('pan follows the dragged surface',
    SpaceCameraInit(Camera, 100, 200, 2) and
    SpacePanByScreen(Camera, 3, -2) and
    (Camera.OriginX = 88) and (Camera.OriginY = 208) and
    SpaceWorldToScreen(Camera, 100, 200, ScreenX, ScreenY) and
    (ScreenX = 3) and (ScreenY = -2));

  Check('zoom keeps the world point under pointer fixed',
    SpaceCameraInit(Camera, -100, 200, 1) and
    SpaceScreenToWorld(Camera, 11, -7, AnchorX, AnchorY) and
    SpaceZoomAt(Camera, 11, -7, 4) and
    SpaceScreenToWorld(Camera, 11, -7, WorldX, WorldY) and
    (WorldX = AnchorX) and (WorldY = AnchorY) and
    SpaceWorldToScreen(Camera, AnchorX, AnchorY, ScreenX, ScreenY) and
    (ScreenX = 11) and (ScreenY = -7));

  Check('maximum zoom level is representable',
    SpaceCameraInit(Camera, 0, 0, SpaceZoomMax) and
    SpaceScreenToWorld(Camera, 1, -1, WorldX, WorldY) and
    (WorldX = 2097152) and (WorldY = -2097152));

  Saved := Camera;
  Check('invalid zoom is rejected without mutation',
    not SpaceCameraInit(Camera, 1, 2, SpaceZoomMax + 1) and
    (Camera.OriginX = Saved.OriginX) and
    (Camera.OriginY = Saved.OriginY) and
    (Camera.Zoom = Saved.Zoom));

  Check('screen-to-world overflow is rejected atomically',
    SpaceCameraInit(Camera, 0, High(Int64) - 1, 2) and
    (not SpaceScreenToWorld(Camera, 1, 1, WorldX, WorldY)) and
    (WorldX = 0) and (WorldY = 0));

  Check('pan overflow base camera initializes',
    SpaceCameraInit(Camera, Low(Int64), 0, 0));
  Saved := Camera;
  Check('pan overflow is rejected without mutation',
    (not SpacePanByScreen(Camera, 1, 0)) and
    (Camera.OriginX = Saved.OriginX) and
    (Camera.OriginY = Saved.OriginY) and
    (Camera.Zoom = Saved.Zoom));

  Check('world-to-screen subtraction overflow is rejected',
    SpaceCameraInit(Camera, Low(Int64), 0, 0) and
    (not SpaceWorldToScreen(Camera, High(Int64), 0, ScreenX, ScreenY)) and
    (ScreenX = 0) and (ScreenY = 0));

  Check('zoom-anchor overflow base camera initializes',
    SpaceCameraInit(Camera, Low(Int64), 0, 0));
  Saved := Camera;
  Check('zoom-anchor overflow is rejected without mutation',
    (not SpaceZoomAt(Camera, 1, 0, 1)) and
    (Camera.OriginX = Saved.OriginX) and
    (Camera.OriginY = Saved.OriginY) and
    (Camera.Zoom = Saved.Zoom));

  Camera.Zoom := -1;
  Check('invalid camera state fails closed',
    (not SpaceCameraValid(Camera)) and
    (not SpaceScreenToWorld(Camera, 0, 0, WorldX, WorldY)) and
    (WorldX = 0) and (WorldY = 0));

  WriteLn;
  WriteLn('Checks: ', Checks, '; failures: ', Failures);
  if Failures > 0 then
    Halt(1);
  WriteLn('RESULT: PASS');
end.
