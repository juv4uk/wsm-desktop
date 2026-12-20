{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Відтворення журналу подій (віхи M1 і M2, #948): записаний сеанс дає той самий
  кінцевий кадр. Формат рядків описано в vy_events (m, d, u, k).
}
unit vy_replay;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

interface

uses
  vy_region, vy_frame, vy_wm;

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
  Result := LineToEvent(Line, PX, PY, E);
  if (Result <> '') or (E.Kind < 0) then
    Exit;
  RegInit(Reg);
  RegisterStandard(Reg);
  QueueInit(Q);
  if not QueuePush(Q, E) then
    Exit('черга подій переповнена');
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
