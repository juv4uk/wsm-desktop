{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_space_selftest;

{$mode objfpc}{$H+}

uses
  vy_space;

var
  Checks, Failed: LongInt;
  View, BeforeView: TSpaceView;
  World, Restored: TSpacePoint;
  Screen, Anchor: TSpaceScreenPoint;

procedure Check(const Name: string; Passed: Boolean);
begin
  Inc(Checks);
  if Passed then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failed);
    WriteLn('  FAIL  ', Name);
  end;
end;

function SameView(const A, B: TSpaceView): Boolean;
begin
  Result := (A.CameraX = B.CameraX) and
    (A.CameraY = B.CameraY) and
    (A.ZoomQ16 = B.ZoomQ16) and
    (A.AnchorX = B.AnchorX) and
    (A.AnchorY = B.AnchorY);
end;

function WorldUnits(Value: Int64): Int64;
begin
  Result := Value * SpaceFixedOne;
end;

begin
  Checks := 0;
  Failed := 0;
  WriteLn('== vy_space: deterministic camera geometry ==');

  Check('1x scale is valid', SpaceZoomValid(SpaceZoomOneQ16));
  Check('minimum scale is valid', SpaceZoomValid(SpaceZoomMinQ16));
  Check('maximum scale is valid', SpaceZoomValid(SpaceZoomMaxQ16));
  Check('scale below minimum is rejected', not SpaceZoomValid(SpaceZoomMinQ16 - 1));
  Check('scale above maximum is rejected', not SpaceZoomValid(SpaceZoomMaxQ16 + 1));

  FillChar(View, SizeOf(View), 0);
  Check('view initialization succeeds',
    SpaceViewInit(View, 0, 0, SpaceZoomOneQ16, 400, 300));

  World.X := WorldUnits(100);
  World.Y := WorldUnits(-50);
  Check('positive and negative world coordinates map',
    SpaceWorldToScreen(View, World, Screen) and
      (Screen.X = 500) and (Screen.Y = 250));

  Check('1x mapping reverses exactly',
    SpaceScreenToWorld(View, Screen, Restored) and
      (Restored.X = World.X) and (Restored.Y = World.Y));

  World.X := WorldUnits(-12);
  World.Y := WorldUnits(9);
  Check('negative world coordinates remain signed',
    SpaceWorldToScreen(View, World, Screen) and
      (Screen.X = 388) and (Screen.Y = 309));

  { Fractional Q16.16 positions are accepted and round deterministically. }
  Check('fractional-coordinate view initializes',
    SpaceViewInit(View, 0, 0, 3 * SpaceZoomOneQ16, 0, 0));
  World.X := WorldUnits(123) + 16384;
  World.Y := WorldUnits(-42) + 32768;
  Check('fractional world coordinates map',
    SpaceWorldToScreen(View, World, Screen));
  Check('fractional-coordinate screen round-trip is stable',
    SpaceScreenToWorld(View, Screen, Restored) and
      SpaceWorldToScreen(View, Restored, Anchor) and
      (Anchor.X = Screen.X) and (Anchor.Y = Screen.Y));

  { At both zoom limits, screen -> world -> screen must not drift. }
  Check('minimum zoom initializes',
    SpaceViewInit(View, WorldUnits(-7), WorldUnits(13),
      SpaceZoomMinQ16, 17, -23));
  Screen.X := -1200;
  Screen.Y := 900;
  Check('minimum zoom screen/world round-trip',
    SpaceScreenToWorld(View, Screen, Restored) and
      SpaceWorldToScreen(View, Restored, Anchor) and
      (Anchor.X = Screen.X) and (Anchor.Y = Screen.Y));

  Check('maximum zoom initializes',
    SpaceViewInit(View, WorldUnits(25), WorldUnits(-31),
      SpaceZoomMaxQ16, -80, 61));
  Screen.X := 1234;
  Screen.Y := -567;
  Check('maximum zoom screen/world round-trip',
    SpaceScreenToWorld(View, Screen, Restored) and
      SpaceWorldToScreen(View, Restored, Anchor) and
      (Anchor.X = Screen.X) and (Anchor.Y = Screen.Y));

  { Zoom anchored away from the camera origin. }
  Check('anchor test view initializes',
    SpaceViewInit(View, WorldUnits(-17), WorldUnits(29),
      SpaceZoomOneQ16, 300, 200));
  Anchor.X := 123;
  Anchor.Y := 77;
  Check('world point under cursor is available',
    SpaceScreenToWorld(View, Anchor, World));
  BeforeView := View;
  Check('anchored zoom succeeds',
    SpaceZoomAt(View, Anchor, 3 * SpaceZoomOneQ16));
  Check('zoom value changes',
    View.ZoomQ16 = 3 * SpaceZoomOneQ16);
  Check('camera anchor origin remains fixed',
    (View.AnchorX = BeforeView.AnchorX) and
      (View.AnchorY = BeforeView.AnchorY));
  Check('same world point stays under cursor',
    SpaceWorldToScreen(View, World, Screen) and
      (Screen.X = Anchor.X) and (Screen.Y = Anchor.Y));

  { A rejected operation must not partially mutate the view. }
  BeforeView := View;
  Check('invalid zoom is rejected',
    not SpaceZoomAt(View, Anchor, SpaceZoomMaxQ16 + 1));
  Check('failed zoom leaves the view unchanged', SameView(View, BeforeView));

  Check('invalid view initialization is rejected',
    not SpaceViewInit(View, 0, 0, 0, 0, 0));
  Check('failed initialization leaves the view unchanged', SameView(View, BeforeView));

  { Overflow in world delta and camera + inverse offset. }
  Check('overflow test view initializes',
    SpaceViewInit(View, Low(Int64), 0, SpaceZoomOneQ16, 0, 0));
  World.X := High(Int64);
  World.Y := 0;
  Check('world subtraction overflow is rejected',
    not SpaceWorldToScreen(View, World, Screen));
  Check('failed world mapping clears its output',
    (Screen.X = 0) and (Screen.Y = 0));

  Check('inverse overflow view initializes',
    SpaceViewInit(View, High(Int64), 0, SpaceZoomOneQ16, 0, 0));
  Screen.X := 1;
  Screen.Y := 0;
  Check('camera plus inverse offset overflow is rejected',
    not SpaceScreenToWorld(View, Screen, Restored));
  Check('failed inverse mapping clears its output',
    (Restored.X = 0) and (Restored.Y = 0));

  { Anchored zoom failure is atomic too. }
  Check('atomic zoom test view initializes',
    SpaceViewInit(View, High(Int64), 0, SpaceZoomOneQ16, 0, 0));
  BeforeView := View;
  Anchor.X := 1;
  Anchor.Y := 0;
  Check('anchored zoom with overflowing world point is rejected',
    not SpaceZoomAt(View, Anchor, SpaceZoomMinQ16));
  Check('overflowing zoom leaves the view unchanged', SameView(View, BeforeView));

  { Reject invalid state even if another caller writes the record directly. }
  View.ZoomQ16 := 0;
  World.X := 0;
  World.Y := 0;
  Check('world mapping rejects a corrupted view scale',
    not SpaceWorldToScreen(View, World, Screen));
  Check('screen mapping rejects a corrupted view scale',
    not SpaceScreenToWorld(View, Screen, Restored));

  WriteLn;
  WriteLn('Перевірок: ', Checks, ', провалів: ', Failed);
  if Failed <> 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
