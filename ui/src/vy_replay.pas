{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Відтворення журналу подій (віхи M1 і M2, #948): записаний сеанс дає той самий
  кінцевий кадр. Формат рядків описано в vy_events (m, d, u, k).
}
unit vy_replay;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types,
  vy_region, vy_frame, vy_wm, vy_wm_paint;

{ Виконує один рядок журналу. Повертає '' або текст помилки. Перемальовує F по областях.
  PX, PY це поточна точка вказівника (для d і u). }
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
  ReplayLine := LineToEvent(Line, PX, PY, E);
  if (ReplayLine <> '') or (E.Kind < 0) then
    Exit;
  RegInit(Reg);
  RegisterStandard(Reg);
  QueueInit(Q);
  if not QueuePush(Q, E) then
    begin ReplayLine := 'черга подій переповнена'; Exit; end;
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
