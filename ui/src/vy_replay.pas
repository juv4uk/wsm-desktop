{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  В╕дтворення журналу под╕й (в╕хи M1 ╕ M2, #948): записаний сеанс да╓ той самий
  к╕нцевий кадр. Формат рядк╕в описано в vy_events (m, d, u, k).
}
unit vy_replay;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  vy_region, vy_frame, vy_wm;

{ Викону╓ один рядок журналу. Поверта╓ '' або текст помилки. Перемальову╓ F по областях.
  PX, PY це поточна точка вказ╕вника (для d ╕ u). }
function ReplayLine(var Wm: TWm; var F: TFrame; var PX, PY: LongInt; const Line: string): string;

implementation

uses
  vy_events, vy_cmd, vy_core;

function ReplayLine(var Wm: TWm; var F: TFrame; var PX, PY: LongInt; const Line: string): string;
var
  E, Got: TEvent;
  Q: TEventQueue;
  Reg: TCmdRegistry;
  Damage: TRegion;
begin
  Result := LineToEvent(Line, PX, PY, E);
  if (Result <> '') or (E.Kind < 0) then
    Exit;
  RegInit(Reg);
  RegisterStandard(Reg);
  QueueInit(Q);
  if not QueuePush(Q, E) then
    Exit('черга под╕й переповнена');
  SetLength(Damage, 0);
  while QueuePop(Q, Got) do
  begin
    if Got.Kind = evMouseMove then
    begin
      PX := Got.X;
      PY := Got.Y;
    end;
    CoreHandle(Wm, Reg, Got, Damage);
  end;
  if Length(Damage) > 0 then
    WmPaint(Wm, F, Damage);
end;

end.
