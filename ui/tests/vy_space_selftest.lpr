{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_space_selftest;
{$mode objfpc}{$H+}
uses SysUtils, vy_space;
var Fails, Checks: LongInt; C, Before: TCamera; X, Y, SX, SY: LongInt;

procedure Check(const N: string; Cond: Boolean);
begin
  Inc(Checks);
  if Cond then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

begin
  Fails := 0; Checks := 0;
  WriteLn('== Камера простору ==');

  { межі масштабу }
  Check('масштаб 1.0 приймається', SpaceInit(C, SpaceOne));
  Check('замалий масштаб — відмова', not SpaceInit(C, SpaceScaleMin - 1));
  Check('завеликий масштаб — відмова', not SpaceInit(C, SpaceScaleMax + 1));
  Check('нульовий масштаб — відмова', not SpaceInit(C, 0));
  Check('відʼємний масштаб — відмова', not SpaceInit(C, -SpaceOne));

  { round-trip }
  SpaceInit(C, SpaceOne);
  Check('1.0: світ->екран тотожний', SpaceWorldToScreen(C, 100, -50, SX, SY) and
    (SX = 100) and (SY = -50));
  Check('1.0: екран->світ тотожний', SpaceScreenToWorld(C, 100, -50, X, Y) and
    (X = 100) and (Y = -50));

  { масштаб 2.0 }
  SpaceInit(C, SpaceOne * 2);
  Check('2.0: світ 100 -> екран 50', SpaceWorldToScreen(C, 100, 100, SX, SY) and
    (SX = 50));

  { відʼємні координати }
  SpaceInit(C, SpaceOne);
  Check('відʼємні координати живуть',
    SpaceWorldToScreen(C, -1000, -2000, SX, SY) and (SX = -1000));

  { переповнення }
  SpaceInit(C, SpaceScaleMin);
  Check('переповнення відхиляється',
    not SpaceWorldToScreen(C, High(LongInt), 0, SX, SY));

  { якір під час zoom }
  SpaceInit(C, SpaceOne);
  SX := 300; SY := 200;
  Check('zoom до 2.0 успішний', SpaceZoomAt(C, SpaceOne * 2, SX, SY));
  Check('точка під курсором лишилась',
    SpaceScreenToWorld(C, SX, SY, X, Y) and (X = 300) and (Y = 200));

  { відмова не змінює стан }
  Before := C;
  Check('zoom на некоректний масштаб — відмова',
    not SpaceZoomAt(C, SpaceScaleMax + 1, 10, 10));
  Check('камера не змінилась', (C.Scale = Before.Scale) and
    (C.OriginX = Before.OriginX) and (C.OriginY = Before.OriginY));

  Check('zoom із переповненням — відмова',
    not SpaceZoomAt(C, SpaceScaleMin, High(LongInt), High(LongInt)));
  Check('камера й тут не змінилась', (C.Scale = Before.Scale) and
    (C.OriginX = Before.OriginX));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
