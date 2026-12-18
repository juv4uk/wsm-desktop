{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  В╕дтворення журналу под╕й (в╕хи M1 ╕ M2, #948): записаний сеанс да╓ той самий
  к╕нцевий кадр. Формат рядк╕в описано в vy_events (m, d, u, k).
}
unit vy_replay;

{$mode objfpc}{$H+}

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
    Exit(#$DE#$C5#$D2#$C7#$C1' '#$D0#$CF#$C4#$A6#$CA' '#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$C1'');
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
